import Foundation

/// Why letters are offered for a move.
public enum TidyReason: Hashable, Sendable {
    /// They sit in an old folder; they get its name as a label, `nil` when it can't be a label.
    case oldFolder(label: String?)
    /// The owner's To rule (named) puts them elsewhere; they get no label.
    case toRule(name: String)
}

/// "Move 4 letters from Car › Kestrel to Car › Insurance": filed letters in one old folder that Dom Sorter guessed
/// belong in one topic of the same area, or filed letters a To rule puts in another folder.
public struct TidySuggestion: Identifiable, Hashable, Sendable {
    public let from: FolderPath
    /// The folder they go to, spelled as on disk where it exists.
    public let to: FolderPath
    public let ids: [DocumentID]
    /// The folder isn't made yet; the move makes it.
    public let isNew: Bool
    public let reason: TidyReason

    /// The old folder's name as the label the letters get; `nil` for a rule card or a name that can't be a label.
    public var label: String? {
        if case .oldFolder(let label) = reason { label } else { nil }
    }

    public var id: String {
        switch reason {
        case .oldFolder: "\(from.path)\n\(to.path)"
        case .toRule: "\(from.path)\n\(to.path)\nrule"
        }
    }
}

/// Groups Dom Sorter's guesses (`.dom/tidy.json`) into tidy-up suggestions. Reads only; moves nothing.
public enum TidyPlan {
    /// One suggestion per (from, to, reason), most letters first. Only Dom's filed letters whose file sits in the
    /// folder their details name. A rule guess gives a rule card while its To rule is still the first that fits and
    /// its folder doesn't hold the letter. Otherwise an old-folder guess naming a topic on the current list gives an
    /// old-folder card, unless a rule (From or To) already puts the letter where it is.
    public static func suggestions(library: Library, topics: TopicList, rules: SortingRules, guesses: TidyGuesses) -> [TidySuggestion] {
        let folders = library.folderPaths
        var groups: [String: (card: TidySuggestion, ids: [DocumentID])] = [:]
        var order: [String] = []
        for item in library.items {
            guard let details = item.details, details.state == .filed, item.folder == details.folder,
                  let from = FolderPath(path: details.folder)
            else { continue }
            let suggestion: TidySuggestion
            if let (to, rule) = ruleTarget(for: details, guess: guesses[rule: details.id], rules: rules, topics: topics, folders: folders) {
                suggestion = TidySuggestion(from: from, to: to, ids: [], isNew: !folders.contains(to.path), reason: .toRule(name: rule.name))
            } else {
                guard let guess = guesses[details.id], guess.folder == details.folder,
                      !isWhereARulePutsIt(details, guess: guesses[rule: details.id], rules: rules, folders: folders),
                      let to = target(for: guess, from: from, topics: topics, folders: folders)
                else { continue }
                suggestion = TidySuggestion(
                    from: from, to: to, ids: [], isNew: !folders.contains(to.path),
                    reason: .oldFolder(label: LabelRules.clean(from.name, folders: folders))
                )
            }
            if groups[suggestion.id] == nil {
                groups[suggestion.id] = (suggestion, [])
                order.append(suggestion.id)
            }
            groups[suggestion.id]?.ids.append(details.id)
        }
        return order.compactMap { groups[$0] }
            .map { TidySuggestion(from: $0.card.from, to: $0.card.to, ids: $0.ids, isNew: $0.card.isNew, reason: $0.card.reason) }
            .sorted { ($1.ids.count, $0.from.path, $0.to.path, $0.id) < ($0.ids.count, $1.from.path, $1.to.path, $1.id) }
    }

    /// Where a rule guess moves a filed letter, spelled as on disk, with its rule: the guess is for the letter's
    /// folder; the first rule that fits now (top folder on disk; the addressee from the details, else the guess) is a To
    /// rule whose folder doesn't hold the letter; the guessed folder is that folder or a place inside it.
    public static func ruleTarget(
        for details: DocumentDetails, guess: RuleGuess?, rules: SortingRules, topics: TopicList, folders: [String]
    ) -> (to: FolderPath, rule: SortingRule)? {
        guard let guess, guess.folder == details.folder, let from = FolderPath(path: details.folder),
              let guessed = guess.to.flatMap(FolderPath.init(path:)),
              let rule = rules.firstMatch(
                  sender: details.sender, senderFull: details.senderFull, addressee: details.addressee ?? guess.addressee, folders: folders
              ),
              rule.kind == .to
        else { return nil }
        let target = rule.folder.matched(in: folders)
        let to = guessed.matched(in: folders)
        guard target.contains(to), !target.contains(from),
              to.depth == target.depth || folders.contains(to.path) || topics.isOnList(to, folders: folders)
        else { return nil }
        return (to, rule)
    }

    /// The first rule that fits the letter puts it in its folder or inside it.
    static func isWhereARulePutsIt(_ details: DocumentDetails, guess: RuleGuess?, rules: SortingRules, folders: [String]) -> Bool {
        guard let from = FolderPath(path: details.folder) else { return false }
        let addressee = details.addressee ?? (guess?.folder == details.folder ? guess?.addressee : nil)
        guard let rule = rules.firstMatch(sender: details.sender, senderFull: details.senderFull, addressee: addressee, folders: folders)
        else { return false }
        return rule.folder.matched(in: folders).contains(from)
    }

    /// The topic folder a guess points to, spelled as on disk; `nil` unless `from` is an old folder, the guessed topic
    /// is on its area's current list, and the target isn't `from` itself (ignoring case).
    static func target(for guess: TidyGuess, from: FolderPath, topics: TopicList, folders: [String]) -> FolderPath? {
        guard guess.folder == from.path, let topic = guess.topic, topics.isOldFolder(from, folders: folders) else { return nil }
        let area = topics.isEmployerArea(from.top) ? from.prefix(2) : from.prefix(1)
        guard area.depth < from.depth,
              let listed = topics.topics(in: area)?.first(where: { $0.caseInsensitiveCompare(topic) == .orderedSame }),
              let to = area.appending(listed)?.matched(in: folders),
              to.path.caseInsensitiveCompare(from.path) != .orderedSame,
              topics.isOnList(to, folders: folders)
        else { return nil }
        return to
    }
}
