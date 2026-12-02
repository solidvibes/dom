import DomCore
#if os(macOS)
import DomSorting
#endif
import Foundation
import Observation
import SwiftUI
#if os(iOS)
import VisionKit
#endif

/// SwiftUI has its own `LibraryItem` (for Xcode's library); in this app the name means Dom's.
typealias LibraryItem = DomCore.LibraryItem

enum DomTab: String, CaseIterable, Identifiable {
    case inbox, upcoming, folders, search

    var id: String { rawValue }

    var title: String {
        switch self {
        case .inbox: "Inbox"
        case .upcoming: "Upcoming"
        case .folders: "Folders"
        case .search: "Search"
        }
    }

    var systemImage: String {
        switch self {
        case .inbox: "tray"
        case .upcoming: "calendar"
        case .folders: "folder"
        case .search: "magnifyingglass"
        }
    }
}

/// A screen pushed onto a tab's stack (iPhone) or shown in the detail column (Mac).
enum Route: Hashable {
    case document(DocumentID)
    case flight(CalendarEvent)
    /// A folder path such as `Work/Norvik GmbH`.
    case folder(String)
    case label(String)
    case paperCopies
    /// Upcoming's focus day, pushed from Week or Month on the iPhone.
    case day

    /// On the Mac a list (a folder, a label, To put away) opens in the middle column; a letter or a flight on the right.
    var isList: Bool {
        switch self {
        case .folder, .label, .paperCopies: true
        case .document, .flight, .day: false
        }
    }
}

/// Something to tell the owner: what happened and what to do; with `access`, an Open Settings button.
struct Notice: Identifiable {
    let id = UUID()
    let title: String
    let message: String
    var access: AccessKind?

    static func denied(_ kind: AccessKind) -> Notice {
        Notice(title: kind.deniedTitle, message: kind.deniedMessage, access: kind)
    }

    /// A new one each time, so the same notice can show again.
    static var waitingForICloud: Notice {
        Notice(title: "Waiting for iCloud to finish syncing this letter", message: "Another device changed it. Try again in a minute.")
    }
}

extension SortingRule {
    /// "From HKV", "To Example Ventures"
    var title: String {
        "\(kind == .from ? "From" : "To") \(name)"
    }
}

@MainActor
@Observable
final class AppModel {
    enum Access: Equatable {
        case choose(FolderProblem?)
        case ready
    }

    enum Load: Equatable {
        case loading, loaded, failed
    }

    enum FolderProblem: Equatable {
        case lost, wrongFolder
    }

    #if os(macOS)
    /// First run on the Mac: welcome, choose the folder, set up reading (skippable).
    enum FirstRun: Equatable {
        case welcome, chooseFolder, reading
    }

    static let firstRunDoneKey = "firstRunDone"
    #endif

    static let refreshInterval: Duration = .seconds(10)

    private(set) var access: Access
    /// The sample letters are open, not the owner's folder.
    private(set) var isSample = false
    private(set) var library: Library?
    /// The topics per area, read with the folder; the starter list until the first refresh.
    private(set) var topics = TopicList.starter
    /// The owner's sorting rules, read with the folder; Settings changes the order at once, before the file is written.
    var rules = SortingRules()
    /// Suggested moves out of old folders, from Dom Sorter's guesses; most letters first.
    private(set) var tidySuggestions: [TidySuggestion] = []
    private(set) var reader: ReaderStatus = .neverSeen
    /// Dom Sorter's last heartbeat: when it was seen and what it is doing.
    private(set) var heartbeat: ReaderHeartbeat?
    /// Nothing is shown until the first refresh; one that fails shows why instead of an empty Inbox.
    private(set) var load: Load = .loading
    /// Goes up with each refresh that read the folder, so views can look again for files iCloud brought in meanwhile.
    private(set) var refreshes = 0
    var tab: DomTab = .inbox
    var inboxPath: [Route] = []
    var upcomingPath: [Route] = []
    var foldersPath: [Route] = []
    var searchPath: [Route] = []
    /// The Mac window's detail column.
    var selection: Route?
    #if os(macOS)
    var sidebar: SidebarItem? = .inbox
    /// The Mac window's middle column: subfolders and labels opened from a list, on top of the sidebar's choice.
    var listPath: [Route] = []
    /// A letter or flight opened in Upcoming: a sheet over the calendar. What it opens in turn pushes onto `upcomingSheetPath`.
    var upcomingSheet: Route?
    var upcomingSheetPath: [Route] = []
    #endif
    private(set) var searchIndex = SearchIndex()
    var searchQuery = ""
    var isSearchPresented = false
    var notice: Notice?
    /// Goes up with each filing, for the success haptic.
    var filedCount = 0
    #if os(iOS)
    let scan = ScanSession()
    /// The Files picker for adding PDFs and photos to Inbox, from the Inbox toolbar or the Scan button's menu.
    var isImporting = false
    /// The start of each new Inbox letter's text by item ID, read on this iPhone so the owner's rules can suggest a
    /// folder before the Mac reads the letter. In memory only: the iPhone never renames, moves or writes for it.
    private(set) var letterHeads: [String: String] = [:]
    @ObservationIgnored private var isReadingHeads = false
    #else
    /// Reading new letters in this process, when this Mac is the named reader.
    let reading = ReaderModel()
    private(set) var firstRun: FirstRun?
    #endif

