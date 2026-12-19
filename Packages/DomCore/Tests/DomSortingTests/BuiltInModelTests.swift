import DomCore
@testable import DomSorting
import Foundation
import Testing

struct BuiltInModelTests {
    let model = BuiltInModel.qwen3

    @Test func onlyHuggingFaceOverHTTPSIsFetched() {
        for url in ["https://huggingface.co/x", "https://us.aws.cdn.hf.co/xet-bridge-us/1", "https://cdn-lfs.hf.co/a", "https://HF.co/b"] {
            #expect(BuiltInModel.isAllowedDownload(URL(string: url)!), "\(url)")
        }
        for url in [
            "http://huggingface.co/x", "https://huggingface.co.example.com/x", "https://evilhf.co/x", "https://example.com/x",
            "http://127.0.0.1:11434/api/tags", "file:///tmp/model",
        ] {
            #expect(!BuiltInModel.isAllowedDownload(URL(string: url)!), "\(url)")
        }
    }

    @Test(arguments: [BuiltInModel.qwen3, .gemma4])
    func filesComeFromOneFixedRevision(model: BuiltInModel) {
        for file in model.files {
            let url = model.url(of: file)
            #expect(BuiltInModel.isAllowedDownload(url))
            #expect(url.absoluteString == "https://huggingface.co/\(model.repo)/resolve/\(model.revision)/\(file.name)")
        }
        #expect(model.revision.count == 40)
    }

    @Test func theDownloadIsAFewGigabytesAtMost() {
        #expect(model.bytes > 2_000_000_000)
        #expect(model.bytes < 3_000_000_000)
        #expect(!model.id.contains(":") && model.id.contains(" "), "never an Ollama name")
        #expect(!LocalModel.isCloud(model.id))
    }

    @Test(arguments: [BuiltInModel.qwen3, .gemma4])
    func completeOnlyWithEveryFileAtItsSize(model: BuiltInModel) throws {
        let temp = try TempFolder()
        let files = ModelFiles(model: model, root: temp.url)
        #expect(!files.isComplete)

        try FileManager.default.createDirectory(at: files.folder, withIntermediateDirectories: true)
        for file in model.files {
            let url = files.folder.appending(path: file.name)
            FileManager.default.createFile(atPath: url.path(percentEncoded: false), contents: nil)
            let handle = try FileHandle(forWritingTo: url)
            try handle.truncate(atOffset: UInt64(file.bytes))
            try handle.close()
        }
        #expect(files.isComplete)

        let config = files.folder.appending(path: "config.json")
        try Data("{}".utf8).write(to: config)
        #expect(!files.isComplete)
    }

    @Test func removeFreesTheModelAndAnUnfinishedDownload() throws {
        let temp = try TempFolder()
        let files = ModelFiles(model: model, root: temp.url)
        try FileManager.default.createDirectory(at: files.folder, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: files.partial, withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: files.partial.appending(path: "config.json"))

        try files.remove()
        #expect(!FileManager.default.fileExists(atPath: files.folder.path(percentEncoded: false)))
        #expect(!FileManager.default.fileExists(atPath: files.partial.path(percentEncoded: false)))
        try files.remove()
    }

    @Test func aFileWithTheWrongSizeOrContentsIsThrownAway() throws {
        let temp = try TempFolder()
        let hello = try temp.file("hello", "hello")
        #expect(try ModelFiles.sha256(of: hello) == "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824")

        let right = BuiltInModel.File(name: "hello", bytes: 5, sha256: "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824")
        try ModelFiles.check(hello, against: right)

        let wrongSize = BuiltInModel.File(name: "hello", bytes: 6, sha256: nil)
        #expect(throws: ModelDownloadError.wrongFile) { try ModelFiles.check(hello, against: wrongSize) }
        #expect(!FileManager.default.fileExists(atPath: hello.path(percentEncoded: false)))

        let other = try temp.file("other", "world")
        let wrongHash = BuiltInModel.File(name: "other", bytes: 5, sha256: right.sha256)
        #expect(throws: ModelDownloadError.wrongFile) { try ModelFiles.check(other, against: wrongHash) }
        #expect(!FileManager.default.fileExists(atPath: other.path(percentEncoded: false)))
    }
}

struct GemmaBuiltInTests {
    let gigabyte: UInt64 = 1 << 30

