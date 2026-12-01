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
}

/// "Filed 3 letters" or "Moved to Apartment" with Undo, shown for 8 seconds.
struct UndoOffer: Identifiable {
    let id = UUID()
    let filings: [Filing]
    let message: String
    /// A tidy-up: Undo puts the letters and their labels back.
    var tidy: TidyResult?
    /// Replace or Keep both: Undo takes the answer back.
    var replacement: ReplacementAnswer?

    init(filings: [Filing], message: String? = nil) {
        self.filings = filings
        self.message = message ?? (filings.count == 1 ? "Filed 1 letter" : "Filed \(filings.count) letters")
    }

    init(tidy: TidyResult) {
        let count = tidy.filings.count
        self.init(filings: [], message: "Moved \(count == 1 ? "1 letter" : "\(count) letters") to \(tidy.to.display)")
        self.tidy = tidy
    }

    init(replacement: ReplacementAnswer) {
        self.init(filings: [], message: replacement.choice == .replace ? "Replaced" : "Kept both")
        self.replacement = replacement
    }
}

/// After filing a letter somewhere other than Dom's suggestion: "Always put letters from HKV in Car › Insurance?"
/// Once answered Always, `saved` says what the rule does now.
struct RuleOffer: Identifiable {
    let id = UUID()
    let details: DocumentDetails
    let sender: String
    let folder: FolderPath
    /// That sender's From rule, which Always changes instead of adding one.
    let existing: String?
    var saved: String?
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
    static let undoDuration: Duration = .seconds(8)
    static let recentCount = 5
    static let recentFoldersKey = "recentFolders"

    private(set) var access: Access
    /// The sample letters are open, not the owner's folder.
    private(set) var isSample = false
    private(set) var library: Library?
    /// The topics per area, read with the folder; the starter list until the first refresh.
    private(set) var topics = TopicList.starter
    /// The owner's sorting rules, read with the folder.
    private(set) var rules = SortingRules()
    /// The last folders filed or moved into on this device, newest first, as stored paths.
    private(set) var recentFolders: [String] = UserDefaults.standard.stringArray(forKey: AppModel.recentFoldersKey) ?? []
    /// The question after filing elsewhere; stays until answered or the next filing.
    private(set) var ruleOffer: RuleOffer?
    /// Suggested moves out of old folders, from Dom Sorter's guesses; most letters first.
    private(set) var tidySuggestions: [TidySuggestion] = []
    /// The tidy-up being moved now; every tidy-up card waits meanwhile.
    private(set) var tidying: TidySuggestion.ID?
    /// After a tidy-up where letters stayed: why, per suggestion, shown on its card.
    private(set) var tidyStayed: [TidySuggestion.ID: String] = [:]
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
    private(set) var undoOffer: UndoOffer?
    var notice: Notice?
    /// Goes up with each filing, for the success haptic.
    private(set) var filedCount = 0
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

    @ObservationIgnored private var isRefreshing = false
    /// Asked for while a refresh was running (after an own action): run once more so the result isn't stale.
    @ObservationIgnored private var refreshAgain = false
    private(set) var isFilingAll = false
    /// Made again after access is granted: a store made before that sees no lists.
    @ObservationIgnored private var toDoWriter = ToDoWriter(name: Flavor.current.toDoName)
    @ObservationIgnored private var toDoAccess = AppModel.currentToDoAccess()
    /// With the sample letters, nothing reaches Reminders or Calendar.
    private var toDoSync: any ToDoSyncing { isSample ? SampleToDos() : toDoWriter }

