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

/// After filing somewhere other than the suggestion: the rule the owner could be asked about.
public struct RuleOfferCheck: Equatable, Sendable {
    /// From: the sender. To: the addressee without its legal form.
    public let kind: SortingRule.Kind
    public let name: String
    /// As spelled on disk. A To rule gets the top folder.
    public let folder: FolderPath
    /// That name's rule of the same kind, which Always changes instead of adding one.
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

    /// Asked when the folder isn't the suggestion (as spelled on disk, ignoring case), no To rule made the suggestion
    /// and no account number decided the letter. A letter addressed to someone other than the owner, filed into a
    /// folder that fits that name, offers a To rule; otherwise a letter with a sender a rule can fit offers a From
    /// rule. `items` is every item in the library, `cards` every card.
    public func ruleOffer(for item: LibraryItem, filedIn path: FolderPath, rules: SortingRules, items: [LibraryItem], cards: [Card]) -> RuleOfferCheck? {
        guard let details = item.details, details.accountNumber == nil else { return nil }
        let chosen = place(path).path
        guard suggestion(for: item)?.path.path.caseInsensitiveCompare(chosen.path) != .orderedSame,
              details.suggestedByRule.flatMap(rules.rule(id:))?.fromOrTo?.kind != .to
        else { return nil }
        if let offer = toOffer(details, chosen: chosen, rules: rules, items: items, cards: cards) { return offer }
        guard let sender = details.sender, SortingRule(kind: .from, name: sender, folder: chosen).fits(sender) else { return nil }
        return RuleOfferCheck(kind: .from, name: sender, folder: chosen, existing: rules.fromRule(forSender: sender)?.id)
    }

    /// Not the owner: the addressee carries a legal form, or it isn't one of the most common addressees of the
    /// filed letters and doesn't fit the Me card's name. Fits: a To rule named like the addressee fits the top folder's
    /// name, or one named like the top folder fits the addressee.
    private func toOffer(_ details: DocumentDetails, chosen: FolderPath, rules: SortingRules, items: [LibraryItem], cards: [Card]) -> RuleOfferCheck? {
        guard let addressee = details.addressee else { return nil }
        let name = SortingRule.cleanName(LegalForm.strip(addressee))
        let top = chosen.prefix(1)
        if !LegalForm.has(addressee) {
            let owners = RuleIdeas.mostCommon(items.filter { $0.status == .filed }.compactMap { $0.details?.addressee })
            let meNames = cards.filter { $0.kind == .person && $0.title == CardKind.meTitle }
                .compactMap { $0.slots.first { $0.section?.key == "person" }?.field("name")?.text }
            guard !owners.contains(SortingRule.words(addressee)),
                  !meNames.contains(where: { SortingRule(kind: .to, name: $0, folder: top).fits(addressee) })
            else { return nil }
        }
        guard SortingRule(kind: .to, name: name, folder: top).fits(top.top)
                || SortingRule(kind: .to, name: top.top, folder: top).fits(addressee)
        else { return nil }
        let existing = rules.toRules.first { $0.fromOrTo.map { SortingRule.words(LegalForm.strip($0.name)) } == SortingRule.words(name) }
        return RuleOfferCheck(kind: .to, name: name, folder: top, existing: existing?.id)
    }
}
