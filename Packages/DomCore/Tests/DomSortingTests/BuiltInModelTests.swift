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

    @Test func filesComeFromOneFixedRevision() {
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

    @Test func completeOnlyWithEveryFileAtItsSize() throws {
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

struct ReadingEngineTests {
    @Test func ollamaWithALocalModelComesFirst() {
        let ollama = ReadingEngine.ollamaModel(installed: ["mistral:latest"], chosen: "mistral")
        #expect(ollama == "mistral:latest")
        let available = ReadingEngine.available(ollamaModel: ollama, builtInReady: true)
        #expect(available == [.ollama, .builtIn])
        #expect(ReadingEngine.choose(preferred: nil, available: available) == .ollama)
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

    @Test func elseTheBuiltInModel() {
        #expect(ReadingEngine.choose(preferred: nil, available: ReadingEngine.available(ollamaModel: nil, builtInReady: true)) == .builtIn)
    }

    @Test func theOwnersPickWinsWhileItCanRead() {
        #expect(ReadingEngine.choose(preferred: .builtIn, available: [.ollama, .builtIn]) == .builtIn)
        #expect(ReadingEngine.choose(preferred: .builtIn, available: [.ollama]) == .ollama)
    }

    @Test func getModelOnlyWhenNothingCanRead() {
        #expect(ReadingEngine.offersDownload(available: []))
        #expect(!ReadingEngine.offersDownload(available: [.ollama]))
        #expect(!ReadingEngine.offersDownload(available: [.builtIn]))
        #expect(ReadingEngine.choose(preferred: .ollama, available: []) == nil)
    }

    @Test func theReaderIsSetToTheModelInUse() {
        #expect(ReadingEngine.model(for: .ollama, ollamaModel: "mistral:latest", chosen: "mistral") == "mistral:latest")
        #expect(ReadingEngine.model(for: .builtIn, ollamaModel: nil, chosen: "mistral") == BuiltInModel.qwen3.id)
        #expect(ReadingEngine.model(for: nil, ollamaModel: nil, chosen: "mistral") == "mistral")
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
        h.settings.model = ReadingEngine.model(for: .builtIn, ollamaModel: nil, chosen: "mistral")
        let sorter = Sorter(
            settings: h.settings, documentReader: router(builtIn: true), toDoWriter: h.toDo, textReader: FakeTextReader(),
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
