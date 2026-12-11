import Foundation

/// Why letters are offered for a move.
public enum TidyReason: Hashable, Sendable {
    /// They sit in an old folder; they get its name as a label, `nil` when it can't be a label.
    case oldFolder(label: String?)
    /// The owner's To rule (named) puts them elsewhere; they get no label.
    case toRule(name: String)
    /// Their account number belongs to a section on a card (`section` its heading as written, `thing` the card's
    /// short title, none for the Me card); they get no label.
    case number(card: CardID, slot: String, section: String, thing: String?)
}

/// "Move 4 letters from Car › Kestrel to Car › Insurance": filed letters in one old folder that Dom Sorter guessed
/// belong in one topic of the same area, filed letters a To rule puts in another folder, or filed letters whose
/// account number puts them in another folder.
public struct TidySuggestion: Identifiable, Hashable, Sendable {
    public let from: FolderPath
    /// The folder they go to, spelled as on disk where it exists.
    public let to: FolderPath
    public let ids: [DocumentID]
    /// The folder isn't made yet; the move makes it.
    public let isNew: Bool
    public let reason: TidyReason

    /// The old folder's name as the label the letters get; `nil` for a rule or number card or a name that can't be a label.
    public var label: String? {
        if case .oldFolder(let label) = reason { label } else { nil }
    }

    public var id: String {
        switch reason {
        case .oldFolder: "\(from.path)\n\(to.path)"
        case .toRule: "\(from.path)\n\(to.path)\nrule"
        case .number(let card, let slot, _, _): "\(from.path)\n\(to.path)\nnumber\n\(card.hex)\n\(slot)"
        }
    }

    /// Changes when its letters or target change, so a card hidden with Not now comes back then.
    public var notNowKey: String {
        "\(id)\n\(TidyGuesses.listHash(ids.map(\.hex)))"
    }

    var isNumber: Bool {
        if case .number = reason { true } else { false }
    }
}

/// Groups Dom Sorter's guesses (`.dom/tidy.json`) into tidy-up suggestions. Reads only; moves nothing.
public enum TidyPlan {
    /// One suggestion per (from, to, reason), number cards first, then most letters first. Only Dom's filed letters
    /// whose file sits in the folder their details name; each letter is on one card. A number guess gives a number
    /// card while it still holds (`numberTarget`). Otherwise a rule guess gives a rule card while its To rule is still the first that fits and
    /// its folder doesn't hold the letter. Otherwise an old-folder guess naming a topic on the current list gives an
    /// old-folder card, unless a rule (From or To) already puts the letter where it is.
    public static func suggestions(
        library: Library, topics: TopicList, rules: SortingRules, cards: [Card], guesses: TidyGuesses
    ) -> [TidySuggestion] {
        let folders = library.folderPaths
        let placement = FolderPlacement(folderPaths: folders, topics: topics)
        let numbers = CardNumbers(cards: cards, letters: []).fingerprint
        var groups: [String: (card: TidySuggestion, ids: [DocumentID])] = [:]
        var order: [String] = []
        for item in library.items {
            guard let details = item.details, details.state == .filed, item.folder == details.folder,
                  let from = FolderPath(path: details.folder)
            else { continue }
            let suggestion: TidySuggestion
            if let (to, card, slot) = numberTarget(
                for: details, guess: guesses[number: details.id], cards: cards, placement: placement, numbers: numbers
            ) {
                suggestion = TidySuggestion(
                    from: from, to: to, ids: [], isNew: !folders.contains(to.path),
                    reason: .number(card: card.id, slot: slot, section: card.slot(slot)?.heading ?? slot, thing: NumberPlacement.thing(of: card))
                )
            } else if let (to, rule) = ruleTarget(for: details, guess: guesses[rule: details.id], rules: rules, topics: topics, folders: folders) {
                suggestion = TidySuggestion(from: from, to: to, ids: [], isNew: !folders.contains(to.path), reason: .toRule(name: rule.fromOrTo?.name ?? rule.summary))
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
            .sorted {
                ($0.isNumber ? 0 : 1, $1.ids.count, $0.from.path, $0.to.path, $0.id)
                    < ($1.isNumber ? 0 : 1, $0.ids.count, $1.from.path, $1.to.path, $1.id)
            }
    }

    /// Where a number guess moves a filed letter, with the card and section, while everything still holds: the guess
    /// is for the letter's folder and for what the cards know now (`numbers`, `CardNumbers.fingerprint`); the letter
    /// didn't say None of these and isn't linked to another section; the card and section exist; the guessed folder
    /// is still where they put it; and that folder doesn't hold the letter.
    public static func numberTarget(
        for details: DocumentDetails, guess: NumberGuess?, cards: [Card], placement: FolderPlacement, numbers: String
    ) -> (to: FolderPath, card: Card, slot: String)? {
        guard let guess, guess.folder == details.folder, guess.numbers == numbers, details.accountNumber?.ignored != true,
              details.accountNumber?.card.map({ $0 == guess.card && details.accountNumber?.slot == guess.slot }) ?? true,
              let from = FolderPath(path: details.folder),
              let card = cards.first(where: { $0.id == guess.card }), card.slot(guess.slot) != nil,
              let to = NumberPlacement.folder(card: card, slot: guess.slot, placement: placement),
              to.path.caseInsensitiveCompare(guess.to) == .orderedSame, !to.contains(from)
        else { return nil }
        return (to, card, guess.slot)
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
              rule.fromOrTo?.kind == .to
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
