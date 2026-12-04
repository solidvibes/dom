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
        case lost, wrongFolder, cantUse, notInICloud
    }

    /// First open with no folder: what Dom is, what it is built on, the folder, reading (Mac), then Reminders and
    /// Calendar and Contacts, each skipped once its question was answered.
    enum FirstRun: String, Equatable {
        case welcome, builtOn, folder, reading, dueDates, birthdays

        /// The steps after this one, in order.
        var later: [FirstRun] {
            #if os(macOS)
            let all: [FirstRun] = [.welcome, .builtOn, .folder, .reading, .dueDates, .birthdays]
            #else
            let all: [FirstRun] = [.welcome, .builtOn, .folder, .dueDates, .birthdays]
            #endif
            return Array(all.drop { $0 != self }.dropFirst())
        }

        var isNeeded: Bool {
            switch self {
            case .dueDates: AccessKind.reminders.isUndecided || AccessKind.calendar.isUndecided
            case .birthdays: AccessKind.contacts.isUndecided
            case .welcome, .builtOn, .folder, .reading: true
            }
        }
    }

    static let firstRunDoneKey = "firstRunDone"

    static let refreshInterval: Duration = .seconds(10)

    private(set) var access: Access
    /// The sample letters are open, not the owner's folder.
    private(set) var isSample = false
    private(set) var library: Library?
    /// The topics per area, read with the folder; the starter list until the first refresh.
    private(set) var topics = TopicList.starter
    /// The owner's sorting rules, read with the folder; Settings changes the order at once, before the file is written.
    var rules = SortingRules()
    /// Rules Dom spotted in the folders, most letters first (`RuleIdeas`).
    var ruleIdeas: [RuleIdea] = []
    /// Suggested moves from Dom Sorter's guesses, number cards first, then most letters first.
    private(set) var plannedTidy: [TidySuggestion] = []
    /// Every card in the top folders, read with the folder.
    private(set) var cards: [Card] = []
    private(set) var reader: ReaderStatus = .neverSeen
    /// Dom Sorter's last heartbeat: when it was seen and what it is doing.
    private(set) var heartbeat: ReaderHeartbeat?
    /// Nothing is shown until the first refresh; one that fails shows why instead of an empty Inbox.
    private(set) var load: Load = .loading
    /// Goes up with each refresh that read the folder, so views can look again for files iCloud brought in meanwhile.
    private(set) var refreshes = 0
    private(set) var searchIndex = SearchIndex()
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
    /// Files shared to Dom from other Mac apps, waiting in the App Group.
    @ObservationIgnored private var sharedWatcher: InboxWatcher?
    #endif
    private(set) var firstRun: FirstRun?

    /// Which tab, stack or column is showing, and the search field.
    let navigation = Navigation()

    /// Filing, moving, tidying and Undo. The references never change; each model's own state is observed.
    @ObservationIgnored private(set) lazy var filing = FilingModel(app: self)
    /// Rules, topics and folders.
    @ObservationIgnored private(set) lazy var organize = OrganizeModel(app: self)
    /// Details edits, switches, links and Reminders and Calendar access.
    @ObservationIgnored private(set) lazy var details = DetailsModel(app: self)
    /// Answers to "New car: …?".
    @ObservationIgnored private(set) lazy var cardQuestions = CardQuestionsModel(app: self)
    /// The owner's changes to a card.
    @ObservationIgnored private(set) lazy var cardEdits = CardEditsModel(app: self)

    @ObservationIgnored let defaults: UserDefaults
    @ObservationIgnored private var isRefreshing = false
    /// Asked for while a refresh was running (after an own action): run once more so the result isn't stale.
    @ObservationIgnored private var refreshAgain = false

    init(start: FolderAccess.Resolved, defaults: UserDefaults) {
        self.defaults = defaults
        switch start {
        case .neverChosen:
            access = .choose(nil)
            if !defaults.bool(forKey: Self.firstRunDoneKey) { firstRun = .welcome }
        case .lost:
            access = .choose(.lost)
        case .folder(let url):
            access = .ready
            library = Library(folder: DomFolder(root: url))
        }
        #if os(macOS)
        reading.use(library?.folder.root)
        watchShared()
        #endif
        #if DEBUG
        // Screenshots and UI tests open one first-run step: `-DomFirstRunStep dueDates`.
        if let step = UserDefaults.standard.string(forKey: "DomFirstRunStep").flatMap(FirstRun.init(rawValue:)) { firstRun = step }
        writeReaderStateFixture()
        #endif
    }

    var folder: DomFolder? { library?.folder }

    #if DEBUG
    /// UI tests and screenshots: `-DomReaderState reading|idle|cannotReachModel|…` writes a fresh `sorter.json` as if a Mac
    /// were reading. Only into the fixture folder given by `-DomFolderPath`, never the real one.
    private func writeReaderStateFixture() {
        let defaults = UserDefaults.standard
        guard Flavor.current.isTest, let kind = defaults.string(forKey: "DomReaderState"),
              let path = defaults.string(forKey: "DomFolderPath"), let folder = library?.folder,
              folder.root.standardizedFileURL == URL(filePath: path, directoryHint: .isDirectory).standardizedFileURL,
              let state = kind == "reading"
                ? ReaderState.reading(current: 2, total: 5)
                : try? JSONDecoder().decode(ReaderState.self, from: Data(#"{"kind": "\#(kind)"}"#.utf8))
        else { return }
        var heartbeat = ReaderHeartbeat(hostName: "MacBook Air", heartbeat: .now, lastReadAt: nil)
        heartbeat.readerID = "ui-test"
        heartbeat.readerName = "MacBook Air"
        heartbeat.state = state
        try? heartbeat.write(in: folder)
    }
    #endif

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
            Task { await takeShared() }
            #endif
            if !defaults.bool(forKey: Self.firstRunDoneKey) {
                defaults.set(true, forKey: Self.firstRunDoneKey)
                firstRun = FirstRun.folder.later.first(where: \.isNeeded)
            }
        } catch FolderAccess.PickError.notInICloud {
            access = .choose(.notInICloud)
        } catch FolderAccess.PickError.wrongFolder {
            access = .choose(.wrongFolder)
        } catch {
            access = .choose(.cantUse)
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
                ruleIdeas = snapshot.ruleIdeas
                plannedTidy = snapshot.tidySuggestions
                cards = snapshot.cards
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
        firstRun = nil
        library = Library(folder: DomFolder(root: url))
        load = .loading
        access = .ready
    }

    func continueFirstRun() {
        firstRun = firstRun?.later.first(where: \.isNeeded)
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

    /// The tidy-ups shown: all but the cards hidden with Not now on this device.
    var tidySuggestions: [TidySuggestion] {
        plannedTidy.filter { !organize.notNowTidy.contains($0.notNowKey) }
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

    /// The quiet line at the top of Inbox: what the reader is doing, or why letters wait. On the reading Mac it follows
    /// the live reader; elsewhere, the file (`heartbeat` changes with every refresh, so the 30 minutes are noticed).
    var readerLine: ReaderLine? {
        let waiting = library?.items.filter {
            ($0.status == .beingRead && !$0.isPlaceholder && $0.folder == DomFolder.inboxName) || $0.details?.readAgain != nil
        }.count ?? 0
        #if os(macOS)
        let live = reading.liveState
        let isReader = reading.isNamedReader
        #else
        let live: ReaderState? = nil
        let isReader = false
        #endif
        return ReaderLine.make(heartbeat: heartbeat, live: live, waiting: waiting, isReader: isReader, now: .now)
    }

    /// A folder home from the top folder's cards and the folder's letters.
    func cardsHome(_ path: String) -> CardsHome {
        CardsHome(path: path, items: library?.items ?? [], cards: cards, cardsSince: heartbeat?.cardsSince, today: Day(date: .now))
    }

    func card(_ id: CardID) -> Card? {
        cards.first { $0.id == id }
    }

    /// The card and section a letter filled: "Filled VW Golf › Insurance".
    func filledCard(by id: DocumentID) -> (card: Card, slot: CardSlot)? {
        Card.filled(by: id, in: cards)
    }

    // MARK: Add to Inbox

    #if os(macOS)
    private func watchShared() {
        guard let queue = ShareQueue.folder else { return }
        try? FileManager.default.createDirectory(at: queue, withIntermediateDirectories: true)
        let watcher = InboxWatcher { [weak self] in
            Task { await self?.takeShared() }
        }
        watcher.watch(queue)
        sharedWatcher = watcher
        Task { await takeShared() }
    }

    /// Share → Dom on this Mac: copies what the extension left into Inbox. Waits while the sample letters are open.
    private func takeShared() async {
        guard !isSample, let folder else { return }
        let added = await Task.detached { ShareQueue.moveIntoInbox(folder) }.value
        if added > 0 { await refresh() }
    }
    #endif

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
