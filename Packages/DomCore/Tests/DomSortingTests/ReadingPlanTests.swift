import DomCore
@testable import DomSorting
import Testing

struct ReadingPlanTests {
    typealias Ready = ReadingPlan.Ready

    static let gemma = BuiltInModel.gemma4.id
    static let apple = ReaderKind.appleModel
    static let nothing = Ready()
    static let everything = Ready(builtIn: gemma, apple: true, ollama: "llama3.2", keys: [.mistral, .claude])

    func plan(_ choice: ReaderKind?, _ place: ReadPlace, _ ready: Ready, gate: OnlineGate.Verdict = .allowed) -> ReadingPlan.Outcome {
        ReadingPlan.reader(choice: choice, place: place, ready: ready, gate: gate)
    }

    // MARK: Online choice

    @Test(arguments: [ReadPlace.mac, .iPhone])
    func onlineReadsWhenTheGateAllowsAndTheKeyIsHere(place: ReadPlace) {
        #expect(plan(.mistral, place, Self.everything) == .read(model: MistralReader.id))
        #expect(plan(.claude, place, Ready(keys: [.claude])) == .read(model: ClaudeReader.id))
    }

    @Test func onlineWithTheGateSayingLocalReadsLocallyInTheMacsOrder() {
        for reason in [OnlineGate.Reason.folder, .health, .mePapers] {
            #expect(plan(.mistral, .mac, Self.everything, gate: .local(reason)) == .read(model: Self.gemma))
        }
        #expect(plan(.claude, .mac, Ready(apple: true, ollama: "llama3.2", keys: [.claude]), gate: .local(.health)) == .read(model: "llama3.2"))
        #expect(plan(.claude, .mac, Ready(apple: true, keys: [.claude]), gate: .local(.health)) == .read(model: Self.apple))
        #expect(plan(.claude, .mac, Ready(keys: [.claude]), gate: .local(.health)) == .wait(.noLocalReader))
    }

    @Test func onlineWithTheGateSayingLocalOnTheIPhoneUsesApplesAIElseLeaves() {
        #expect(plan(.mistral, .iPhone, Self.everything, gate: .local(.health)) == .read(model: Self.apple))
        #expect(plan(.mistral, .iPhone, Ready(builtIn: Self.gemma, ollama: "llama3.2", keys: [.mistral]), gate: .local(.folder)) == .leave)
    }

    @Test func onlineWithoutTheKeyHereReadsLocally() {
        #expect(plan(.mistral, .mac, Ready(builtIn: Self.gemma, keys: [.claude])) == .read(model: Self.gemma))
        #expect(plan(.claude, .mac, Self.nothing) == .wait(.noLocalReader))
        #expect(plan(.claude, .iPhone, Ready(apple: true)) == .read(model: Self.apple))
        #expect(plan(.claude, .iPhone, Self.nothing) == .leave)
    }

    // MARK: Apple's AI

    @Test(arguments: [ReadPlace.mac, .iPhone])
    func appleReadsWhenAvailable(place: ReadPlace) {
        #expect(plan(.apple, place, Self.everything) == .read(model: Self.apple))
    }

    @Test func appleUnavailableWaitsOnTheMacAndLeavesOnTheIPhone() {
        let noApple = Ready(builtIn: Self.gemma, ollama: "llama3.2", keys: [.mistral])
        #expect(plan(.apple, .mac, noApple) == .wait(.appleUnavailable))
        #expect(plan(.apple, .iPhone, noApple) == .leave)
    }

    // MARK: Dom's own AI

    @Test func ownAIReadsOnTheMacWhenCompleteElseAppleElseWaitsForTheDownload() {
        #expect(plan(.builtIn, .mac, Self.everything) == .read(model: Self.gemma))
        #expect(plan(.builtIn, .mac, Ready(builtIn: BuiltInModel.qwen3.id)) == .read(model: BuiltInModel.qwen3.id))
        #expect(plan(.builtIn, .mac, Ready(apple: true, ollama: "llama3.2")) == .read(model: Self.apple))
        #expect(plan(.builtIn, .mac, Ready(ollama: "llama3.2")) == .wait(.download))
    }

    @Test func ownAIAndOllamaLeaveOnTheIPhone() {
        #expect(plan(.builtIn, .iPhone, Self.everything) == .leave)
        #expect(plan(.ollama, .iPhone, Self.everything) == .leave)
    }

    // MARK: Ollama

    @Test func ollamaReadsOnTheMacWhenRunningElseWaits() {
        #expect(plan(.ollama, .mac, Self.everything) == .read(model: "llama3.2"))
        #expect(plan(.ollama, .mac, Ready(builtIn: Self.gemma, apple: true)) == .wait(.ollama))
    }

    // MARK: No choice

    @Test func noChoiceReadsLocally() {
        #expect(plan(nil, .mac, Self.everything) == .read(model: Self.gemma))
        #expect(plan(nil, .mac, Self.nothing) == .wait(.noLocalReader))
        #expect(plan(nil, .iPhone, Self.everything) == .read(model: Self.apple))
        #expect(plan(nil, .iPhone, Self.nothing) == .leave)
    }

    // MARK: The local reader and what is ready

