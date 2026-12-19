import AppKit
import DomCore
import DomSorting
import Observation
import ServiceManagement

@MainActor
@Observable
final class SorterModel {
    enum Key {
        static let folderPath = "folderPath"
        static let model = "model"
        static let answerTimeout = "answerTimeout"
    }

    static let timeoutRange: ClosedRange<TimeInterval> = 30...3600

    private(set) var activity: SorterActivity = .allSorted
    private(set) var needsLook: [NeedsLookItem] = []
    private(set) var access: ToDoAccess
    private(set) var noReminderAccount = false
    private(set) var noCalendarAccount = false
    private(set) var isPaused = false
    private(set) var installedModels: [String] = []
    private(set) var ollamaReachable = true
    private(set) var openAtLogin = false
    private(set) var openAtLoginNeedsApproval = false
    private(set) var openAtLoginFailed = false

    var folder: URL {
        didSet {
            UserDefaults.standard.set(folder.path(percentEncoded: false), forKey: Key.folderPath)
            watcher.watch(DomFolder(root: folder).inbox)
            applySettings()
        }
    }

    var model: String? {
        didSet {
            UserDefaults.standard.set(model, forKey: Key.model)
            applySettings()
        }
    }

    var answerTimeout: TimeInterval {
        didSet {
            UserDefaults.standard.set(answerTimeout, forKey: Key.answerTimeout)
            applySettings()
        }
    }

    @ObservationIgnored private let sorter: Sorter
    @ObservationIgnored private let ollama: OllamaClient
    @ObservationIgnored private let toDoWriter = ToDoWriter(name: Flavor.current.toDoName)
    @ObservationIgnored private var watcher: InboxWatcher!

    init() {
        let defaults = UserDefaults.standard
        let folder = defaults.string(forKey: Key.folderPath).map { URL(filePath: $0, directoryHint: .isDirectory) }
            ?? Flavor.current.defaultRoot
        let model = defaults.string(forKey: Key.model)
        let storedTimeout = defaults.double(forKey: Key.answerTimeout)
        let answerTimeout = storedTimeout > 0 ? storedTimeout.clamped(to: Self.timeoutRange) : 300
        let ollama = OllamaClient()
        self.folder = folder
        self.model = model
        self.answerTimeout = answerTimeout
        self.ollama = ollama
        access = toDoWriter.access
        sorter = Sorter(
            settings: SorterSettings(folder: folder, model: model, answerTimeout: answerTimeout, localModel: model),
            documentReader: ollama,
            localReader: ollama,
            toDoWriter: toDoWriter
        )
        watcher = InboxWatcher { [weak self] in self?.rescan() }
        watcher.watch(DomFolder(root: folder).inbox)
        refreshOpenAtLogin()
        start()
    }

    var inbox: URL { DomFolder(root: folder).inbox }

    private func start() {
        let updates = sorter.statusUpdates
        Task { [weak self] in
            for await status in updates {
                self?.watcher.watchAgainIfNeeded()
                self?.activity = status.activity
                self?.needsLook = status.needsLook
                self?.access = status.access
                self?.noReminderAccount = status.noReminderAccount
                self?.noCalendarAccount = status.noCalendarAccount
            }
        }
        Task {
            await sorter.rescan()
            await refreshModels()
            access = await toDoWriter.requestAccess()
            await sorter.rescan()
        }
    }

    func rescan() {
        Task { await sorter.rescan() }
    }

    func togglePause() {
        isPaused.toggle()
        let paused = isPaused
        Task {
            if paused { await sorter.pause(.paused) } else { await sorter.resume() }
        }
    }

    func refreshModels() async {
        do {
            installedModels = try await ollama.installedModels()
            ollamaReachable = true
        } catch {
            ollamaReachable = false
        }
    }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = folder
        panel.prompt = "Use This Folder"
        panel.message = "Choose the Dom folder. \(Flavor.current.appName) reads the Inbox folder inside it."
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        folder = url
    }

    func setOpenAtLogin(_ on: Bool) {
        openAtLoginFailed = false
        do {
            if on {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            openAtLoginFailed = true
        }
        refreshOpenAtLogin()
    }

    /// The owner can change it in System Settings › General › Login Items too.
    func refreshOpenAtLogin() {
        let status = SMAppService.mainApp.status
        openAtLogin = status == .enabled
        openAtLoginNeedsApproval = status == .requiresApproval
    }

    func revealInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func openInbox() {
        NSWorkspace.shared.open(inbox)
    }

    func openPrivacySettings(_ pane: PrivacyPane) {
        NSWorkspace.shared.open(pane.url)
    }

    private func applySettings() {
        let settings = SorterSettings(folder: folder, model: model, answerTimeout: answerTimeout, localModel: model)
        Task { await sorter.update(settings) }
    }
}

enum PrivacyPane {
    case reminders, calendars

    var url: URL {
        switch self {
        case .reminders: URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders")!
        case .calendars: URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!
        }
    }
}

extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
