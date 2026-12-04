import Foundation

/// One refresh of the Dom folder, read off the main thread: the library, its search index, topics, rules, tidy-up
/// suggestions, the cards and the reader's heartbeat. Only changed details files are read again.
public struct LibrarySnapshot: Sendable {
    public let library: Library
    public let heartbeat: ReaderHeartbeat?
    public let index: SearchIndex
    public let topics: TopicList
    public let rules: SortingRules
    /// Rules the folders already show, less those the owner declined.
    public let ruleIdeas: [RuleIdea]
    public let tidySuggestions: [TidySuggestion]
    public let cards: [Card]
    /// The filing requests of Inbox letters, by letter ID.
    public let fileRequests: [DocumentID: FileRequest]
    /// Pass to the next `read`.
    public let cache: SnapshotCache

    /// `nil` when the folder can't be read. `letters`: the IDs of Inbox letters without details, worked out by the app;
    /// their filing requests are read with those of the Inbox letters that have details.
    public static func read(
        _ library: Library, index: SearchIndex, letters: [DocumentID] = [], cache: SnapshotCache = SnapshotCache()
    ) -> LibrarySnapshot? {
        var library = library
        guard (try? library.refresh()) != nil else { return nil }
        var index = index
        index.update(library)
        var cache = cache.folder == library.folder ? cache : SnapshotCache(folder: library.folder)
        let topics = TopicStore(folder: library.folder).read()
        let rules = RuleStore(folder: library.folder).read()
        let stamps = CardStore.stamps(in: library.folder)
        let cards = cache.cards?.stamps == stamps ? cache.cards!.cards : CardStore(folder: library.folder).cards()
        cache.cards = SnapshotCache.Cards(stamps: stamps, cards: cards)
        let inputs = SnapshotCache.Inputs(
            items: library.items, folderPaths: library.folderPaths, topics: topics, rules: rules, cards: cards,
            guesses: TidyGuesses.read(in: library.folder), declined: Set(RuleIdeaChoices.read(in: library.folder).declined)
        )
        if cache.derived?.inputs != inputs {
            let tidy = TidyPlan.suggestions(library: library, topics: topics, rules: rules, cards: cards, guesses: inputs.guesses)
            let ideas = RuleIdeas.find(items: library.items, rules: rules, declined: inputs.declined)
            cache.derived = SnapshotCache.Derived(inputs: inputs, tidy: tidy, ideas: ideas)
        }
        let requests = FileRequestStore(folder: library.folder)
        let inbox = Set(library.inbox.compactMap(\.details?.id) + letters)
        let fileRequests = Dictionary(uniqueKeysWithValues: inbox.compactMap { id in requests.read(id).map { (id, $0) } })
        return LibrarySnapshot(
            library: library, heartbeat: ReaderHeartbeat.read(in: library.folder), index: index, topics: topics, rules: rules,
            ruleIdeas: cache.derived!.ideas, tidySuggestions: cache.derived!.tidy, cards: cards, fileRequests: fileRequests,
            cache: cache
        )
    }
}

/// What the last snapshot read and worked out: the cards are read again only when a card or companion file changed
/// (name, modification date, iCloud conflict), the tidy-up and rule ideas only when what they come from changed.
public struct SnapshotCache: Sendable {
    struct Cards: Sendable {
        let stamps: [CardStore.Stamp]
        let cards: [Card]
    }

    struct Inputs: Equatable, Sendable {
        let items: [LibraryItem]
        let folderPaths: [String]
        let topics: TopicList
        let rules: SortingRules
        let cards: [Card]
        let guesses: TidyGuesses
        let declined: Set<String>
    }

    struct Derived: Sendable {
        let inputs: Inputs
        let tidy: [TidySuggestion]
        let ideas: [RuleIdea]
    }

    let folder: DomFolder?
    var cards: Cards?
    var derived: Derived?

    public init() {
        folder = nil
    }

    init(folder: DomFolder) {
        self.folder = folder
    }
}
