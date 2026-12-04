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

    /// `nil` when the folder can't be read. `letters`: the IDs of Inbox letters without details, worked out by the app;
    /// their filing requests are read with those of the Inbox letters that have details.
    public static func read(_ library: Library, index: SearchIndex, letters: [DocumentID] = []) -> LibrarySnapshot? {
        var library = library
        guard (try? library.refresh()) != nil else { return nil }
        var index = index
        index.update(library)
        let topics = TopicStore(folder: library.folder).read()
        let rules = RuleStore(folder: library.folder).read()
        let cards = CardStore(folder: library.folder).cards()
        let tidy = TidyPlan.suggestions(
            library: library, topics: topics, rules: rules, cards: cards, guesses: TidyGuesses.read(in: library.folder)
        )
        let requests = FileRequestStore(folder: library.folder)
        let inbox = Set(library.inbox.compactMap(\.details?.id) + letters)
        let fileRequests = Dictionary(uniqueKeysWithValues: inbox.compactMap { id in requests.read(id).map { (id, $0) } })
        let ideas = RuleIdeas.find(items: library.items, rules: rules, declined: Set(RuleIdeaChoices.read(in: library.folder).declined))
        return LibrarySnapshot(
            library: library, heartbeat: ReaderHeartbeat.read(in: library.folder), index: index, topics: topics, rules: rules,
            ruleIdeas: ideas, tidySuggestions: tidy, cards: cards, fileRequests: fileRequests
        )
    }
}