    @Test func gemmaComesFromThePinnedRevisionAtItsCheckedSize() {
        let gemma = BuiltInModel.gemma4
        #expect(gemma.repo == "mlx-community/gemma-4-12B-it-4bit")
        #expect(gemma.revision == "73bcf09092aa277861d5a191b989b666f7f32e8f")
        #expect(gemma.bytes == 6_773_371_194)
        #expect(Set(gemma.files.map(\.name)).count == gemma.files.count)
        #expect(
            Set(gemma.files.filter { $0.sha256 != nil }.map(\.name))
                == ["tokenizer.json", "model-00001-of-00002.safetensors", "model-00002-of-00002.safetensors"]
        )
        #expect(!gemma.id.contains(":") && gemma.id.contains(" "), "never an Ollama name")
        #expect(gemma.id != BuiltInModel.qwen3.id)
    }

    @Test func gemmaDownloadsBesideQwen3NotOverIt() throws {
        let temp = try TempFolder()
        let gemma = ModelFiles(model: .gemma4, root: temp.url)
        let qwen3 = ModelFiles(model: .qwen3, root: temp.url)
        #expect(!gemma.folder.path().hasPrefix(qwen3.folder.path()))
        #expect(!qwen3.folder.path().hasPrefix(gemma.folder.path()))
    }

    @Test func eightGigabyteMacsKeepQwen3() {
        #expect(BuiltInModel.forThisMac(memory: 8 * gigabyte) == .qwen3)
        #expect(BuiltInModel.forThisMac(memory: 8 * gigabyte - 1) == .qwen3)
        #expect(BuiltInModel.forThisMac(memory: 8 * gigabyte + 1) == .gemma4)
        #expect(BuiltInModel.forThisMac(memory: 16 * gigabyte) == .gemma4)
        #expect(BuiltInModel.forThisMac(memory: 36 * gigabyte) == .gemma4)
    }

    @Test func qwen3ReadsUntilGemmaIsComplete() {
        #expect(BuiltInModel.reading(own: .gemma4, ownComplete: false, ownFailed: false, qwen3Complete: true) == .qwen3)
        #expect(BuiltInModel.reading(own: .gemma4, ownComplete: true, ownFailed: false, qwen3Complete: true) == .gemma4)
        #expect(BuiltInModel.reading(own: .gemma4, ownComplete: true, ownFailed: false, qwen3Complete: false) == .gemma4)
        #expect(BuiltInModel.reading(own: .gemma4, ownComplete: false, ownFailed: false, qwen3Complete: false) == nil)
        #expect(BuiltInModel.reading(own: .qwen3, ownComplete: true, ownFailed: false, qwen3Complete: true) == .qwen3)
        #expect(BuiltInModel.reading(own: .qwen3, ownComplete: false, ownFailed: false, qwen3Complete: false) == nil)
    }

    @Test func qwen3ReadsAfterGemmaFailedWhileItIsHere() {
        #expect(BuiltInModel.reading(own: .gemma4, ownComplete: true, ownFailed: true, qwen3Complete: true) == .qwen3)
        #expect(BuiltInModel.reading(own: .gemma4, ownComplete: true, ownFailed: true, qwen3Complete: false) == .gemma4, "Nothing to fall back to")
        #expect(BuiltInModel.reading(own: .qwen3, ownComplete: true, ownFailed: true, qwen3Complete: true) == .qwen3)
    }

    private func fallback(gemma: FakeModel, qwen3: FakeModel, qwen3Complete: Bool = true) -> BuiltInFallback {
        BuiltInFallback(own: gemma, qwen3: qwen3, qwen3Complete: { qwen3Complete })
    }

    private func ask(_ reader: BuiltInFallback) async throws -> String {
        try await reader.answer(model: BuiltInModel.gemma4.id, messages: [.system("s"), .user("u")], format: .null, timeout: 5)
    }

    @Test func aGemmaFailureReadsTheLetterWithQwen3AndSaysSo() async throws {
        let gemma = FakeModel()
        gemma.whileAnswering = { throw CocoaError(.fileReadCorruptFile) }
        let qwen3 = FakeModel()
        let reader = fallback(gemma: gemma, qwen3: qwen3)

        #expect(try await ask(reader) == FakeModel.answer)
        #expect(reader.failed)
        #expect(qwen3.calls.count == 1)
        var failures = reader.failures.makeAsyncIterator()
        #expect(await failures.next() != nil)
    }

    @Test func anInvalidGemmaAnswerCountsAsAFailure() async throws {
        let gemma = FakeModel()
        let qwen3 = FakeModel()
        let reader = fallback(gemma: gemma, qwen3: qwen3)

        _ = try await reader.answer(
            model: BuiltInModel.gemma4.id, messages: [.system("Pick the card the letter is about"), .user("nonsense")], format: .null,
            timeout: 5
        )
        #expect(reader.failed)
        #expect(qwen3.calls.count == 1)
    }

    @Test func afterGemmasFirstValidAnswerItReadsAlone() async throws {
        let gemma = FakeModel()
        let qwen3 = FakeModel()
        let reader = fallback(gemma: gemma, qwen3: qwen3)

        _ = try await ask(reader)
        gemma.whileAnswering = { throw CocoaError(.fileReadCorruptFile) }
        await #expect(throws: CocoaError.self) { try await ask(reader) }
        #expect(!reader.failed)
        #expect(qwen3.calls.isEmpty)
    }

    @Test func withoutQwen3AGemmaFailureStaysGemmas() async throws {
        let gemma = FakeModel()
        gemma.whileAnswering = { throw CocoaError(.fileReadCorruptFile) }
        let qwen3 = FakeModel()
        let reader = fallback(gemma: gemma, qwen3: qwen3, qwen3Complete: false)

        await #expect(throws: CocoaError.self) { try await ask(reader) }
        #expect(!reader.failed)
        #expect(qwen3.calls.isEmpty)
    }

    @Test func retryGivesGemmaAnotherChance() async throws {
        let gemma = FakeModel()
        gemma.whileAnswering = { throw CocoaError(.fileReadCorruptFile) }
        let reader = fallback(gemma: gemma, qwen3: FakeModel())
        _ = try await ask(reader)
        #expect(gemma.calls.count == 1)
        _ = try await ask(reader)
        #expect(gemma.calls.count == 1, "Once failed, Qwen3 reads without asking Gemma first")
        reader.retry()
        #expect(!reader.failed)
    }

    @Test func aValidAnswerIsAJSONObject() {
        #expect(BuiltInModel.isValidAnswer(#"{"folder":"Home","title":"Invoice"}"#))
        #expect(BuiltInModel.isValidAnswer("{}"))
        #expect(!BuiltInModel.isValidAnswer(""))
        #expect(!BuiltInModel.isValidAnswer(#"{"folder":"Ho"#))
        #expect(!BuiltInModel.isValidAnswer("[1, 2]"))
        #expect(!BuiltInModel.isValidAnswer("Sure! Here is the JSON"))
        #expect(BuiltInModel.isValidAnswer(FakeModel.answer))
    }

    @Test func gemmaReadsOnceItIsComplete() {
        #expect(BuiltInModel.reading(own: .gemma4, ownComplete: true, ownFailed: false, qwen3Complete: true) == .gemma4)
    }

    @Test func theRouterSendsEachBuiltInModelToItsOwnReader() async throws {
        let gemma = FakeModel()
        let qwen3 = FakeModel()
        let router = ModelRouter(
            locals: [
                .init(id: BuiltInModel.gemma4.id, ready: { true }, reader: gemma),
                .init(id: BuiltInModel.qwen3.id, ready: { false }, reader: qwen3),
            ],
            ollama: FakeModel()
        )
        #expect(try await router.installedModels().first == BuiltInModel.gemma4.id)
        _ = try await router.answer(model: BuiltInModel.gemma4.id, messages: [.system("s"), .user("u")], format: .null, timeout: 5)
        #expect(gemma.calls.count == 1)
        #expect(qwen3.calls.isEmpty)
    }
}

