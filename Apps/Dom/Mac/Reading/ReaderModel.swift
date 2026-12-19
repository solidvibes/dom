#if os(macOS)
import AppKit
import DomCore
import DomSorting
import EventKit
import Observation

enum ModelDownload: Equatable {
    case idle
    /// How much is done (0...1), when it is known.
    case downloading(Double?)
    case failed

    var isDownloading: Bool {
        if case .downloading = self { return true }
        return false
    }
}

/// Reminders or Calendar for the reader's to-dos: allowed, still to be asked, or turned off in System Settings.
enum ToDoAccessState: Equatable {
    case allowed
    case ask
    case denied

    init(_ kind: AccessKind) {
        self = kind.isGranted ? .allowed : kind.isUndecided ? .ask : .denied
    }
}

/// Reads new letters in Dom › Inbox on this Mac, in Dom's own process, when this install is the named reader.
/// The folder is only ever the one picked in Dom (its bookmark), never a path from settings.
@MainActor
@Observable
final class ReaderModel {
    private(set) var activity: SorterActivity = .allSorted
    private(set) var needsLook: [NeedsLookItem] = []
    private(set) var isReadingOn: Bool
    private(set) var isPaused = false
    /// Who reads this folder, as last seen; refreshed while reading is off here.
    private(set) var verdict: ReaderVerdict = .noneNamed
    /// This Mac's own state while it is the named reader, for the Inbox line; `nil` when another Mac reads.
    var liveState: ReaderState? {
        if isReadingOn { return activity.readerState(pauseReason: .paused) }
        return verdict == .thisMac ? .off : nil
    }

    var isNamedReader: Bool { liveState != nil }

    /// This Mac stopped reading because another one took the role: its name.
    private(set) var lostTo: String?
    private(set) var installedModels: [String] = []
    private(set) var ollamaReachable = true
    /// Set once the first answer (or no answer) from Ollama came in.
    private(set) var ollamaChecked = false
    /// The Ollama app, looked for only when nothing answers on 127.0.0.1.
    private(set) var ollamaApp: URL?
    private(set) var download: ModelDownload = .idle
    /// This Mac's own built-in model (Gemma 4, or Qwen3 4B with 8 GB of memory or less) has every file.
    private(set) var ownModelReady: Bool
    /// Qwen3 4B from before, on a Mac whose own model is Gemma 4: it reads until Gemma is complete and goes once Gemma
    /// has answered.
    private(set) var qwen3Ready: Bool
    /// Gemma 4 failed to load or answer here since Dom opened, so Qwen3 4B reads.
    private(set) var gemmaFailed = false
    /// The model built into Dom that reads now: downloaded into the app's own container, run with MLX.
    var readingBuiltIn: BuiltInModel? {
        BuiltInModel.reading(own: builtIn, ownComplete: ownModelReady, ownFailed: gemmaFailed, qwen3Complete: qwen3Ready)
    }
    var builtInReady: Bool { readingBuiltIn != nil }
    private(set) var builtInDownload: ModelDownload = .idle
    private(set) var remindersAccess = ToDoAccessState(.reminders)
    private(set) var calendarAccess = ToDoAccessState(.calendar)
    let loginItem = LoginItem()
    /// This Mac was asked how Dom should read; until then the Mac window asks once (installs from before the choice).
    private(set) var readingChoiceAsked: Bool

    /// The Ollama model the household chose; before `reading.json`, the one picked on this Mac.
    var model: String? {
        get { readingChoice.choice.map(\.ollamaModel) ?? preferences.model }
        set { readingChoice.chooseOllama(newValue) }
    }

    var answerTimeout: TimeInterval {
        didSet {
            preferences.save(answerTimeout: answerTimeout)
            applySettings()
        }
    }