    @Test func theLocalReaderFollowsTheSameOrderAndIsNeverOnline() {
        #expect(ReadingPlan.localReader(place: .mac, ready: Self.everything) == Self.gemma)
        #expect(ReadingPlan.localReader(place: .mac, ready: Ready(apple: true, ollama: "llama3.2")) == "llama3.2")
        #expect(ReadingPlan.localReader(place: .mac, ready: Ready(apple: true, keys: [.mistral])) == Self.apple)
        #expect(ReadingPlan.localReader(place: .mac, ready: Ready(keys: [.mistral, .claude])) == nil)
        #expect(ReadingPlan.localReader(place: .iPhone, ready: Self.everything) == Self.apple)
        #expect(ReadingPlan.localReader(place: .iPhone, ready: Ready(builtIn: Self.gemma, ollama: "llama3.2")) == nil)
    }

    @Test func readyComesFromTheRoutersList() {
        let installed = [BuiltInModel.qwen3.id, Self.gemma, Self.apple, MistralReader.id, "llama3.2:latest", "gemma4:12b", "kimi-k2:cloud"]
        let ready = Ready(installed: installed, ollamaChosen: "llama3.2")
        #expect(ready == Ready(builtIn: Self.gemma, apple: true, ollama: "llama3.2:latest", keys: [.mistral]))
        #expect(Ready(installed: ["kimi-k2:cloud"], ollamaChosen: "kimi-k2:cloud").ollama == nil)
        #expect(Ready(installed: [], ollamaChosen: nil) == Self.nothing)
    }

    @Test func modelIdsMapToTheirReaders() {
        #expect(ReaderKind(model: Self.gemma) == .builtIn)
        #expect(ReaderKind(model: BuiltInModel.qwen3.id) == .builtIn)
        #expect(ReaderKind(model: Self.apple) == .apple)
        #expect(ReaderKind(model: MistralReader.id) == .mistral)
        #expect(ReaderKind(model: ClaudeReader.id) == .claude)
        #expect(ReaderKind(model: "mistral:latest") == .ollama)
        #expect(ReaderKind.mistral.isOnline && ReaderKind.claude.isOnline)
        #expect(!ReaderKind.apple.isOnline && !ReaderKind.builtIn.isOnline && !ReaderKind.ollama.isOnline)
    }
}

struct RouterByIDTests {
    static let messages: [ChatMessage] = [.system("Made-up instructions"), .user("A made-up letter")]

    @Test func aLocalOnlyRouterRefusesOnlineIdsAndListsNoOnlineReader() async throws {
        let online = RecordingOnlineReader()
        let full = ModelRouter(locals: [], mistral: online, claude: online, ollama: FakeModel())
        let local = ModelRouter.localOnly(locals: [], ollama: FakeModel())
        #expect(try await full.installedModels().contains(MistralReader.id))
        #expect(try await !local.installedModels().contains(MistralReader.id))
        for id in [MistralReader.id, ClaudeReader.id] {
            await #expect(throws: OnlineNotAllowed()) {
                try await local.answer(model: id, messages: Self.messages, format: .null, timeout: 5)
            }
        }
        #expect(online.calls.isEmpty)
        _ = try await full.answer(model: ClaudeReader.id, messages: Self.messages, format: .null, timeout: 5)
        #expect(online.calls == [Self.messages])
    }

    @Test func eachIdGoesToItsReader() async throws {
        let apple = FakeModel()
        let ollama = FakeModel()
        let router = ModelRouter(locals: [], apple: apple, ollama: ollama)
        _ = try await router.answer(model: ReaderKind.appleModel, messages: Self.messages, format: .null, timeout: 5)
        _ = try await router.answer(model: "mistral", messages: Self.messages, format: .null, timeout: 5)
        #expect(apple.calls.count == 1)
        #expect(ollama.calls.count == 1)
        await #expect(throws: AppleReaderError.notReady) {
            try await ModelRouter(locals: [], ollama: ollama).answer(model: ReaderKind.appleModel, messages: [], format: .null, timeout: 5)
        }
    }

    // MARK: The first reading.json

    @Test func theFirstChoiceIsWhatReadsTodayElseTheOwnersPickElseDomsOwnAI() {
        func first(_ preferred: ReadingSource?, _ available: [ReadingSource]) -> ReaderKind? {
            ReadingChoice.first(preferred: preferred, available: available, ollamaModel: "llama3.2").reader
        }
        #expect(first(nil, [.ollama, .builtIn]) == .ollama, "Dom's old order: Ollama first")
        #expect(first(.builtIn, [.ollama, .builtIn]) == .builtIn, "The owner's pick while it can read")
        #expect(first(.builtIn, [.ollama]) == .ollama, "What reads today beats a pick that can't")
        #expect(first(nil, [.builtIn]) == .builtIn)
        #expect(first(.ollama, []) == .ollama, "Nothing reads: the owner's pick")
        #expect(first(nil, []) == .builtIn, "Nothing reads, nothing picked: Dom's own AI")
    }

    @Test func theFirstChoiceKeepsTheOllamaModelAndTheDefaultExclusions() {
        let choice = ReadingChoice.first(preferred: nil, available: [.ollama], ollamaModel: "llama3.2")
        #expect(choice == ReadingChoice(reader: .ollama, ollamaModel: "llama3.2"))
        #expect(choice.excludedFolders == ["Health"])
        #expect(choice.mePapersExcluded)
    }
}