    /// Filing, moving, tidying and Undo. The references never change; each model's own state is observed.
    @ObservationIgnored private(set) lazy var filing = FilingModel(app: self)
    /// Rules, topics and folders.
    @ObservationIgnored private(set) lazy var organize = OrganizeModel(app: self)
    /// Details edits, switches, links and Reminders and Calendar access.
    @ObservationIgnored private(set) lazy var details = DetailsModel(app: self)

    @ObservationIgnored let defaults: UserDefaults
    @ObservationIgnored private var isRefreshing = false
    /// Asked for while a refresh was running (after an own action): run once more so the result isn't stale.
    @ObservationIgnored private var refreshAgain = false

    init(start: FolderAccess.Resolved, defaults: UserDefaults) {
        self.defaults = defaults
        switch start {
        case .neverChosen:
            access = .choose(nil)
            #if os(macOS)
            if !defaults.bool(forKey: Self.firstRunDoneKey) { firstRun = .welcome }
            #endif
        case .lost:
            access = .choose(.lost)
        case .folder(let url):
            access = .ready
            library = Library(folder: DomFolder(root: url))
        }
        #if os(macOS)
        reading.use(library?.folder.root)
        #endif
    }

    var folder: DomFolder? { library?.folder }

    func choose(_ url: URL) {
        let previous = library?.folder.root
        do {
            let url = try FolderAccess.choose(url)
            if let previous, previous != url { previous.stopAccessingSecurityScopedResource() }
            let folder = DomFolder(root: url)
            // An empty folder gets Inbox and the six starter folders; the reader makes Inbox again if this fails.
            try? folder.setUp()
            library = Library(folder: folder)
            load = .loading
            access = .ready
            isSample = false
            SampleLetters.isOn = false
            #if os(macOS)
            reading.use(url)
            if firstRun == .chooseFolder {
                firstRun = .reading
                defaults.set(true, forKey: Self.firstRunDoneKey)
            }
            #endif
        } catch {
            access = .choose(.wrongFolder)
        }
    }

    // MARK: Refresh

    /// Re-reads the folder off the main thread; only changed details files are read again.
    func refresh() async {
        guard !isRefreshing else {
            refreshAgain = true
            return
        }
        isRefreshing = true
        defer { isRefreshing = false }
        repeat {
            refreshAgain = false
            guard let current = library else { return }
            let index = searchIndex
            let snapshot = await Task.detached { LibrarySnapshot.read(current, index: index) }.value
            // The folder was chosen again meanwhile: read the new one.
            guard current.folder == library?.folder else {
                refreshAgain = true
                continue
            }
            if let snapshot {
                library = snapshot.library
                topics = snapshot.topics
                rules = snapshot.rules
                tidySuggestions = snapshot.tidySuggestions
                heartbeat = snapshot.heartbeat
                reader = ReaderStatus(snapshot.heartbeat, now: .now)
                searchIndex = snapshot.index
                load = .loaded
                refreshes += 1
                #if os(iOS)
                Task { await readLetterHeads() }
                #endif
            } else {
                load = .failed
            }
        } while refreshAgain
    }

