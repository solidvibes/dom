import Foundation

/// What a new folder is called to the owner: a topic joins its area's list, an employer is a folder in Work.
public enum NewFolderKind: Sendable {
    case topic, employer, folder

    public var noun: String {
        switch self {
        case .topic: "topic"
        case .employer: "employer"
        case .folder: "folder"
        }
    }
}

/// After filing somewhere other than the suggestion: the From rule the owner could be asked about.
public struct RuleOfferCheck: Equatable, Sendable {
    public let sender: String
    /// As spelled on disk.
    public let folder: FolderPath
    /// That sender's From rule, which Always changes instead of adding one.
    public let existing: String?
}

/// Where letters go, worked out from the folders on disk (`folderPaths`) and the topic list.
public struct FolderPlacement: Sendable {
    public let folderPaths: [String]
    public let topics: TopicList

    public init(folderPaths: [String], topics: TopicList) {
        self.folderPaths = folderPaths
        self.topics = topics
    }

    /// The folder as spelled on disk, and whether it is new: not on disk and not a topic on the list.
    /// A list topic whose folder isn't made yet is filed into without being new.
    public func place(_ path: FolderPath) -> (path: FolderPath, isNew: Bool) {
        let matched = path.matched(in: folderPaths)
        return (matched, !folderPaths.contains(matched.path) && !topics.isOnList(matched, folders: folderPaths))
    }

    public func newKind(of path: FolderPath) -> NewFolderKind {
        guard path.depth > 1 else { return .folder }
        if path.depth == 2, topics.isEmployerArea(path.top) { return .employer }
        return topics.topics(in: path.prefix(path.depth - 1)) != nil ? .topic : .folder
    }

    /// The list topics whose folders aren't made yet, in tree order with the folders on disk.
    public func unmadeTopics() -> Set<String> {
        Set(topics.places(in: folderPaths).map(\.path).filter { !folderPaths.contains($0) })
    }

    /// Dom Sorter's suggested folder as spelled on disk, and whether it would be a new folder.
    public func suggestion(for item: LibraryItem) -> (path: FolderPath, isNew: Bool)? {
        guard let path = item.details?.suggestedFolder.flatMap(FolderPath.init(path:)) else { return nil }
        return place(path)
    }

    /// Ready letters "File all as suggested" would move: their suggested folder exists or is a topic already on the
    /// list, and no number question is open on them.
    public func fileableAsSuggested(_ inbox: [LibraryItem]) -> [LibraryItem] {
        inbox.filter { $0.status == .ready && $0.details?.accountNumber?.isOpen != true && suggestion(for: $0)?.isNew == false }
    }

    /// The folder Dom Sorter suggested when it read a filed letter again, when that isn't where the letter is.
    public func moveSuggestion(for item: LibraryItem) -> (path: FolderPath, isNew: Bool)? {
        guard item.status == .filed, item.details?.rereadAt != nil, let suggestion = suggestion(for: item),
              suggestion.path.path != item.folder
        else { return nil }
        return suggestion
    }

    /// Asked when the letter has a sender a rule can fit, the folder isn't the suggestion (as spelled on disk, ignoring
    /// case), no To rule made the suggestion, and no account number decided the letter.
    public func ruleOffer(for item: LibraryItem, filedIn path: FolderPath, rules: SortingRules) -> RuleOfferCheck? {
        guard let details = item.details, details.accountNumber == nil, let sender = details.sender else { return nil }
        let chosen = place(path).path
        guard SortingRule(kind: .from, name: sender, folder: chosen).fits(sender),
              suggestion(for: item)?.path.path.caseInsensitiveCompare(chosen.path) != .orderedSame,
              details.suggestedByRule.flatMap(rules.rule(id:))?.kind != .to
        else { return nil }
        return RuleOfferCheck(sender: sender, folder: chosen, existing: rules.fromRule(forSender: sender)?.id)
    }
}