    init() {
        switch FolderAccess.resolve() {
        case .neverChosen:
            access = .choose(nil)
            #if os(macOS)
            if !UserDefaults.standard.bool(forKey: Self.firstRunDoneKey) { firstRun = .welcome }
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
                UserDefaults.standard.set(true, forKey: Self.firstRunDoneKey)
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
            let result = await Task.detached { () -> (Library, ReaderHeartbeat?, SearchIndex, TopicList, [TidySuggestion], SortingRules)? in
                var library = current
                guard (try? library.refresh()) != nil else { return nil }
                var index = index
                index.update(library)
                let topics = TopicStore(folder: library.folder).read()
                let rules = RuleStore(folder: library.folder).read()
                let tidy = TidyPlan.suggestions(library: library, topics: topics, rules: rules, guesses: TidyGuesses.read(in: library.folder))
                return (library, ReaderHeartbeat.read(in: library.folder), index, topics, tidy, rules)
            }.value
            // The folder was chosen again meanwhile: read the new one.
            guard current.folder == library?.folder else {
                refreshAgain = true
                continue
            }
            if let (fresh, heartbeat, index, topics, tidy, rules) = result {
                library = fresh
                self.topics = topics
                self.rules = rules
                tidySuggestions = tidy
                self.heartbeat = heartbeat
                reader = ReaderStatus(heartbeat, now: .now)
                searchIndex = index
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

    // MARK: Filing

    /// Ready letters "File all as suggested" would move: their suggested folder exists or is a topic already on the list.
    var fileableAsSuggested: [LibraryItem] {
        library?.inbox.filter { $0.status == .ready && suggestion(for: $0)?.isNew == false } ?? []
    }

    /// Dom Sorter's suggested folder as spelled on disk, and whether it would be a new folder.
    func suggestion(for item: LibraryItem) -> (path: FolderPath, isNew: Bool)? {
        guard let path = item.details?.suggestedFolder.flatMap(FolderPath.init(path:)) else { return nil }
        return place(path)
    }

    /// Before the Mac reads a new letter: the folder of the owner's first rule whose name is on its first page, as
    /// spelled on disk. iPhone only; nothing is moved or written for it.
    func ruleSuggestion(for item: LibraryItem) -> (path: FolderPath, isNew: Bool)? {
        #if os(iOS)
        guard item.status == .beingRead, let head = letterHeads[item.id],
              let rule = rules.firstMatch(letterHead: head, folders: library?.folderPaths ?? [])
        else { return nil }
        return place(rule.folder)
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

    /// The folder as spelled on disk, and whether it is new: not on disk and not a topic on the list.
    /// A list topic whose folder isn't made yet is filed into without being new.
    func place(_ path: FolderPath) -> (path: FolderPath, isNew: Bool) {
        let paths = library?.folderPaths ?? []
        let matched = path.matched(in: paths)
        return (matched, !paths.contains(matched.path) && !topics.isOnList(matched, folders: paths))
    }

    /// What a new folder is called to the owner: a topic joins its area's list, an employer is a folder in Work.
    enum NewFolderKind {
        case topic, employer, folder

        var noun: String {
            switch self {
            case .topic: "topic"
            case .employer: "employer"
            case .folder: "folder"
            }
        }
    }

    func newKind(of path: FolderPath) -> NewFolderKind {
        guard path.depth > 1 else { return .folder }
        if path.depth == 2, topics.isEmployerArea(path.top) { return .employer }
        return topics.topics(in: path.prefix(path.depth - 1)) != nil ? .topic : .folder
    }

    /// The list topics whose folders aren't made yet, in tree order with the folders on disk.
    func unmadeTopics() -> Set<String> {
        let paths = library?.folderPaths ?? []
        return Set(topics.places(in: paths).map(\.path).filter { !paths.contains($0) })
    }

    func file(_ item: LibraryItem, in path: FolderPath) async -> Bool {
        guard let folder else { return false }
        let offer = ruleOffer(for: item, filedIn: path)
        do {
            _ = try Filer(folder: folder).file(item, in: path)
        } catch {
            notice = switch error as? FilerError {
            case .noSuchFolder:
                Notice(title: "That folder was renamed", message: "Pick it again. The letter is still in Inbox.")
            case .folderNameTooLong:
                Notice(title: "That folder name is too long", message: "Folder names can be up to \(FolderPath.maxNameLength) characters. Choose a shorter one.")
            default:
                Notice(title: "Couldn't file this letter", message: "It's still in Inbox. Pull down to refresh, then try again.")
            }
            await refresh()
            return false
        }
        filedCount += 1
        remember(path)
        ruleOffer = offer
        let filed = "Filed in \(path.name)"
        AccessibilityNotification.Announcement(offer.map { "\(filed). \(Self.ruleQuestion($0))" } ?? filed).post()
        await refresh()
        return true
    }

    // MARK: Rules

    /// The rule that set this letter's suggestion, while it is still one of the owner's rules.
    func suggestingRule(for item: LibraryItem) -> SortingRule? {
        item.details?.suggestedByRule.flatMap(rules.rule(id:))
    }

    /// Asked when the letter has a sender a rule can fit, the folder isn't the suggestion (as spelled on disk, ignoring
    /// case), and no To rule made the suggestion.
    private func ruleOffer(for item: LibraryItem, filedIn path: FolderPath) -> RuleOffer? {
        guard let details = item.details, let sender = details.sender else { return nil }
        let chosen = place(path).path
        guard SortingRule(kind: .from, name: sender, folder: chosen).fits(sender),
              suggestion(for: item)?.path.path.caseInsensitiveCompare(chosen.path) != .orderedSame,
              suggestingRule(for: item)?.kind != .to
        else { return nil }
        return RuleOffer(details: details, sender: sender, folder: chosen, existing: rules.fromRule(forSender: sender)?.id)
    }

    /// "Always put letters from HKV in Car › Insurance?"
    static func ruleQuestion(_ offer: RuleOffer) -> String {
        "Always put letters from \(offer.sender) in \(offer.folder.display)?"
    }

    /// Always changes that sender's From rule, or adds one at the bottom, then says whether it wins for this letter.
    /// Just this once remembers nothing.
    func answerRuleOffer(always: Bool) async {
        guard let offer = ruleOffer else { return }
        guard always, let folder else {
            ruleOffer = nil
            return
        }
        let store = RuleStore(folder: folder)
        let saved: SortingRule
        do {
            if let id = offer.existing, var rule = store.read().rule(id: id) {
                rule.folder = offer.folder
                saved = rule
                try store.update(rule)
            } else {
                saved = SortingRule(kind: .from, name: offer.sender, folder: offer.folder)
                try store.add(saved)
            }
        } catch {
            ruleOffer = nil
            notice = Notice(title: "Couldn't save the rule", message: "Try again from Settings.")
            return
        }
        let winner = store.read().firstMatch(
            sender: offer.details.sender, senderFull: offer.details.senderFull, addressee: offer.details.addressee,
            folders: library?.folderPaths ?? []
        )
        let message = switch winner {
        case let rule? where rule.id != saved.id:
            "Saved. Your rule “\(rule.title)” comes first for this letter. Change the order in Settings."
        default:
            "Saved. Dom puts the next letter from \(offer.sender) in \(offer.folder.display)."
        }
        var answered = offer
        answered.saved = message
        ruleOffer = answered
        AccessibilityNotification.Announcement(message).post()
        sortSoon()
        Task {
            try? await Task.sleep(for: Self.undoDuration)
            if ruleOffer?.id == offer.id { ruleOffer = nil }
        }
        await refresh()
    }

    // MARK: Settings

    /// Adds the rule at the bottom, or changes the one with its id. `nil` when it worked, otherwise what to tell the owner.
    func saveRule(_ rule: SortingRule) async -> String? {
        await changeRules { store in
            if store.read().rule(id: rule.id) == nil {
                try store.add(rule)
            } else {
                try store.update(rule)
            }
        }
    }

    func removeRule(id: String) async -> String? {
        rules.rules.removeAll { $0.id == id }
        return await changeRules { try $0.remove(id: id) }
    }

    /// Shown in the new order at once, so a drag doesn't jump back while the file is written.
    func moveRules(fromOffsets offsets: IndexSet, toOffset: Int) async -> String? {
        rules.rules.move(fromOffsets: offsets, toOffset: toOffset)
        return await changeRules { try $0.move(fromOffsets: offsets, toOffset: toOffset) }
    }

    /// Dom Sorter on this Mac applies the change to Inbox at once.
    private func changeRules(_ change: (RuleStore) throws -> Void) async -> String? {
        guard let folder else { return nil }
        let message: String?
        do {
            try change(RuleStore(folder: folder))
            sortSoon()
            message = nil
        } catch {
            message = switch error as? RuleStoreError {
            case .waitingForICloud: "iCloud is still bringing your rules from another device. Try again in a minute."
            case .newerSchema: "A newer version of \(Flavor.current.appName) saved your rules. Update it on this device to change them."
            case .broken: "The rules file in your folder can't be read, and \(Flavor.current.appName) won't overwrite it."
            case nil: "Check that iCloud Drive is on, then try again."
            }
        }
        await refresh()
        return message
    }

    /// Adds a topic to a top folder's list (the topics for every employer in Work); its folder is made when a letter
    /// is filed into it. `nil` when it worked, otherwise what to tell the owner.
    func addTopic(_ name: String, to area: String) async -> String? {
        guard let folder else { return nil }
        guard let cleaned = FolderPath.cleanName(name) else {
            return FileNamer.clean(name).isEmpty
                ? "Type a name for the topic."
                : "Topic names can be up to \(FolderPath.maxNameLength) characters. Choose a shorter one."
        }
        if topics(ofArea: area).contains(where: { $0.caseInsensitiveCompare(cleaned) == .orderedSame }) {
            return "There's already a topic called “\(cleaned)”."
        }
        let message: String?
        do {
            try TopicStore(folder: folder).addTopic(cleaned, to: area)
            message = nil
        } catch {
            message = Self.message(for: error as? TopicStoreError)
        }
        await refresh()
        return message
    }

    /// Renames the topic on the list and, where it is made, its folders (every employer folder for a work topic);
    /// letters, suggestions, rules and Recent follow. `nil` when it worked, otherwise what to tell the owner.
    func renameTopic(_ name: String, in area: String, to newName: String) async -> String? {
        guard let folder else { return nil }
        let message: String?
        do {
            let renames = try await Task.detached { try FolderEditor(folder: folder).renameTopic(name, in: area, to: newName) }.value
            renameRecent(renames)
            sortSoon()
            message = nil
        } catch let error as TopicStoreError {
            message = Self.message(for: error)
        } catch {
            message = switch error as? FolderEditorError {
            case .emptyName: "Type a name for the topic."
            case .nameTooLong: "Topic names can be up to \(FolderPath.maxNameLength) characters. Choose a shorter one."
            case .nameTaken: "There's already a topic or folder called “\(FolderPath.cleanName(newName) ?? newName)” there. Choose another name."
            case .notFound: "This topic isn't on the list any more."
            case .renameUndone: "Nothing was moved. Check that iCloud Drive is on, then try again."
            case .renamePartlyUndone:
                #if os(macOS)
                "Some of its folders kept the new name. You can rename them back in Finder."
                #else
                "Some of its folders kept the new name. You can rename them back in Files."
                #endif
            case .inbox, .tooDeep, nil: "Check that iCloud Drive is on, then try again."
            }
        }
        await refresh()
        return message
    }

    /// Stops suggesting the topic; its folders and letters stay where they are. `nil` when it worked, otherwise what to
    /// tell the owner.
    func removeTopic(_ name: String, from area: String) async -> String? {
        guard let folder else { return nil }
        let message: String?
        do {
            try TopicStore(folder: folder).removeTopic(name, from: area)
            message = nil
        } catch {
            message = Self.message(for: error as? TopicStoreError)
        }
        await refresh()
        return message
    }

    private static func message(for error: TopicStoreError?) -> String {
        switch error {
        case .waitingForICloud: "iCloud is still bringing your topics from another device. Try again in a minute."
        case .newerSchema: "A newer version of \(Flavor.current.appName) saved your topics. Update it on this device to change them."
        case nil: "Check that iCloud Drive is on, then try again."
        }
    }

    /// A top folder's topics, or the topics for every employer in the employer area.
    func topics(ofArea area: String) -> [String] {
        topics.isEmployerArea(area) ? topics.listedWorkTopics : FolderPath([area]).flatMap(topics.topics(in:)) ?? []
    }

    // MARK: Recent folders

    /// Newest first, at most 5, each folder once.
    private func remember(_ path: FolderPath) {
        let stored = place(path).path.path
        recentFolders = Array(([stored] + recentFolders.filter { $0.caseInsensitiveCompare(stored) != .orderedSame }).prefix(Self.recentCount))
        UserDefaults.standard.set(recentFolders, forKey: Self.recentFoldersKey)
    }

    /// A folder was renamed (a top folder, or a topic in each folder it is made in): recent folders in it follow.
    private func renameRecent(_ renames: [FolderRename]) {
        recentFolders = recentFolders.map { path in renames.lazy.compactMap { $0.apply(to: path) }.first ?? path }
        UserDefaults.standard.set(recentFolders, forKey: Self.recentFoldersKey)
    }

    func fileAllAsSuggested() async {
        guard let folder, !isFilingAll else { return }
        isFilingAll = true
        defer { isFilingAll = false }
        let filings = Filer(folder: folder).fileAllAsSuggested(fileableAsSuggested)
        await refresh()
        guard !filings.isEmpty else { return }
        filedCount += 1
        offerUndo(UndoOffer(filings: filings))
    }

    /// The folder Dom Sorter suggested when it read a filed letter again, when that isn't where the letter is.
    func moveSuggestion(for item: LibraryItem) -> (path: FolderPath, isNew: Bool)? {
        guard item.status == .filed, item.details?.rereadAt != nil, let suggestion = suggestion(for: item),
              suggestion.path.path != item.folder
        else { return nil }
        return suggestion
    }

    /// Moves a filed letter into another folder, making it when it is new; Undo puts it back.
    func move(_ item: LibraryItem, to path: FolderPath) async {
        guard let folder else { return }
        do {
            let filing = try Filer(folder: folder).file(item, in: path)
            filedCount += 1
            remember(path)
            offerUndo(UndoOffer(filings: [filing], message: "Moved to \(path.name)"))
        } catch {
            notice = switch error as? FilerError {
            case .folderNameTooLong:
                Notice(title: "That folder name is too long", message: "Folder names can be up to \(FolderPath.maxNameLength) characters.")
            default:
                Notice(title: "Couldn't move this letter", message: "It's still in \(FolderPath.display(of: item.folder)). Pull down to refresh, then try again.")
            }
        }
        await refresh()
    }

    private func offerUndo(_ offer: UndoOffer) {
        undoOffer = offer
        AccessibilityNotification.Announcement(offer.message).post()
        Task {
            try? await Task.sleep(for: Self.undoDuration)
            if undoOffer?.id == offer.id { undoOffer = nil }
        }
    }

    func undoFiling() async {
        guard let folder, let offer = undoOffer else { return }
        undoOffer = nil
        if let answer = offer.replacement {
            do {
                try DetailsEditor(folder: folder).undoReplacementAnswer(answer)
                sortSoon()
            } catch is DetailsStore.WaitingForICloud {
                notice = Self.waitingForICloud
            } catch {
                notice = Notice(title: "Couldn't undo", message: "Pull down to refresh, then try again.")
            }
            await refresh()
            return
        }
        if let tidy = offer.tidy {
            tidyStayed = [:]
            let stayed = await Task.detached { Tidier(folder: folder).undo(tidy) }.value
            if stayed > 0 {
                notice = Notice(
                    title: "Couldn't undo all of it",
                    message: "\(Self.letters(stayed)) stayed in \(tidy.to.display). You can move them back in Files."
                )
            }
            await refresh()
            return
        }
        do {
            try Filer(folder: folder).undo(offer.filings)
        } catch {
            notice = Notice(title: "Couldn't undo", message: "Some letters stayed in their folders. You can move them back in Files.")
        }
        await refresh()
    }

    func dismissUndo() {
        undoOffer = nil
    }

    // MARK: Tidy up

    /// The tidy-ups out of one old folder.
    func tidySuggestions(from path: String) -> [TidySuggestion] {
        tidySuggestions.filter { $0.from.path == path }
    }

    /// Moves the suggestion's letters on the owner's tap; Undo puts them and their labels back.
    /// Letters that stayed (name taken, move failed) are named on the card.
    func tidy(_ suggestion: TidySuggestion) async {
        guard let folder, let items = library?.items, tidying == nil else { return }
        tidying = suggestion.id
        tidyStayed[suggestion.id] = nil
        defer { tidying = nil }
        let outcome = await Task.detached { () -> Result<TidyResult, Error> in
            Result { try Tidier(folder: folder).move(suggestion, items: items) }
        }.value
        switch outcome {
        case .success(let result):
            if !result.filings.isEmpty {
                filedCount += 1
                offerUndo(UndoOffer(tidy: result))
            }
            if result.left > 0 {
                let stayed = Self.stayedMessage(result)
                tidyStayed[suggestion.id] = stayed
                AccessibilityNotification.Announcement(stayed).post()
            } else if result.filings.isEmpty {
                notice = Notice(title: "Nothing was moved", message: "These letters changed meanwhile. Pull down to refresh.")
            }
        case .failure:
            notice = Notice(title: "Nothing was moved", message: "This tidy-up changed meanwhile. Pull down to refresh.")
        }
        await refresh()
    }

    /// "Moved 3 of 4 letters. 1 stayed in Car › Kestrel because a file with the same name is already in Car › Insurance."
    static func stayedMessage(_ result: TidyResult) -> String {
        let moved = result.filings.count
        let start = moved == 0
            ? "\(letters(result.left)) stayed in \(result.from.display)"
            : "Moved \(moved) of \(letters(moved + result.left)). \(result.left) stayed in \(result.from.display)"
        let why = switch (result.nameTaken, result.left) {
        case (0, _): "."
        case (1, 1): " because a file with the same name is already in \(result.to.display)."
        case let (taken, left) where taken == left: " because files with the same names are already in \(result.to.display)."
        case (1, _): ". 1 has the same name as a file already in \(result.to.display)."
        case let (taken, _): ". \(taken) have the same names as files already in \(result.to.display)."
        }
        return start + why
    }

    private static func letters(_ count: Int) -> String {
        count == 1 ? "1 letter" : "\(count) letters"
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

    // MARK: Details

    /// Saves the edit; a changed to-do or due date also updates the reminder and event Dom made.
    func save(_ edit: DetailsEdit, for item: LibraryItem) async {
        guard let folder, let details = item.details else { return }
        if edit.toDo != details.toDo || edit.dueDate != details.dueDate {
            await askForToDoAccess()
        }
        do {
            let saved = try await DetailsEditor(folder: folder).save(edit, for: item, syncing: toDoSync)
            if saved.toDoFailed {
                notice = Notice(
                    title: "Saved, but the to-do didn't change",
                    message: "\(Flavor.current.appName) couldn't update the reminder or calendar event. Turn the switch off and on again to retry."
                )
            }
        } catch is DetailsStore.WaitingForICloud {
            notice = Self.waitingForICloud
        } catch {
            notice = Notice(title: "Couldn't save your changes", message: "Pull down to refresh, then try again.")
        }
        await refresh()
    }

    /// Saved at once. To pay makes sure there is a to-do and a reminder, Paid turns Dom's reminder off.
    func setPayment(_ mark: PaymentMark?, for item: LibraryItem) async {
        guard let folder, let details = item.details else { return }
        let touchesReminder = switch mark {
        case .toPay: details.toDo == nil || details.reminderOff == true
        case .paid: details.reminder != nil
        case nil: false
        }
        if touchesReminder { await askForToDoAccess() }
        do {
            let saved = try await DetailsEditor(folder: folder).setPayment(mark, for: item, syncing: toDoSync)
            if saved.toDoFailed {
                notice = Notice(
                    title: "Saved, but the reminder didn't change",
                    message: "\(Flavor.current.appName) couldn't update the reminder. Turn the switch off and on again to retry."
                )
            }
        } catch is DetailsStore.WaitingForICloud {
            notice = Self.waitingForICloud
        } catch {
            notice = Notice(title: "Couldn't save the payment", message: "Pull down to refresh, then try again.")
        }
        await refresh()
    }

    func setReminder(_ on: Bool, for id: DocumentID) async {
        guard let folder else { return }
        guard await ensure(.reminders) else { return }
        do {
            if try await DetailsEditor(folder: folder).setReminder(on, for: id, syncing: toDoSync) == nil {
                notice = .denied(.reminders)
            }
        } catch {
            notice = Notice(title: "Couldn't change the reminder", message: "Check that Reminders works, then try again.")
        }
        await refresh()
    }

    func setEvent(_ on: Bool, for id: DocumentID) async {
        guard let folder else { return }
        guard await ensure(.calendar) else { return }
        do {
            if try await DetailsEditor(folder: folder).setEvent(on, for: id, syncing: toDoSync) == nil {
                notice = .denied(.calendar)
            }
        } catch {
            notice = Notice(title: "Couldn't change the calendar event", message: "Check that Calendar works, then try again.")
        }
        await refresh()
    }

    /// Saved at once; on the Mac its Finder tag goes too, on the iPhone Dom Sorter removes it later.
    func removeLabel(_ label: String, from item: LibraryItem) async {
        guard let folder else { return }
        do {
            try DetailsEditor(folder: folder).removeLabel(label, from: item)
        } catch {
            notice = Notice(title: "Couldn't remove the label", message: "Pull down to refresh, then try again.")
        }
        await refresh()
    }

    /// An Inbox letter whose details Dom Sorter couldn't read: it leaves the letter alone, so it isn't "being read".
    func detailsUnreadable(_ item: LibraryItem) -> Bool {
        item.details == nil && item.folder == DomFolder.inboxName && heartbeat?.unreadable?.contains(item.fileName) == true
    }

    /// A new one each time, so the same notice can show again.
    static var waitingForICloud: Notice {
        Notice(title: "Waiting for iCloud to finish syncing this letter", message: "Another device changed it. Try again in a minute.")
    }

    /// Dom Sorter leaves the letter alone until iCloud brings a newer version of its details from another device.
    func waitsForICloud(_ id: DocumentID?) -> Bool {
        guard let id else { return false }
        return heartbeat?.syncing?.contains(id) == true
    }

    /// Reading on this Mac starts a pass now instead of at its next minute; a request from the iPhone comes by iCloud.
    private func sortSoon() {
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

    /// Saves the answer on the newer letter (the old one is never touched); Undo takes it back, and Dom Sorter looks again
    /// at the old letter's deadline reminder.
    func answerReplacement(_ answer: ReplacementAnswer) async {
        guard let folder else { return }
        do {
            if try DetailsEditor(folder: folder).answerReplacement(answer) == nil {
                notice = Notice(title: "Couldn't save the answer", message: "Pull down to refresh, then try again.")
            } else {
                offerUndo(UndoOffer(replacement: answer))
                sortSoon()
            }
        } catch is DetailsStore.WaitingForICloud {
            notice = Self.waitingForICloud
        } catch {
            notice = Notice(title: "Couldn't save the answer", message: "Pull down to refresh, then try again.")
        }
        await refresh()
    }

    /// Leaves a request in the letter's details; Dom Sorter reads it again on its next pass.
    func readAgain(_ id: DocumentID) async {
        guard let folder else { return }
        do {
            try DetailsEditor(folder: folder).requestReadAgain(for: id)
            sortSoon()
        } catch is DetailsStore.WaitingForICloud {
            notice = Self.waitingForICloud
        } catch {
            notice = Notice(title: "Couldn't ask to read it again", message: "Pull down to refresh, then try again.")
        }
        await refresh()
    }

    /// Read folder again: a facts-only request on every letter in the folder and below; Dom Sorter reads 3 per pass.
    func readFolderAgain(_ path: String) async {
        guard let folder else { return }
        do {
            try DetailsEditor(folder: folder).requestFactsReadAgain(for: folderHome(path).lettersToReadAgain)
            sortSoon()
        } catch is DetailsStore.WaitingForICloud {
            notice = Self.waitingForICloud
        } catch {
            notice = Notice(title: "Couldn't ask to read the folder again", message: "Pull down to refresh, then try again.")
        }
        await refresh()
    }

    /// The Replaces row's Remove in Edit: saved at once, the old letter shows on its folder home again.
    func removeReplaces(for id: DocumentID) async {
        guard let folder else { return }
        do {
            try DetailsEditor(folder: folder).removeReplaces(for: id)
            sortSoon()
        } catch is DetailsStore.WaitingForICloud {
            notice = Self.waitingForICloud
        } catch {
            notice = Notice(title: "Couldn't remove it", message: "Pull down to refresh, then try again.")
        }
        await refresh()
    }

    func setPaperCopy(_ paperCopy: PaperCopy, for id: DocumentID) async {
        guard let folder else { return }
        do {
            try DetailsEditor(folder: folder).setPaperCopy(paperCopy, for: id)
        } catch {
            notice = Notice(title: "Couldn't save the paper copy", message: "Pull down to refresh, then try again.")
        }
        await refresh()
    }

    // MARK: Folders

    /// `nil` when it worked, otherwise what to tell the owner.
    func addFolder(_ name: String) async -> String? {
        guard let folder else { return nil }
        let message: String?
        do {
            try FolderEditor(folder: folder).add(name)
            message = nil
        } catch {
            message = Self.message(for: error, name: name)
        }
        await refresh()
        return message
    }

    /// Makes a folder inside `parent` (a path such as `Work`). `nil` when it worked, otherwise what to tell the owner.
    func addSubfolder(_ name: String, in parent: String) async -> String? {
        guard let folder, let parent = FolderPath(path: parent) else { return nil }
        let message: String?
        do {
            try FolderEditor(folder: folder).addSubfolder(name, in: parent)
            message = nil
        } catch {
            message = Self.message(for: error, name: name)
        }
        await refresh()
        return message
    }

    /// `nil` when it worked, otherwise what to tell the owner.
    func renameFolder(_ oldName: String, to newName: String) async -> String? {
        guard let folder else { return nil }
        let message: String?
        do {
            let renamed = try FolderEditor(folder: folder).rename(oldName, to: newName)
            if let from = FolderPath([oldName]), let to = FolderPath([renamed]) {
                renameRecent([FolderRename(from: from, to: to)])
            }
            #if os(macOS)
            if sidebar == .folder(oldName) { sidebar = .folder(renamed) }
            #endif
            message = nil
        } catch {
            message = Self.message(for: error, name: newName)
        }
        await refresh()
        return message
    }

    private static func message(for error: Error, name: String) -> String {
        switch error as? FolderEditorError {
        case .emptyName: "Type a name for the folder."
        case .nameTaken: "There's already a folder called “\(FileNamer.clean(name))”. Choose another name."
        case .inbox: "Inbox is where new letters arrive. Choose another name."
        case .notFound: "This folder isn't there any more. Pull down to refresh."
        case .nameTooLong: "Folder names can be up to \(FolderPath.maxNameLength) characters. Choose a shorter one."
        case .tooDeep: "Folders can go 3 levels deep. Make this one a level higher."
        case .renameUndone, .renamePartlyUndone: "Check that iCloud Drive is on, then try again."
        case nil: "Check that iCloud Drive is on, then try again."
        }
    }

    // MARK: Add to Inbox

    /// Copies PDFs and photos dropped on the Mac window or picked in Files on the iPhone into Inbox, also from inside
    /// folders; the originals stay where they are. Files already in the Dom folder are left alone, so filed letters aren't read twice.
    func addToInbox(_ dropped: [URL]) async {
        guard let folder else { return }
        let domPath = folder.root.resolvingSymlinksInPath().path(percentEncoded: false)
        let domPrefix = domPath.hasSuffix("/") ? domPath : domPath + "/"
        let (added, skipped) = await Task.detached { () -> (Int, Int) in
            var added = 0
            var skipped = 0
            for item in dropped {
                let accessing = item.startAccessingSecurityScopedResource()
                defer { if accessing { item.stopAccessingSecurityScopedResource() } }
                for file in InboxWriter.files(in: [item]) where !file.resolvingSymlinksInPath().path(percentEncoded: false).hasPrefix(domPrefix) {
                    do {
                        _ = try InboxWriter.kind(of: file)
                        try InboxWriter.copy(file, named: file.lastPathComponent, into: folder)
                        added += 1
                    } catch {
                        skipped += 1
                    }
                }
            }
            return (added, skipped)
        }.value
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

    // MARK: Links

    func link(_ id: DocumentID, toEvent externalID: String) async {
        guard let folder else { return }
        do {
            try DocumentLinks(folder: folder).link(id, toEvent: externalID)
        } catch {
            notice = Notice(title: "Couldn't link the letter", message: "Pull down to refresh, then try again.")
        }
        await refresh()
    }

    func unlink(_ id: DocumentID, fromEvent externalID: String) async {
        guard let folder else { return }
        do {
            try DocumentLinks(folder: folder).unlink(id, fromEvent: externalID)
        } catch {
            notice = Notice(title: "Couldn't remove the link", message: "Pull down to refresh, then try again.")
        }
        await refresh()
    }

    // MARK: Access

    private static func currentToDoAccess() -> [Bool] {
        [AccessKind.reminders.isGranted, AccessKind.calendar.isGranted]
    }

    /// A writer made before access was granted stays blind, so the owner's switch in System Settings needs a new one.
    func refreshToDoAccess() {
        let now = Self.currentToDoAccess()
        guard now != toDoAccess else { return }
        toDoAccess = now
        toDoWriter = ToDoWriter(name: Flavor.current.toDoName)
    }

    private func ensure(_ kind: AccessKind) async -> Bool {
        if isSample { return true }
        guard await kind.ensure() else {
            notice = .denied(kind)
            return false
        }
        // Access may have come from elsewhere (Settings › Reading, System Settings) since the writer was made.
        refreshToDoAccess()
        return true
    }

    /// The first edit of a to-do asks for Reminders and Calendar; a no just means the edit saves without them.
    private func askForToDoAccess() async {
        guard !isSample else { return }
        _ = await AccessKind.reminders.ensure()
        _ = await AccessKind.calendar.ensure()
        refreshToDoAccess()
    }
}
