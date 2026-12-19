import DomCore
import DomSorting
import Foundation
import Observation
import SwiftUI
#if os(iOS)
import UIKit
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
    /// Good news, not a problem: it gets a success tap, not a warning.
    var isGood = false

    static func denied(_ kind: AccessKind) -> Notice {
        Notice(title: kind.deniedTitle, message: kind.deniedMessage, access: kind)
    }

    /// A new one each time, so the same notice can show again.
    static var waitingForICloud: Notice {
        Notice(title: "Waiting for iCloud to finish syncing this letter", message: "Another device changed it. Try again in a minute.")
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

    /// First open with no folder: what Dom is, what it is built on, the folder, how to send files to Dom (Mac) and reading, then Reminders and
    /// Calendar and Contacts, each skipped once its question was answered.
    enum FirstRun: String, Equatable {
        case welcome, builtOn, folder, sendFiles, reading, dueDates, birthdays

        /// The steps after this one, in order.
        var later: [FirstRun] {
            #if os(macOS)
            let all: [FirstRun] = [.welcome, .builtOn, .folder, .sendFiles, .reading, .dueDates, .birthdays]
            #else
            let all: [FirstRun] = [.welcome, .builtOn, .folder, .reading, .dueDates, .birthdays]
            #endif
            return Array(all.drop { $0 != self }.dropFirst())
        }

        var isNeeded: Bool {
            switch self {
            case .dueDates: AccessKind.reminders.isUndecided || AccessKind.calendar.isUndecided
            case .birthdays: AccessKind.contacts.isUndecided
            case .welcome, .builtOn, .folder, .sendFiles, .reading: true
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
    /// The owner's sorting rules, read with the folder; a delete in Settings shows at once, before the file is written.
    var rules = SortingRules()
    /// The cards' known numbers as doors on their folders (`CardDoors`), and what each door fits with the letters you
    /// have (`DoorCheck`, by door id): worked out off the main actor after a refresh that changed what they come from.
    private(set) var cardDoors: [SortingRule] = []
    private(set) var doorResults: [String: DoorCheck.Result] = [:]
    /// The check behind `doorResults`, for the rule sheet's count while a rule is being changed.
    @ObservationIgnored private(set) var doorCheck: DoorCheck?
    @ObservationIgnored private var doorInputs: DoorInputs?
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
    /// What the last refresh read and worked out, reused while the files behind it are unchanged.
    @ObservationIgnored private var snapshotCache = SnapshotCache()
    var notice: Notice?
    /// Goes up with each filing, for the success haptic.
    var filedCount = 0
    #if os(iOS)
    let scan = ScanSession()
    /// The Files picker for adding PDFs and photos to Inbox, from the Inbox toolbar or the Scan button's menu.
    var isImporting = false
    /// Letters whose PDF couldn't be read here (broken, locked), by item ID: tried again at the next launch.
    @ObservationIgnored private var unreadableLetters: Set<String> = []
    /// Reads new letters on this iPhone when the household chose an online AI or Apple's AI.
    let phoneReader: PhoneReader
    /// Being-read letters whose claim was given up (released), by item ID: they wait for the Mac.
    private(set) var leftForMac: Set<String> = []
    /// Being-read letters this iPhone claimed and still reads (fresh claims), by item ID.
    private(set) var claimedHere: Set<String> = []
    #else
    /// Reading new letters in this process, when this Mac is the named reader.
    let reading: ReaderModel
    /// Files shared to Dom from other Mac apps, waiting in the App Group.
    @ObservationIgnored private var sharedWatcher: InboxWatcher?
    /// Files from Open With or the Dock icon, gathered for a moment so one open of several files is one batch.
    @ObservationIgnored private var outsideFiles: [URL] = []
    @ObservationIgnored private var outsideBatch: Task<Void, Never>?
    #endif
    private(set) var firstRun: FirstRun?
    /// The household's choice of AI, this device's keys and Apple's AI.
    let readingChoice = ReadingChoiceModel()
    /// Where each Being read letter goes judging by its saved text alone, by item ID. Worked out, never stored.
    private(set) var firstSorts: [String: FirstSort] = [:]
    /// What each Being read letter's saved texts say before the Mac reads it (amount, pay-by day, payment details, last
    /// day to object), by item ID. Worked out, never stored.
    private(set) var findings: [String: TextFindings] = [:]
    /// What each findings was worked out from: the letter's ID, whether its second reading is here, and today.
    @ObservationIgnored private var findingsKeys: [String: String] = [:]
    /// The owner's filing requests for Inbox letters, by letter ID.
    private(set) var fileRequests: [DocumentID: FileRequest] = [:]
    /// What each first sort was worked out from: the letter's ID and the fingerprints of the rules and the cards' numbers.
    @ObservationIgnored private var firstSortKeys: [String: String] = [:]
    /// The folders and topics the first sorts were placed with; others work them all out again.
    @ObservationIgnored private var firstSortPlace: (folders: [String], topics: TopicList)?
    /// The ID of each Inbox letter without details, by item ID, with the file size it was worked out for.
    @ObservationIgnored private var letterIDs: [String: (size: Int, id: DocumentID)] = [:]
    @ObservationIgnored private var isReadingLetters = false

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
    /// Recent searches and suggestions.
    @ObservationIgnored private(set) lazy var search = SearchModel(app: self)
    /// Explain a letter with Claude: the switch, the key and this session's answers.
    @ObservationIgnored private(set) lazy var explain = ExplainModel(app: self)
    /// Sort this folder.
    @ObservationIgnored private(set) lazy var sort = SortModel(app: self)

    @ObservationIgnored let defaults: UserDefaults
    @ObservationIgnored private var isRefreshing = false
    /// Asked for while a refresh was running (after an own action): run once more so the result isn't stale.
    @ObservationIgnored private var refreshAgain = false

    init(start: FolderAccess.Resolved, defaults: UserDefaults) {
        self.defaults = defaults
        #if os(macOS)
        reading = ReaderModel(readingChoice: readingChoice)
        #else
        phoneReader = PhoneReader(readingChoice: readingChoice, defaults: defaults)
        #endif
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
        readingChoice.use(library?.folder)
        #if os(macOS)
        reading.use(library?.folder.root)
        watchShared()
        #else
        phoneReader.read = { [weak self] in Task { await self?.refresh() } }
        phoneReader.use(library?.folder)
        #endif
        #if DOM_TEST && os(iOS)
        importForTests()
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

    #if DOM_TEST && os(iOS)
    /// UI tests: `-DomImport <path>` adds that file to Inbox as the Files picker would, once the household's choice is read,
    /// so it is claimed and read on this iPhone. Only into the fixture folder given by `-DomFolderPath`.
    private func importForTests() {
        let defaults = UserDefaults.standard
        guard let path = defaults.string(forKey: "DomImport"), let fixture = defaults.string(forKey: "DomFolderPath"),
              folder?.root.standardizedFileURL == URL(filePath: fixture, directoryHint: .isDirectory).standardizedFileURL
        else { return }
        Task {
            await readingChoice.refresh()
            await addToInbox([URL(filePath: path)])
        }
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
            readingChoice.use(folder)
            #if os(macOS)
            reading.use(url)
            Task { await takeShared() }
            #else
            phoneReader.use(folder)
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
            let letters = letterIDs.values.map(\.id)
            let cache = snapshotCache
            let snapshot = await Task.detached { LibrarySnapshot.read(current, index: index, letters: letters, cache: cache) }.value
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
                snapshotCache = snapshot.cache
                if fileRequests != snapshot.fileRequests { fileRequests = snapshot.fileRequests }
                load = .loaded
                refreshes += 1
                Task { await readNewLetters() }
                Task { await checkDoors() }
                Task { await readingChoice.refresh() }
                #if os(iOS)
                if !isSample, snapshot.library.inbox.contains(where: { $0.status == .beingRead }) { phoneReader.readSoon() }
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

    /// Before the Mac reads a letter: where it goes, as spelled on disk, whether filing would make the folder, whether
    /// one of the owner's rules suggested it, and whether the owner already asked for it to be filed there.
    func firstSort(for item: LibraryItem) -> (path: FolderPath, isNew: Bool, byRule: Bool, requested: Bool)? {
        guard item.status == .beingRead else { return nil }
        if let id = letterID(of: item), let request = fileRequests[id], !request.cancelled, let folder = FolderPath(path: request.folder) {
            let place = placement.place(folder)
            return (place.path, place.isNew, request.rule != nil, true)
        }
        guard let sort = firstSorts[item.id] else { return nil }
        let place = placement.place(sort.folder)
        if case .rule = sort { return (place.path, place.isNew, true, false) }
        return (place.path, place.isNew, false, false)
    }

    /// Before the Mac reads it: what the letter's saved texts say about paying or objecting.
    func findings(for item: LibraryItem) -> TextFindings? {
        item.status == .beingRead ? findings[item.id] : nil
    }

    /// The letter's ID: from its details, else worked out from its file while it waits for the Mac.
    func letterID(of item: LibraryItem) -> DocumentID? {
        item.details?.id ?? letterIDs[item.id]?.id
    }

    /// For each Inbox letter the Mac hasn't read yet, one at a time off the main thread: its saved text, else on the
    /// iPhone the PDF read two ways (saved only when no text is there), then where it goes (`firstSorts`) and what its
    /// texts say (`findings`). The Mac app never reads a PDF here: its reader reads the letter at once.
    private func readNewLetters() async {
        guard !isReadingLetters, let library else { return }
        isReadingLetters = true
        defer { isReadingLetters = false }
        let folder = library.folder
        let waiting = library.inbox.filter { $0.status == .beingRead && !$0.isPlaceholder && $0.url.pathExtension.lowercased() == "pdf" }
        let ids = Set(waiting.map(\.id))
        letterIDs = letterIDs.filter { ids.contains($0.key) }
        #if os(iOS)
        if leftForMac.contains(where: { !ids.contains($0) }) { leftForMac = leftForMac.filter { ids.contains($0) } }
        if claimedHere.contains(where: { !ids.contains($0) }) { claimedHere = claimedHere.filter { ids.contains($0) } }
        #endif
        firstSortKeys = firstSortKeys.filter { ids.contains($0.key) }
        findingsKeys = findingsKeys.filter { ids.contains($0.key) }
        if firstSorts.keys.contains(where: { !ids.contains($0) }) { firstSorts = firstSorts.filter { ids.contains($0.key) } }
        if findings.keys.contains(where: { !ids.contains($0) }) { findings = findings.filter { ids.contains($0.key) } }
        guard !waiting.isEmpty else { return }
        let folders = library.folderPaths
        if firstSortPlace?.folders != folders || firstSortPlace?.topics != topics {
            firstSortKeys = [:]
            firstSortPlace = (folders, topics)
        }
        let rules = rules, cards = cards, placement = placement
        let letters = library.items.compactMap(\.details)
        let numbers = await Task.detached { CardNumbers(cards: cards, letters: letters) }.value
        let fingerprints = "\(rules.fingerprint)|\(numbers.fingerprint)"
        // A letter's filing request is read with its ID: refresh once new IDs are known, before any slow read.
        let knownIDs = Set(letterIDs.keys)
        for item in waiting where item.details == nil { _ = await workOutID(of: item) }
        if !Set(letterIDs.keys).isSubset(of: knownIDs) { Task { await refresh() } }
        #if os(iOS)
        await findClaims(waiting, in: folder)
        #endif
        for item in waiting {
            guard folder == self.library?.folder else { return }
            guard let id = await workOutID(of: item) else { continue }
            let key = "\(id.hex)|\(fingerprints)"
            let today = Day(date: .now)
            var findingsKey = await findingsKey(id, in: folder, today: today)
            guard firstSortKeys[item.id] != key || findingsKeys[item.id] != findingsKey else { continue }
            var saved = await Task.detached { DetailsStore(folder: folder).savedText(for: id) }.value
            #if os(iOS)
            if saved == .none, item.details == nil, heartbeat?.reading != id, !unreadableLetters.contains(item.id) {
                saved = await readText(of: item, id: id, in: folder)
                findingsKey = await self.findingsKey(id, in: folder, today: today)
            }
            #endif
            guard case .text(let text) = saved else { continue }
            if firstSortKeys[item.id] != key {
                let sort = await Task.detached { FirstSort.find(text: text, rules: rules, numbers: numbers, cards: cards, placement: placement) }.value
                guard folder == self.library?.folder else { return }
                if firstSorts[item.id] != sort { firstSorts[item.id] = sort }
                firstSortKeys[item.id] = key
            }
            if findingsKeys[item.id] != findingsKey {
                let url = item.url
                let found = await Task.detached { () -> TextFindings in
                    let second: SecondReading? = if case .reading(let reading) = DetailsStore(folder: folder).savedSecondText(for: id) { reading } else { nil }
                    let created = try? url.resourceValues(forKeys: [.creationDateKey]).creationDate
                    let scanDay = TextFindings.scanDay(fileCreated: created, today: today)
                    let found = TextFindings.find(text: text, second: second, scanDay: scanDay, today: today)
                    let letterDate = OldPaper.letterDate(model: nil, text: text, second: second, fallback: Day(date: created ?? .now))
                    return OldPaper.isOld(letterDate, today: today) ? found.forOldPaper(today: today) : found
                }.value
                guard folder == self.library?.folder else { return }
                if findings[item.id] != found { findings[item.id] = found }
                findingsKeys[item.id] = findingsKey
            }
        }
    }

    /// "<letter ID>|<second reading here>|<today>": findings are worked out again when one of them changes.
    private func findingsKey(_ id: DocumentID, in folder: DomFolder, today: Day) async -> String {
        let url = folder.secondTextURL(for: id)
        let hasSecond = await Task.detached { FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) }.value
        return "\(id.hex)|\(hasSecond)|\(today)"
    }

    /// The details' ID, else the hash of the file, worked out again only when its size changed.
    private func workOutID(of item: LibraryItem) async -> DocumentID? {
        if let id = item.details?.id { return id }
        let url = item.url
        let known = letterIDs[item.id]
        let found = await Task.detached { () -> (size: Int, id: DocumentID)? in
            guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize else { return nil }
            if let known, known.size == size { return known }
            return (try? DocumentID.of(fileAt: url)).map { (size, $0) }
        }.value
        letterIDs[item.id] = found
        return found?.id
    }

    #if os(iOS)
    /// Which being-read letters this iPhone reads (its own fresh claim) and which an iPhone gave up: its released claim is
    /// the only one in the file, so the letter waits for the Mac.
    private func findClaims(_ waiting: [LibraryItem], in folder: DomFolder) async {
        let letters = waiting.compactMap { item in letterID(of: item).map { (item.id, $0) } }
        let me = phoneReader.installID
        let (left, mine) = await Task.detached { () -> (Set<String>, Set<String>) in
            let claims = ReadClaimStore(folder: folder)
            var left: Set<String> = [], mine: Set<String> = []
            for (item, id) in letters {
                switch claims.find(id) {
                case .claim(let claim) where claim.installID == me && claim.isFresh(now: .now): mine.insert(item)
                case .none where Self.releasedByAnIPhone(folder.claimURL(for: id)): left.insert(item)
                default: continue
                }
            }
            return (left, mine)
        }.value
        guard folder == library?.folder else { return }
        if left != leftForMac { leftForMac = left }
        if mine != claimedHere { claimedHere = mine }
    }

    nonisolated private static func releasedByAnIPhone(_ url: URL) -> Bool {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let data = try? Data(contentsOf: url), let claim = try? decoder.decode(ReadClaim.self, from: data) else { return false }
        return claim.released && claim.device == .iPhone
    }

    /// Being read on this iPhone: now, or next (its own fresh claim) while this iPhone can read and isn't stuck.
    func isReadingHere(_ item: LibraryItem) -> Bool {
        if let reading = phoneReader.reading, letterID(of: item) == reading { return true }
        let stuck = phoneReader.activity == .needsKey || { if case .waitingForAI = phoneReader.activity { true } else { false } }()
        return phoneReader.canRead && !stuck && claimedHere.contains(item.id)
    }

    /// The claim a scan or an import writes before the letter lands, so this iPhone reads it; none for the sample letters.
    var readClaim: (@Sendable (URL) -> Void)? {
        isSample ? nil : phoneReader.claim
    }

    /// Reads the whole PDF (up to 30 pages) two ways and saves its text when none is there yet, an empty one too, so it
    /// isn't read again; then the second reading from the same read, only when this device just wrote the text. Runs on
    /// in the background for a while if the app goes away meanwhile. A PDF that can't be read is left until the next launch.
    private func readText(of item: LibraryItem, id: DocumentID, in folder: DomFolder) async -> DetailsStore.SavedText {
        let time = BackgroundTime(name: "Read a new letter")
        defer { time.end() }
        let url = item.url
        let text = await Task.detached { () -> String? in
            guard let read = try? await TextReader().read(coordinatedPDFAt: url) else { return nil }
            let store = DetailsStore(folder: folder)
            if (try? store.addText(read.text, for: id)) == true, let second = read.second {
                _ = try? store.addSecondText(second, for: id)
            }
            return read.text
        }.value
        guard let text else {
            unreadableLetters.insert(item.id)
            return .none
        }
        return .text(text)
    }
    #endif

    /// What the card doors and door checks are worked out from.
    private struct DoorInputs: Equatable {
        let rules: SortingRules
        let cards: [Card]
        let details: [DocumentDetails]
        let folders: [String]
        let topics: TopicList
        let texts: Int
    }

    /// Card doors and door checks, again only when the rules, cards, letters, folders, topics or saved texts changed.
    private func checkDoors() async {
        guard let library else { return }
        let inputs = DoorInputs(
            rules: rules, cards: cards, details: library.items.compactMap(\.details), folders: library.folderPaths, topics: topics,
            texts: searchIndex.textCount
        )
        guard inputs != doorInputs else { return }
        doorInputs = inputs
        let items = library.items, index = searchIndex, placement = placement
        let (doors, check) = await Task.detached { () -> ([SortingRule], DoorCheck) in
            let numbers = CardNumbers(cards: inputs.cards, letters: inputs.details)
            let doors = CardDoors.doors(numbers: numbers, cards: inputs.cards, placement: placement)
            let letters = DoorCheck.letters(items: items) { index.text(for: $0) }
            return (doors, DoorCheck(rules: inputs.rules, cardDoors: doors, folders: inputs.folders, topics: inputs.topics, letters: letters))
        }.value
        let results = await Task.detached { check.checkAll() }.value
        guard doorInputs == inputs else { return }
        cardDoors = doors
        doorCheck = check
        doorResults = results
    }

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
        switch phoneReader.activity {
        case _ where isSample: break
        case .reading: return .phone(.readingOnThisIPhone)
        case .needsKey where waiting > 0: return .phone(.phoneNeedsKey)
        case .waitingForAI where waiting > 0: return .phone(.phoneCannotReachAI)
        default: break
        }
        let live: ReaderState? = nil
        let isReader = false
        #endif
        let line = ReaderLine.make(heartbeat: heartbeat, live: live, waiting: waiting, isReader: isReader, now: .now)
        #if os(iOS)
        if line?.kind == .neverSeen, phoneReader.canRead { return nil }
        #endif
        return line
    }

    /// What the cards know about the owner, for the Me page and search; worked out from `cards`, never stored.
    var profile: Profile {
        Profile(cards: cards, items: library?.items ?? [], today: Day(date: .now))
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

    /// Open With in Finder or Mail, or files and folders dropped on Dom's Dock icon.
    func receiveOutside(_ file: URL) {
        outsideFiles.append(file)
        outsideBatch?.cancel()
        outsideBatch = Task {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            let files = outsideFiles
            outsideFiles = []
            await openFromOutside(files)
        }
    }

    /// Copies them into Inbox like a drop on the window and shows Inbox. While the sample letters are open or no folder is
    /// chosen they wait in the App Group, as Share → Dom does, and go in once the folder is chosen.
    private func openFromOutside(_ files: [URL]) async {
        navigation.sidebar = .inbox
        navigation.listPath = []
        if folder != nil, !isSample {
            await addToInbox(files)
            return
        }
        let (accepted, skipped) = await Task.detached { InboxWriter.acceptable(in: files) }.value
        var kept = 0
        for file in accepted where (try? ShareQueue.add(file, named: file.lastPathComponent)) != nil { kept += 1 }
        let left = skipped + accepted.count - kept
        let app = Flavor.current.appName
        let leftOut = left == 1 ? "1 file wasn't taken: \(app) takes PDFs and photos up to 100 MB." : "\(left) files weren't taken: \(app) takes PDFs and photos up to 100 MB."
        if kept > 0 {
            let when = isSample ? "you leave the sample letters" : "you choose your \(Flavor.current.folderName) folder"
            notice = Notice(
                title: kept == 1 ? "1 file is waiting" : "\(kept) files are waiting",
                message: "\(app) adds \(kept == 1 ? "it" : "them") to Inbox once \(when)." + (left > 0 ? " " + leftOut : "")
            )
        } else if left > 0 {
            notice = Notice(title: left == 1 ? "1 file wasn't taken" : "\(left) files weren't taken", message: "\(app) takes PDFs and photos up to 100 MB.")
        }
    }
    #endif

    /// Copies PDFs and photos dropped on the Mac window or picked in Files on the iPhone into Inbox, also from inside
    /// folders; the originals stay where they are. Files already in the Dom folder are left alone, so filed letters aren't read twice.
    func addToInbox(_ dropped: [URL]) async {
        guard let folder else { return }
        #if os(iOS)
        let claim = readClaim
        #else
        let claim: (@Sendable (URL) -> Void)? = nil
        #endif
        let (added, skipped) = await Task.detached {
            InboxWriter.addDropped(dropped, into: folder) { file, kind in if kind == .pdf { claim?(file) } }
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
}

#if os(iOS)
/// Background time for one piece of work, ended once: by the work, or by iOS when the time is up.
@MainActor
final class BackgroundTime {
    private var id = UIBackgroundTaskIdentifier.invalid

    init(name: String) {
        id = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in self?.end() }
    }

    func end() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}
#endif