    @ObservationIgnored private let preferences: ReaderPreferences
    @ObservationIgnored let readingChoice: ReadingChoiceModel
    @ObservationIgnored let identity: ReaderIdentity
    @ObservationIgnored private let ollama = OllamaClient()
    @ObservationIgnored let builtIn: BuiltInModel
    @ObservationIgnored private let builtInFiles: ModelFiles
    @ObservationIgnored private let builtInReader: BuiltInReader
    /// Qwen3 4B's files and reader on a Mac whose own model is Gemma 4; `nil` where Qwen3 is the own model.
    @ObservationIgnored private let qwen3: (files: ModelFiles, reader: BuiltInReader)?
    /// Gemma 4 with Qwen3 4B behind it until Gemma's first valid answer; `nil` where Qwen3 is the own model.
    @ObservationIgnored private let fallback: BuiltInFallback?
    @ObservationIgnored private var qwen3Retired = false
    @ObservationIgnored private var appliedSettings: SorterSettings?
    @ObservationIgnored private var builtInTask: Task<Void, Never>?
    @ObservationIgnored private let toDoWriter = ToDoWriter(name: Flavor.current.toDoName)
    @ObservationIgnored private var sorter: Sorter?
    @ObservationIgnored private var folder: URL?
    @ObservationIgnored private var watcher: InboxWatcher?
    /// Held only while a letter is read, so App Nap doesn't stall it with the window closed.
    @ObservationIgnored private var readingActivity: NSObjectProtocol?

    init(readingChoice: ReadingChoiceModel) {
        let preferences = ReaderPreferences()
        self.preferences = preferences
        self.readingChoice = readingChoice
        identity = ReaderIdentity(id: preferences.installID, name: ReaderIdentity.macName)
        isReadingOn = preferences.readingOn
        answerTimeout = preferences.answerTimeout
        readingChoiceAsked = preferences.readingChoiceAsked
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let models = support.appending(path: "Models", directoryHint: .isDirectory)
        let builtIn = BuiltInModel.forThisMac(memory: ProcessInfo.processInfo.physicalMemory)
        self.builtIn = builtIn
        builtInFiles = ModelFiles(model: builtIn, root: models)
        builtInReader = BuiltInReader(files: builtInFiles)
        ownModelReady = builtInFiles.isComplete
        if builtIn == .qwen3 {
            qwen3 = nil
            fallback = nil
            qwen3Ready = false
        } else {
            let files = ModelFiles(model: .qwen3, root: models)
            let reader = BuiltInReader(files: files)
            qwen3 = (files, reader)
            fallback = BuiltInFallback(own: builtInReader, qwen3: reader, qwen3Complete: { files.isComplete })
            qwen3Ready = files.isComplete
        }
        readingChoice.changed = { [weak self] in self?.applySettings() }
    }

    /// The Dom folder picked in Dom; called at launch and after each pick.
    func use(_ folder: URL?) {
        guard folder != self.folder else { return }
        self.folder = folder
        guard let folder else { return }
        if watcher == nil {
            watcher = InboxWatcher { [weak self] in self?.tick() }
        }
        watcher?.watch(DomFolder(root: folder).inbox)
        if sorter != nil {
            applySettings()
        } else {
            start(folder)
        }
        refreshVerdict()
    }

    /// After an action in Dom (a read again, a dropped file): a pass now instead of at the next minute.
    func rescan() {
        guard isReadingOn, let sorter else { return }
        Task { await sorter.rescan() }
    }

    /// "Read new letters on this Mac" and "Read here instead": names this Mac as the reader and starts reading.
    func readHere() {
        guard let folder else { return }
        do {
            try ReaderRole.claim(in: DomFolder(root: folder), by: identity, oldSorterRunning: Self.oldSorterRunning, now: .now)
        } catch {
            refreshVerdict()
            return
        }
        lostTo = nil
        setReadingOn(true)
        writeFirstChoiceIfMissing()
        Task {
            _ = await toDoWriter.requestAccess()
            if let sorter { await sorter.rescan() }
        }
    }

    func markReadingChoiceAsked() {
        readingChoiceAsked = true
        preferences.saveReadingChoiceAsked()
    }

    func stopReading() {
        setReadingOn(false)
    }