    /// Runs while the app is in front: a refresh now and every 10 seconds.
    func keepFresh() async {
        while !Task.isCancelled {
            await refresh()
            try? await Task.sleep(for: Self.refreshInterval)
        }
    }

    func chooseAgain() {
        access = .choose(nil)
    }

    /// Opens a fresh copy of the made-up letters. Never the bookmark, never read by the reader on this Mac.
    func trySampleLetters() {
        guard let url = try? SampleLetters.makeCopy() else {
            notice = Notice(title: "Couldn't open the sample letters", message: "Try again, or choose your \(Flavor.current.folderName) folder.")
            return
        }
        SampleLetters.isOn = true
        isSample = true
        library = Library(folder: DomFolder(root: url))
        load = .loading
        access = .ready
    }

    #if os(macOS)
    func continueFirstRun() {
        firstRun = firstRun == .welcome ? .chooseFolder : nil
    }
    #endif

    /// A `dom://document/<id>` link from a reminder or event.
    func open(_ id: DocumentID) {
        #if os(macOS)
        show(.document(id))
        #else
        tab = .inbox
        inboxPath = [.document(id)]
        #endif
    }

    /// On the iPhone pushed onto the current tab; on the Mac a list goes to the middle column, anything else to the right.
    /// In Upcoming a letter or flight opens as a sheet, and whatever that sheet opens pushes inside it.
    func show(_ route: Route) {
        #if os(macOS)
        if upcomingSheet != nil {
            upcomingSheetPath.append(route)
        } else if route.isList {
            listPath.append(route)
        } else if sidebar == .upcoming {
            upcomingSheet = route
        } else {
            selection = route
        }
        #else
        switch tab {
        case .inbox: inboxPath.append(route)
        case .upcoming: upcomingPath.append(route)
        case .folders: foldersPath.append(route)
        case .search: searchPath.append(route)
        }
        #endif
    }

    /// After filing: back to the list the letter was opened from.
    func closeDocument() {
        #if os(macOS)
        selection = nil
        upcomingSheet = nil
        #else
        switch tab {
        case .inbox: inboxPath.removeLast(min(1, inboxPath.count))
        case .upcoming: upcomingPath.removeLast(min(1, upcomingPath.count))
        case .folders: foldersPath.removeLast(min(1, foldersPath.count))
        case .search: searchPath.removeLast(min(1, searchPath.count))
        }
        #endif
    }

    /// Where letters go, from the folders on disk and the topic list.
    var placement: FolderPlacement {
        FolderPlacement(folderPaths: library?.folderPaths ?? [], topics: topics)
    }

    /// Before the Mac reads a new letter: the folder of the owner's first rule whose name is on its first page, as
    /// spelled on disk. iPhone only; nothing is moved or written for it.
    func ruleSuggestion(for item: LibraryItem) -> (path: FolderPath, isNew: Bool)? {
        #if os(iOS)
        guard item.status == .beingRead, let head = letterHeads[item.id],
              let rule = rules.firstMatch(letterHead: head, folders: library?.folderPaths ?? [])
        else { return nil }
        return placement.place(rule.folder)
        #else
        return nil
        #endif
    }

    #if os(iOS)
    /// Reads, one at a time off the main thread, the first page of each Inbox letter the Mac hasn't read yet.
    /// A letter that can't be read keeps an empty head, so it isn't tried again.
    private func readLetterHeads() async {
        guard !isReadingHeads else { return }
        isReadingHeads = true
        defer { isReadingHeads = false }
        let waiting = library?.inbox.filter { $0.status == .beingRead && !$0.isPlaceholder } ?? []
        let ids = Set(waiting.map(\.id))
        if letterHeads.keys.contains(where: { !ids.contains($0) }) {
            letterHeads = letterHeads.filter { ids.contains($0.key) }
        }
        for item in waiting where letterHeads[item.id] == nil {
            let url = item.url
            letterHeads[item.id] = await Task.detached { await LetterHead.read(url) }.value ?? ""
        }
    }
    #endif