struct ReadingEngineTests {
    @Test func ollamaWithALocalModelComesFirst() {
        let ollama = ReadingEngine.ollamaModel(installed: ["mistral:latest"], chosen: "mistral")
        #expect(ollama == "mistral:latest")
        let available = ReadingEngine.available(ollamaModel: ollama, builtInReady: true)
        #expect(available == [.ollama, .builtIn])
        #expect(!ReadingEngine.offersDownload(available: available))
    }

    @Test func ollamaUsesTheChosenModelElseTheFirstLocalOne() {
        #expect(ReadingEngine.ollamaModel(installed: ["llama3.2:3b", "mistral:latest"], chosen: "mistral") == "mistral:latest")
        #expect(ReadingEngine.ollamaModel(installed: ["llama3.2:3b"], chosen: "mistral") == "llama3.2:3b")
        #expect(ReadingEngine.ollamaModel(installed: ["kimi-k2:cloud", "llama3.2:3b"], chosen: "kimi-k2:cloud") == "llama3.2:3b")
        #expect(ReadingEngine.ollamaModel(installed: ["kimi-k2:cloud"], chosen: nil) == nil)
        #expect(ReadingEngine.ollamaModel(installed: [], chosen: "mistral") == nil)
        #expect(ReadingEngine.ollamaModel(installed: nil, chosen: "mistral") == nil)
    }

