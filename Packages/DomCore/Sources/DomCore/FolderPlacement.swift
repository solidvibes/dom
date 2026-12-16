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

/// "Make this a rule…" after the owner picks a folder other than Dom's: where the rule would lead and what the rule
/// sheet ticks first.
public struct RuleHint: Equatable, Sendable {
    /// As spelled on disk.
    public let folder: FolderPath
    /// `nil` when the letter has nothing to tick.
    public let tick: RuleDraft.Condition?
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
    /// list, no number question is open on them, and they don't ask "Not for you?".
    public func fileableAsSuggested(_ inbox: [LibraryItem]) -> [LibraryItem] {
        inbox.filter {
            $0.status == .ready && $0.details?.accountNumber?.isOpen != true && $0.details?.forYou != .asking
                && suggestion(for: $0)?.isNew == false
        }
    }

    /// The folder Dom Sorter suggested when it read a filed letter again, when that isn't where the letter is.
    public func moveSuggestion(for item: LibraryItem) -> (path: FolderPath, isNew: Bool)? {
        guard item.status == .filed, item.details?.rereadAt != nil, let suggestion = suggestion(for: item),
              suggestion.path.path != item.folder
        else { return nil }
        return suggestion
    }

    /// Shown when the folder isn't Dom's suggestion (as spelled on disk, ignoring case), the letter isn't held by "Not
    /// for you?", and no door that fits the letter already leads there. `doors` are the owner's and the card doors,
    /// `text` the letter's saved text, `items` every item in the library, `cards` every card.
    ///
    /// The sheet starts from the number when the letter is linked to a card door; else from the addressee when the
    /// letter is someone else's (a legal form, or not one of the usual addressees nor the Me card's name); else from
    /// the sender.
    public func ruleHint(
        for item: LibraryItem, in path: FolderPath, doors: [SortingRule], text: String?, items: [LibraryItem], cards: [Card]
    ) -> RuleHint? {
        guard let details = item.details, !details.isHeld else { return nil }
        let chosen = place(path).path
        guard suggestion(for: item)?.path.path.caseInsensitiveCompare(chosen.path) != .orderedSame else { return nil }
        let letter = DoorCheck.Letter(details: details, text: text)
        guard !doors.contains(where: { $0.folder.path.caseInsensitiveCompare(chosen.path) == .orderedSame && letter.fits($0) })
        else { return nil }
        return RuleHint(folder: chosen, tick: tick(details, letter: letter, doors: doors, items: items, cards: cards))
    }

    private func tick(_ details: DocumentDetails, letter: DoorCheck.Letter, doors: [SortingRule], items: [LibraryItem], cards: [Card]) -> RuleDraft.Condition? {
        if details.accountNumber?.card != nil, doors.contains(where: { $0.isCardDoor && letter.fits($0) }) { return .number }
        if let addressee = details.addressee, Self.isSomeoneElse(addressee, items: items, cards: cards) { return .addressee }
        if details.sender != nil { return .sender }
        return details.addressee != nil ? .addressee : nil
    }

    /// Not the owner: the addressee carries a legal form, or it isn't one of the most common addressees of the filed
    /// letters and doesn't fit the Me card's name.
    static func isSomeoneElse(_ addressee: String, items: [LibraryItem], cards: [Card]) -> Bool {
        if LegalForm.has(addressee) { return true }
        let owners = RuleIdeas.mostCommon(items.filter { $0.status == .filed }.compactMap { $0.details?.addressee })
        let meNames = cards.filter { $0.kind == .person && $0.title == CardKind.meTitle }
            .compactMap { $0.slots.first { $0.section?.key == "person" }?.field("name")?.text }
        return !owners.contains(SortingRule.words(addressee)) && !meNames.contains { SortingRule.addresseeRun($0, in: addressee) }
    }
}