    /// The rule that set this letter's suggestion, while it is still one of the owner's rules.
    func suggestingRule(for item: LibraryItem) -> SortingRule? {
        item.details?.suggestedByRule.flatMap(rules.rule(id:))
    }

    /// A top folder's topics, or the topics for every employer in the employer area.
    func topics(ofArea area: String) -> [String] {
        topics.isEmployerArea(area) ? topics.listedWorkTopics : FolderPath([area]).flatMap(topics.topics(in:)) ?? []
    }

    /// The tidy-ups out of one old folder.
    func tidySuggestions(from path: String) -> [TidySuggestion] {
        tidySuggestions.filter { $0.from.path == path }
    }

    #if os(iOS)
    // MARK: Scan

    /// From the Scan button or "Scan mail" in Siri: Apple's scanner over Inbox, after the camera is allowed.
    func startScan() async {
        guard access == .ready, scan.step == nil else { return }
        guard VNDocumentCameraViewController.isSupported else {
            notice = Notice(
                title: "This device can't scan",
                message: "Apple's document scanner needs a camera. Save a scan or PDF to Files › \(Flavor.current.folderName) › Inbox instead."
            )
            return
        }
        guard await AccessKind.camera.ensure() else {
            notice = .denied(.camera)
            return
        }
        scan.begin()
    }
    #endif

    /// An Inbox letter whose details Dom Sorter couldn't read: it leaves the letter alone, so it isn't "being read".
    func detailsUnreadable(_ item: LibraryItem) -> Bool {
        item.details == nil && item.folder == DomFolder.inboxName && heartbeat?.unreadable?.contains(item.fileName) == true
    }

    /// Dom Sorter leaves the letter alone until iCloud brings a newer version of its details from another device.
    func waitsForICloud(_ id: DocumentID?) -> Bool {
        guard let id else { return false }
        return heartbeat?.syncing?.contains(id) == true
    }

    /// Reading on this Mac starts a pass now instead of at its next minute; a request from the iPhone comes by iCloud.
    func sortSoon() {
        #if os(macOS)
        reading.rescan()
        #endif
    }

    /// What a folder holds now, from its letters' facts.
    func folderHome(_ path: String) -> FolderHome {
        FolderHome(path: path, items: library?.items ?? [], topics: topics, today: Day(date: .now))
    }

    /// Every letter's details, with `folder` where the file is now (Inbox included), for replacements.
    private var libraryDetails: [DocumentDetails] {
        Replacement.library(library?.items ?? [])
    }

    /// The older letter this one may replace, until the owner answers.
    func replacementSuggestion(for item: LibraryItem) -> DocumentDetails? {
        guard var details = item.details else { return nil }
        details.folder = item.folder
        return Replacement.suggestion(for: details, among: libraryDetails)
    }

    /// The letter this one replaced after Replace.
    func replacedLetter(of details: DocumentDetails) -> DocumentDetails? {
        details.replaces.flatMap { id in libraryDetails.first { $0.id == id } }
    }

    /// The letter that replaces this one, once it is out of Inbox.
    func replacingLetter(of details: DocumentDetails) -> DocumentDetails? {
        Replacement.replacedBy(details.id, among: libraryDetails)
    }

    // MARK: Add to Inbox

    /// Copies PDFs and photos dropped on the Mac window or picked in Files on the iPhone into Inbox, also from inside
    /// folders; the originals stay where they are. Files already in the Dom folder are left alone, so filed letters aren't read twice.
    func addToInbox(_ dropped: [URL]) async {
        guard let folder else { return }
        let (added, skipped) = await Task.detached { InboxWriter.addDropped(dropped, into: folder) }.value
        if added > 0 {
            AccessibilityNotification.Announcement(added == 1 ? "Added 1 file to Inbox" : "Added \(added) files to Inbox").post()
        }
        if skipped > 0 {
            notice = Notice(
                title: skipped == 1 ? "1 file wasn't added" : "\(skipped) files weren't added",
                message: "\(Flavor.current.appName) takes PDFs and photos up to 100 MB. The original files are unchanged."
            )
        }
        await refresh()
    }
}