    @Test func ollamaPrefersGemmaOnlyWhenNoModelIsChosen() {
        let installed = ["llama3.2:3b", "mistral:latest", "gemma4:12b"]
        #expect(ReadingEngine.ollamaModel(installed: installed, chosen: "mistral") == "mistral:latest")
        #expect(ReadingEngine.ollamaModel(installed: installed, chosen: nil) == "gemma4:12b")
        #expect(ReadingEngine.ollamaModel(installed: installed, chosen: "gone") == "gemma4:12b")
        #expect(ReadingEngine.ollamaModel(installed: ["llama3.2:3b", "mistral:latest"], chosen: nil) == "llama3.2:3b")
    }

    @Test func getModelOnlyWhenNothingCanRead() {
        #expect(ReadingEngine.offersDownload(available: []))
        #expect(!ReadingEngine.offersDownload(available: [.ollama]))
        #expect(!ReadingEngine.offersDownload(available: [.builtIn]))
    }
}

struct ModelRouterTests {
    let builtIn = FakeModel()
    let ollama = FakeModel()

    func router(builtIn builtInReady: Bool = false) -> ModelRouter {
        ModelRouter(locals: [.init(id: BuiltInModel.qwen3.id, ready: { builtInReady }, reader: builtIn)], ollama: ollama)
    }

    @Test func listsTheBuiltInModelAndOllamas() async throws {
        #expect(try await router(builtIn: true).installedModels() == [BuiltInModel.qwen3.id, "mistral:latest"])
        #expect(try await router().installedModels() == ["mistral:latest"])
    }

    @Test func ollamaAwayDoesNotStopTheBuiltInModel() async throws {
        ollama.reachable = false
        #expect(try await router(builtIn: true).installedModels() == [BuiltInModel.qwen3.id])
        await #expect(throws: OllamaError.unreachable) { try await router().installedModels() }
    }

    @Test func eachCallGoesToItsModel() async throws {
        let router = router(builtIn: true)
        let messages: [ChatMessage] = [.system("s"), .user("u")]
        _ = try await router.answer(model: BuiltInModel.qwen3.id, messages: messages, format: .null, timeout: 5)
        _ = try await router.answer(model: "mistral", messages: messages, format: .null, timeout: 5)
        #expect(builtIn.calls.count == 1)
        #expect(ollama.calls.count == 1)
    }

    @Test func theSorterReadsWithTheBuiltInModelWhileOllamaIsAway() async throws {
        let h = try Harness()
        try h.inboxFile("Scan.pdf", "Made-up electricity bill")
        ollama.reachable = false
        h.settings.model = BuiltInModel.qwen3.id
        h.settings.localModel = h.settings.model
        let sorter = Sorter(
            settings: h.settings, documentReader: router(builtIn: true), localReader: router(builtIn: true), toDoWriter: h.toDo, textReader: FakeTextReader(),
            readiness: FileReadiness(stabilityInterval: .zero), now: { Harness.today }
        )

        await sorter.sortInbox()
        #expect(try h.inboxNames() == [Harness.sortedName])
        #expect(!builtIn.calls.isEmpty)
        #expect(ollama.calls.isEmpty)
    }

    @Test func theGuideNamesWhatOllamaNeedsNext() {
        func guide(checked: Bool = true, reachable: Bool = true, app: Bool = false, inUse: String? = nil, installed: Int = 0) -> OllamaGuideState {
            ReadingEngine.guide(checked: checked, reachable: reachable, appInstalled: app, inUse: inUse, installedCount: installed)
        }
        #expect(guide(checked: false) == .checking)
        #expect(guide(reachable: false) == .notInstalled)
        #expect(guide(reachable: false, app: true) == .notRunning)
        #expect(guide(installed: 0) == .getModel)
        #expect(guide(installed: 2) == .chooseModel)
        #expect(guide(inUse: "qwen3:8b", installed: 2) == .ready(model: "qwen3:8b"))
    }
}
