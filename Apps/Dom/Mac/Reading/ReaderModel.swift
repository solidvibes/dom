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
    enum Key {
        static let installID = "readerInstallID"
        static let readingOn = "readingOn"
        static let model = "readerModel"
        static let answerTimeout = "readerAnswerTimeout"
        static let source = "readerSource"
    }

    static let timeoutRange: ClosedRange<TimeInterval> = 30...3600

    private(set) var activity: SorterActivity = .allSorted
    private(set) var needsLook: [NeedsLookItem] = []
    private(set) var isReadingOn: Bool
    private(set) var isPaused = false
    /// Who reads this folder, as last seen; refreshed while reading is off here.
    private(set) var verdict: ReaderVerdict = .noneNamed
    /// This Mac stopped reading because another one took the role: its name.
    private(set) var lostTo: String?
    private(set) var installedModels: [String] = []
    private(set) var ollamaReachable = true
    /// Set once the first answer (or no answer) from Ollama came in.
    private(set) var ollamaChecked = false
    /// The Ollama app, looked for only when nothing answers on 127.0.0.1.
    private(set) var ollamaApp: URL?
    private(set) var download: ModelDownload = .idle
    /// The model built into Dom: downloaded into the app's own container, run with MLX.
    private(set) var builtInReady: Bool
    private(set) var builtInDownload: ModelDownload = .idle
    private(set) var remindersAccess = ToDoAccessState(.reminders)
    private(set) var calendarAccess = ToDoAccessState(.calendar)
    let loginItem = LoginItem()

    var model: String? {
        didSet {
            UserDefaults.standard.set(model, forKey: Key.model)
            applySettings()
        }
    }

    /// The owner's pick of what reads; `nil` for Dom's order (Ollama, then the built-in model).
    var preferredSource: ReadingSource? {
        didSet {
            UserDefaults.standard.set(preferredSource?.rawValue, forKey: Key.source)
            applySettings()
        }
    }

    var answerTimeout: TimeInterval {
        didSet {
            UserDefaults.standard.set(answerTimeout, forKey: Key.answerTimeout)
            applySettings()
        }
    }

    @ObservationIgnored let identity: ReaderIdentity
    @ObservationIgnored private let ollama = OllamaClient()
    @ObservationIgnored let builtIn = BuiltInModel.qwen3
    @ObservationIgnored private let builtInFiles: ModelFiles
    @ObservationIgnored private let builtInReader: BuiltInReader
    @ObservationIgnored private var appliedModel: String??
    @ObservationIgnored private var builtInTask: Task<Void, Never>?
    @ObservationIgnored private let toDoWriter = ToDoWriter(name: Flavor.current.toDoName)
    @ObservationIgnored private var sorter: Sorter?
    @ObservationIgnored private var folder: URL?
    @ObservationIgnored private var watcher: InboxWatcher?
    /// Held only while a letter is read, so App Nap doesn't stall it with the window closed.
    @ObservationIgnored private var readingActivity: NSObjectProtocol?

    init() {
        let defaults = UserDefaults.standard
        let id = defaults.string(forKey: Key.installID) ?? UUID().uuidString
        defaults.set(id, forKey: Key.installID)
        identity = ReaderIdentity(id: id, name: ReaderIdentity.macName)
        isReadingOn = defaults.bool(forKey: Key.readingOn)
        model = defaults.string(forKey: Key.model)
        preferredSource = defaults.string(forKey: Key.source).flatMap(ReadingSource.init(rawValue:))
        let storedTimeout = defaults.double(forKey: Key.answerTimeout)
        answerTimeout = storedTimeout > 0 ? min(max(storedTimeout, Self.timeoutRange.lowerBound), Self.timeoutRange.upperBound) : 300
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        builtInFiles = ModelFiles(model: .qwen3, root: support.appending(path: "Models", directoryHint: .isDirectory))
        builtInReader = BuiltInReader(files: builtInFiles)
        builtInReady = builtInFiles.isComplete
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
        Task {
            _ = await toDoWriter.requestAccess()
            if let sorter { await sorter.rescan() }
        }
    }

    func stopReading() {
        setReadingOn(false)
    }

    func togglePause() {
        isPaused.toggle()
        let paused = isPaused
        guard let sorter else { return }
        Task {
            if paused { await sorter.pause() } else { await sorter.resume() }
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
        if appliedModel != sorterModel { applySettings() }
    }

    /// The Ollama model that can read now: running here, local, the chosen one else the first.
    var ollamaInUse: String? {
        ReadingEngine.ollamaModel(installed: ollamaChecked && ollamaReachable ? installedModels : nil, chosen: model)
    }

    /// What can read now, in Dom's order.
    var available: [ReadingSource] {
        ReadingEngine.available(ollamaModel: ollamaInUse, builtInReady: builtInReady)
    }

    /// What reads: the owner's pick when it can, else the first that can; `nil` shows the setup.
    var source: ReadingSource? {
        ReadingEngine.choose(preferred: preferredSource, available: available)
    }

    /// Get model, only when nothing on this Mac can read, so a model the Mac has is never downloaded twice.
    var offersDownload: Bool {
        ReadingEngine.offersDownload(available: available)
    }

    /// What reading with Ollama needs next, for the guide in first run and Settings › Reading.
    var guide: OllamaGuideState {
        guard ollamaChecked else { return .checking }
        guard ollamaReachable else { return ollamaApp == nil ? .notInstalled : .notRunning }
        if let ollamaInUse { return .ready(model: ollamaInUse) }
        return installedModels.isEmpty ? .getModel : .chooseModel
    }

    /// Downloads the built-in model into the app's container, after the person confirmed its name and size.
    /// Offered only while nothing else on this Mac can read, so reading uses it as soon as it is there.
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
                builtInReady = files.isComplete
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
        builtInReady = false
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
        let files = builtInFiles
        let router = ModelRouter(
            locals: [
                .init(id: builtIn.id, ready: { files.isComplete }, reader: builtInReader),
            ],
            ollama: ollama
        )
        let first = settings(folder)
        appliedModel = first.model
        let sorter = Sorter(
            settings: first,
            documentReader: router,
            toDoWriter: toDoWriter,
            reader: identity,
            oldSorterRunning: { await MainActor.run { Self.oldSorterRunning } },
            paused: !isReadingOn || isPaused
        )
        self.sorter = sorter
        let updates = sorter.statusUpdates
        Task { [weak self] in
            for await status in updates {
                self?.show(status)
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
        Task { await refreshModels() }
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
        UserDefaults.standard.set(on, forKey: Key.readingOn)
        guard let sorter else { return }
        Task {
            if on && !isPaused { await sorter.resume() } else if !on { await sorter.pause() }
        }
        if !on { refreshVerdict() }
    }

    private func settings(_ folder: URL) -> SorterSettings {
        SorterSettings(folder: folder, model: sorterModel, answerTimeout: answerTimeout)
    }

    private var sorterModel: String? {
        ReadingEngine.model(for: source, ollamaModel: ollamaInUse, chosen: model, builtIn: builtIn)
    }

    private func applySettings() {
        guard let folder, let sorter else { return }
        let next = settings(folder)
        appliedModel = next.model
        Task { await sorter.update(next) }
    }
}
#endif