    func togglePause() {
        isPaused.toggle()
        let paused = isPaused
        guard let sorter else { return }
        Task {
            if paused { await sorter.pause(.paused) } else { await sorter.resume() }
        }
    }

    func refreshModels() async {
        do {
            installedModels = try await ollama.installedModels()
            ollamaReachable = true
            ollamaApp = nil
        } catch {
            ollamaReachable = false
            ollamaApp = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.ollamaBundleID)
        }
        ollamaChecked = true
        applySettings()
        writeFirstChoiceIfMissing()
    }

    /// The Ollama model that can read now: running here, local, the chosen one else the first.
    var ollamaInUse: String? {
        ReadingEngine.ollamaModel(installed: ollamaChecked && ollamaReachable ? installedModels : nil, chosen: model)
    }

    /// What Ollama and the built-in model can read with now.
    var available: [ReadingSource] {
        ReadingEngine.available(ollamaModel: ollamaInUse, builtInReady: builtInReady)
    }

    /// What is ready on this Mac, as `ReadingPlan` needs it.
    var ready: ReadingPlan.Ready {
        ReadingPlan.Ready(
            builtIn: readingBuiltIn?.id, apple: readingChoice.apple == .ready, ollama: ollamaInUse,
            keys: Set([ReaderKind.mistral, .claude].filter { readingChoice.keyState($0) != .none })
        )
    }

    /// The model that reads new letters here now, by the household's choice: Apple's AI while Gemma downloads, a local
    /// one while this Mac has no key for the online AI. `nil` while it waits. A letter the gate keeps offline is read by
    /// `localModel`.
    var readingModel: String? {
        guard case .read(let model) = ReadingPlan.reader(choice: readingChoice.choice?.reader, place: .mac, ready: ready, gate: .allowed)
        else { return nil }
        return model
    }

    /// The local model, for letters kept offline and every step that never goes online.
    var localModel: String? {
        ReadingPlan.localReader(place: .mac, ready: ready)
    }

    /// Ollama or the built-in model when one of them reads new letters here; `nil` for Apple's AI, an online AI or a wait.
    var source: ReadingSource? {
        switch readingModel.map(ReaderKind.init(model:)) {
        case .ollama?: .ollama
        case .builtIn?: .builtIn
        default: nil
        }
    }

    /// Makes Ollama or the built-in model the household's AI.
    func read(with source: ReadingSource, ollamaModel: String? = nil) {
        switch source {
        case .ollama: readingChoice.chooseOllama(ollamaModel ?? model)
        case .builtIn: readingChoice.choose(.builtIn)
        }
    }

    /// What reading with Ollama needs next, for the guide in first run and Settings › Reading.
    var guide: OllamaGuideState {
        ReadingEngine.guide(
            checked: ollamaChecked, reachable: ollamaReachable, appInstalled: ollamaApp != nil,
            inUse: ollamaInUse, installedCount: installedModels.count
        )
    }

    /// Downloads this Mac's own built-in model into the app's container, after the person confirmed its name and size.
    /// Offered while nothing else on this Mac can read, or beside a Qwen3 4B from before; reading uses it once it is there.
    func getBuiltInModel() {
        guard !builtInDownload.isDownloading else { return }
        builtInDownload = .downloading(nil)
        let files = builtInFiles
        builtInTask = Task {
            do {
                try await files.download { done in
                    await MainActor.run {
                        if self.builtInDownload.isDownloading { self.builtInDownload = .downloading(done) }
                    }
                }
                builtInDownload = .idle
                ownModelReady = files.isComplete
                fallback?.retry()
                gemmaFailed = false
                if ownModelReady, let qwen3 { await qwen3.reader.unload() }
                applySettings()
                rescan()
            } catch is CancellationError {
                builtInDownload = .idle
            } catch {
                builtInDownload = .failed
            }
        }
    }

    /// Stops the download; files already finished stay, so getting it again fetches only the rest.
    func cancelBuiltInDownload() {
        builtInTask?.cancel()
        builtInTask = nil
        builtInDownload = .idle
    }

    /// Removes the built-in model and frees its space.
    func removeBuiltInModel() {
        ownModelReady = false
        fallback?.retry()
        gemmaFailed = false
        applySettings()
        let files = builtInFiles
        let reader = builtInReader
        Task {
            await reader.unload()
            try? files.remove()
        }
    }

    func getOllama() {
        NSWorkspace.shared.open(Self.ollamaDownload)
    }

    func openOllama() {
        guard let ollamaApp else { return }
        NSWorkspace.shared.openApplication(at: ollamaApp, configuration: NSWorkspace.OpenConfiguration())
    }

    /// Asks Ollama on this Mac to download the recommended model, after the person confirmed its name and size.
    /// Chooses it when it's done, unless a model that is installed here is already chosen.
    func getRecommendedModel() {
        guard !download.isDownloading else { return }
        download = .downloading(nil)
        let name = LocalModel.recommended.name
        Task {
            do {
                try await ollama.pull(name) { done in
                    await MainActor.run { self.download = .downloading(done) }
                }
                await refreshModels()
                if model.map({ !installedModels.contains($0) }) ?? true {
                    model = LocalModel.installedName(of: name, in: installedModels)
                }
                download = .idle
            } catch {
                download = .failed
            }
        }
    }

    func access(_ kind: AccessKind) -> ToDoAccessState {
        kind == .reminders ? remindersAccess : calendarAccess
    }

    /// Asks with the reader's own writer, so its first letter after the yes is seen.
    func allow(_ kind: AccessKind) async {
        await toDoWriter.requestAccess(kind == .reminders ? .reminder : .event)
        refreshToDoAccess()
    }

    func refreshToDoAccess() {
        remindersAccess = ToDoAccessState(.reminders)
        calendarAccess = ToDoAccessState(.calendar)
    }

    func revealInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    private func start(_ folder: URL) {
        let routers = routers()
        let first = settings(folder)
        appliedSettings = first
        let sorter = Sorter(
            settings: first,
            documentReader: routers.full,
            localReader: routers.local,
            toDoWriter: toDoWriter,
            scope: .namedReader(identity),
            oldSorterRunning: { await MainActor.run { Self.oldSorterRunning } },
            paused: !isReadingOn ? .off : isPaused ? .paused : nil
        )
        self.sorter = sorter
        let updates = sorter.statusUpdates
        Task { [weak self] in
            for await status in updates {
                self?.show(status)
            }
        }
        if let fallback {
            let validAnswers = builtInReader.validAnswers
            Task { [weak self] in
                for await _ in validAnswers {
                    self?.retireQwen3()
                }
            }
            let failures = fallback.failures
            let gemma = builtInReader
            Task { [weak self] in
                for await _ in failures {
                    self?.gemmaFailed = true
                    self?.applySettings()
                    await gemma.unload()
                }
            }
        }
        // Ollama is asked first, so the first letter goes to the model Dom's order picks.
        Task {
            await refreshModels()
            guard isReadingOn else { return }
            _ = await toDoWriter.requestAccess()
            await sorter.rescan()
        }
    }

    /// The household's readers on this Mac: the full router for first reads and Read again, and a local-only one for
    /// every other step.
    private func routers() -> (full: ModelRouter, local: ModelRouter) {
        let files = builtInFiles
        var locals: [ModelRouter.Local] = [.init(id: builtIn.id, ready: { files.isComplete }, reader: builtInReader)]
        if let qwen3, let fallback {
            let qwen3Files = qwen3.files
            let own = builtIn
            locals = [
                .init(
                    id: own.id,
                    ready: {
                        BuiltInModel.reading(
                            own: own, ownComplete: files.isComplete, ownFailed: fallback.failed, qwen3Complete: qwen3Files.isComplete
                        ) == own
                    },
                    reader: fallback
                ),
                .init(id: BuiltInModel.qwen3.id, ready: { qwen3Files.isComplete }, reader: qwen3.reader),
            ]
        }
        let apple = AppleReader()
        let mistralKey = readingChoice.mistralKey
        let claudeKey = readingChoice.claudeKey
        return (
            ModelRouter(
                locals: locals, apple: apple, mistral: MistralReader { mistralKey.read() }, claude: ClaudeReader { claudeKey.read() },
                ollama: ollama
            ),
            ModelRouter.localOnly(locals: locals, apple: apple, ollama: ollama)
        )
    }

    // MARK: Sort this folder

    /// A Sorter that reads these filed letters again on this Mac, beside the one for new letters, with the same readers
    /// and settings. `readingModel` says whether this Mac can read now.
    func sortSorter(ids: [DocumentID]) -> Sorter? {
        guard let folder else { return nil }
        let routers = routers()
        return Sorter(
            settings: settings(folder), documentReader: routers.full, localReader: routers.local, toDoWriter: toDoWriter,
            scope: .sortRun(ids: ids)
        )
    }

    /// Removes Qwen3 4B after this Mac's own model gave a valid answer, so it works here. Not when that model was
    /// removed while it read.
    private func retireQwen3() {
        guard let qwen3, !qwen3Retired, ownModelReady else { return }
        qwen3Retired = true
        qwen3Ready = false
        Task {
            await qwen3.reader.unload()
            try? qwen3.files.remove()
        }
    }

    private func show(_ status: SorterStatus) {
        watcher?.watchAgainIfNeeded()
        activity = status.activity
        needsLook = status.needsLook
        if case .reading = status.activity {
            if readingActivity == nil {
                readingActivity = ProcessInfo.processInfo.beginActivity(
                    options: .userInitiatedAllowingIdleSystemSleep, reason: "Reading a letter"
                )
            }
        } else if let readingActivity {
            ProcessInfo.processInfo.endActivity(readingActivity)
            self.readingActivity = nil
        }
        if case .otherReader(let name) = status.activity, isReadingOn {
            lostTo = name
            verdict = .otherMac(name: name)
            setReadingOn(false)
        }
    }

    private func tick() {
        Task {
            await readingChoice.refresh()
            await refreshModels()
        }
        if isReadingOn {
            rescan()
        } else {
            refreshVerdict()
        }
    }

    private func refreshVerdict() {
        guard let folder else { return }
        verdict = ReaderRole.verdict(
            ReaderHeartbeat.read(in: DomFolder(root: folder)), me: identity, oldSorterRunning: Self.oldSorterRunning, now: .now
        )
    }

    static let ollamaBundleID = "com.electron.ollama"
    static let ollamaDownload = URL(string: "https://ollama.com/download")!

    /// Dom Sorter running on this Mac, found by its bundle ID.
    private static var oldSorterRunning: Bool {
        NSWorkspace.shared.runningApplications.contains {
            ReaderRole.isOldSorter(bundleID: $0.bundleIdentifier, test: Flavor.current.isTest)
        }
    }

    private func setReadingOn(_ on: Bool) {
        isReadingOn = on
        preferences.save(readingOn: on)
        guard let sorter else { return }
        Task {
            if on && !isPaused { await sorter.resume() } else if !on { await sorter.pause(.off) }
        }
        if !on { refreshVerdict() }
    }

    private func settings(_ folder: URL) -> SorterSettings {
        SorterSettings(
            folder: folder, model: readingModel, answerTimeout: answerTimeout, choice: readingChoice.choice,
            localModel: localModel, place: .mac
        )
    }

    /// Only a change reaches the Sorter: each update starts a pass.
    private func applySettings() {
        guard let folder, let sorter else { return }
        let next = settings(folder)
        guard next != appliedSettings else { return }
        appliedSettings = next
        Task { await sorter.update(next) }
    }

    /// A Mac from before the choice writes the first `reading.json` with what reads here today, once Ollama answered or
    /// didn't. Only the reader writes it, and never over a file that is there.
    private func writeFirstChoiceIfMissing() {
        guard isReadingOn, ollamaChecked, readingChoice.choice == nil else { return }
        readingChoice.createFirst(
            ReadingChoice.first(preferred: preferences.source, available: available, ollamaModel: ollamaInUse ?? preferences.model)
        )
    }
}
#endif
