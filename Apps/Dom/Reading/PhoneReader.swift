#if os(iOS)
import DomCore
import DomSorting
import Foundation
import Observation

/// Reads new letters on this iPhone right after a scan or an import, when the household chose an online AI or Apple's AI
/// and this iPhone can read with it: the Mac's `Sorter` in its claimed scope, so the same steps name the letter once in
/// Inbox. Only the letter's text leaves, only through the online readers, after the gate.
@MainActor
@Observable
final class PhoneReader {
    static let installIDKey = "readerInstallID"
    static let answerTimeout: TimeInterval = 120

    private(set) var activity: SorterActivity = .allSorted
    /// The letter being read here now.
    private(set) var reading: DocumentID?
    /// Called after a letter was read here, so the app reads the folder again.
    @ObservationIgnored var read: (@MainActor () -> Void)?
    @ObservationIgnored let installID: String
    @ObservationIgnored private let readingChoice: ReadingChoiceModel
    @ObservationIgnored private let toDoWriter = ToDoWriter(name: Flavor.current.toDoName)
    @ObservationIgnored private var sorter: Sorter?
    @ObservationIgnored private var folder: DomFolder?
    @ObservationIgnored private var applied: SorterSettings?
    @ObservationIgnored private var time: BackgroundTime?
    @ObservationIgnored private var isPaused = false

    init(readingChoice: ReadingChoiceModel, defaults: UserDefaults = .standard) {
        self.readingChoice = readingChoice
        installID = defaults.string(forKey: Self.installIDKey) ?? UUID().uuidString
        defaults.set(installID, forKey: Self.installIDKey)
        readingChoice.changed = { [weak self] in self?.applySettings() }
    }

    /// The household chose an online AI or Apple's AI, and this iPhone has the key or Apple's AI.
    var canRead: Bool {
        switch readingChoice.choice?.reader {
        case .apple?: readingChoice.apple == .ready
        case let online? where online.isOnline: isFake || readingChoice.keyState(online) != .none
        default: false
        }
    }

    /// The Dom folder picked in Dom; called at launch and after each pick. Resumes this iPhone's fresh claims.
    func use(_ folder: DomFolder?) {
        guard folder != self.folder else { return }
        self.folder = folder
        applySettings()
        readSoon()
    }

    /// After a scan, an import or a refresh: a pass now. Nothing while this iPhone can't read, while it reads, or while
    /// it is stuck: the Sorter's own wait (5 s doubling to 60 s) retries, so a busy or refusing AI isn't asked every refresh.
    func readSoon() {
        guard canRead, !isBusyOrStuck, let sorter else { return }
        Task { await sorter.rescan() }
    }

    /// Reading now, waiting for the AI, or its key refused.
    var isBusyOrStuck: Bool {
        switch activity {
        case .reading, .waitingForAI, .waitingForOllama, .needsKey: true
        default: false
        }
    }

    /// The claim a scan or an import writes before its PDF lands in Inbox, so the Mac leaves the letter to this iPhone.
    /// `nil` while this iPhone can't read; photos aren't claimed (the Mac makes their PDF).
    /// Also none while the key is refused or locked, so letters this iPhone can't read now don't wait 30 minutes for the Mac.
    var claim: (@Sendable (URL) -> Void)? {
        guard canRead, activity != .needsKey, activity != .waitingForAI(.keyLocked), let folder else { return nil }
        let installID = installID
        return { file in
            guard file.pathExtension.lowercased() == "pdf", let id = try? DocumentID.of(fileAt: file) else { return }
            _ = try? ReadClaimStore(folder: folder).create(ReadClaim(installID: installID, device: .iPhone, claimedAt: .now), for: id)
        }
    }

    /// A choice this iPhone can't read with pauses its Sorter; a change it can read with reaches it (each starts a pass).
    private func applySettings() {
        guard let folder, canRead, let choice = readingChoice.choice else {
            if let sorter, !isPaused {
                isPaused = true
                Task { await sorter.pause(.off) }
            }
            return
        }
        let next = SorterSettings(
            folder: folder.root, answerTimeout: Self.answerTimeout, choice: choice,
            localModel: readingChoice.apple == .ready ? ReaderKind.appleModel : nil, place: .iPhone
        )
        guard let sorter else {
            applied = next
            return start(next)
        }
        let changed = next != applied
        // A key added or changed after a refusal: try again now.
        if !changed, activity == .needsKey { Task { await sorter.rescan() } }
        applied = next
        let resumes = isPaused
        isPaused = false
        Task {
            if changed { await sorter.update(next) }
            if resumes { await sorter.resume() }
        }
    }

    private func start(_ settings: SorterSettings) {
        let routers = routers()
        let sorter = Sorter(
            settings: settings,
            documentReader: routers.full,
            localReader: routers.local,
            toDoWriter: toDoWriter,
            scope: .claimed(installID: installID)
        )
        self.sorter = sorter
        let updates = sorter.statusUpdates
        Task { [weak self] in
            for await status in updates {
                self?.show(status)
            }
        }
        Task { await sorter.rescan() }
    }

    /// The household's readers on this iPhone: the full router for first reads, and a local-only one for every other step.
    private func routers() -> (full: ModelRouter, local: ModelRouter) {
        let apple = AppleReader()
        let none = NoOllama()
        let mistral: DocumentReading
        let claude: DocumentReading
        #if DOM_TEST
        if FakeReader.isOn {
            mistral = FakeReader()
            claude = FakeReader()
        } else {
            let mistralKey = readingChoice.mistralKey, claudeKey = readingChoice.claudeKey
            mistral = MistralReader { mistralKey.read() }
            claude = ClaudeReader { claudeKey.read() }
        }
        #else
        let mistralKey = readingChoice.mistralKey, claudeKey = readingChoice.claudeKey
        mistral = MistralReader { mistralKey.read() }
        claude = ClaudeReader { claudeKey.read() }
        #endif
        return (
            ModelRouter(locals: [], apple: apple, mistral: mistral, claude: claude, ollama: none),
            ModelRouter.localOnly(locals: [], apple: apple, ollama: none)
        )
    }

    // MARK: Sort this folder

    /// The model this iPhone reads Sort this folder with now (the household's choice, a key or Apple's AI here);
    /// `nil` when it can't read here.
    var sortModel: String? {
        guard let choice = readingChoice.choice else { return nil }
        let keys = Set([ReaderKind.mistral, .claude].filter { isFake || readingChoice.keyState($0) != .none })
        let ready = ReadingPlan.Ready(apple: readingChoice.apple == .ready, keys: keys)
        guard case .read(let model) = ReadingPlan.reader(choice: choice.reader, place: .iPhone, ready: ready, gate: .allowed)
        else { return nil }
        return model
    }

    /// A Sorter that reads these filed letters again on this iPhone, beside the one for new letters.
    func sortSorter(ids: [DocumentID]) -> Sorter? {
        guard let folder, let choice = readingChoice.choice else { return nil }
        let settings = SorterSettings(
            folder: folder.root, answerTimeout: Self.answerTimeout, choice: choice,
            localModel: readingChoice.apple == .ready ? ReaderKind.appleModel : nil, place: .iPhone
        )
        let routers = routers()
        return Sorter(
            settings: settings, documentReader: routers.full, localReader: routers.local, toDoWriter: toDoWriter,
            scope: .sortRun(ids: ids)
        )
    }

    /// Background time only while a letter is read, so a scan finishes reading when the app goes away.
    private func show(_ status: SorterStatus) {
        let wasReading = reading
        if activity != status.activity { activity = status.activity }
        if reading != status.reading { reading = status.reading }
        if reading != nil {
            if time == nil { time = BackgroundTime(name: "Read a new letter") }
        } else {
            time?.end()
            time = nil
        }
        if wasReading != nil, reading != wasReading { read?() }
    }

    private var isFake: Bool {
        #if DOM_TEST
        FakeReader.isOn
        #else
        false
        #endif
    }
}

/// The iPhone has no Ollama: it lists nothing and never answers, so nothing is sent anywhere.
private struct NoOllama: DocumentReading {
    func installedModels() async throws -> [String] { [] }

    func answer(model: String, messages: [ChatMessage], format: JSONValue, timeout: TimeInterval) async throws -> String {
        throw OllamaError.unreachable
    }
}
#endif
