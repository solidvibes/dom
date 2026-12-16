import Foundation

/// The rules Dom proposes from one letter for one folder, pure, each a one-condition door on that folder: up to 2
/// numbers the letter labels, who it is for (only someone else), who it is from, then up to 3 telling words.
public enum RulesFromLetter {
    public enum Blocked: Equatable, Sendable {
        /// A door on this folder already has these conditions.
        case alreadyHere
        /// The number already has a door on this other folder.
        case elsewhere(FolderPath)
    }

    public struct Proposal: Equatable, Sendable, Identifiable {
        public let rule: SortingRule
        /// `nil` when it can be ticked.
        public let blocked: Blocked?

        public var id: String { rule.id }
    }

    static let maxNumbers = 2
    static let maxWords = 3
    static let minWordLength = 5
    static let minOtherLetters = 2

    /// `filed`: every filed letter with its folder and its folded word tokens (`SortingRule.words`), built from a copy of
    /// the search index. `doors`: the owner's and the card doors.
    public static func proposals(
        details: DocumentDetails, text: String, folder: FolderPath, filed: [(id: DocumentID, folder: String, tokens: Set<String>)],
        doors: [SortingRule], items: [LibraryItem], cards: [Card]
    ) -> [Proposal] {
        let numbers = RuleDraft.numbers(in: text, linked: details.accountNumber?.shown).prefix(maxNumbers)
            .map { SortingRule.Conditions(number: $0.shown) }
        let addressee = details.addressee.flatMap { name in
            FolderPlacement.isSomeoneElse(name, items: items, cards: cards) ? SortingRule.Conditions(addressee: name) : nil
        }
        let sender = details.sender.map { SortingRule.Conditions(sender: $0) }
        let words = tellingWords(details: details, text: text, folder: folder, filed: filed).map { SortingRule.Conditions(words: $0) }
        let conditions = numbers + [addressee, sender].compactMap(\.self) + words
        return conditions.filter(\.isValid).map { when in
            let rule = SortingRule(folder: folder, when: when)
            return Proposal(rule: rule, blocked: blocked(rule, doors: doors))
        }
    }

    private static func blocked(_ rule: SortingRule, doors: [SortingRule]) -> Blocked? {
        let here = { (door: SortingRule) in door.folder.path.caseInsensitiveCompare(rule.folder.path) == .orderedSame }
        if doors.contains(where: { here($0) && SortingRule.words($0.when.sentence) == SortingRule.words(rule.when.sentence) }) {
            return .alreadyHere
        }
        guard let number = rule.when.number,
              let door = doors.first(where: { here($0) && $0.when.number == number }) ?? doors.first(where: { $0.when.number == number })
        else { return nil }
        return here(door) ? .alreadyHere : .elsewhere(door.folder)
    }

    /// A letter's folded word tokens, for `filed`.
    public static func tokens(_ text: String) -> Set<String> {
        Set(SortingRule.words(text))
    }

    /// Folded tokens of 5 or more letters, no digits, not the sender's or addressee's, in this letter and in at least 2
    /// other filed letters, every one of which sits in `folder` or below it. Most letters first, then first in the text;
    /// in the letter's own spelling.
    static func tellingWords(
        details: DocumentDetails, text: String, folder: FolderPath, filed: [(id: DocumentID, folder: String, tokens: Set<String>)]
    ) -> [String] {
        let names = Set([details.sender, details.addressee].compactMap(\.self).flatMap(SortingRule.words))
        let others = filed.filter { $0.id != details.id }
        var seen: Set<String> = []
        var candidates: [(shown: String, count: Int)] = []
        for shown in text.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init) {
            guard let token = SortingRule.words(shown).first, seen.insert(token).inserted,
                  token.count >= minWordLength, !token.contains(where: \.isNumber), !names.contains(token)
            else { continue }
            let having = others.filter { $0.tokens.contains(token) }
            guard having.count >= minOtherLetters,
                  having.allSatisfy({ FolderPath(path: $0.folder).map(folder.contains) ?? false })
            else { continue }
            candidates.append((shown, having.count))
        }
        return candidates.enumerated()
            .sorted { ($0.element.count, $1.offset) > ($1.element.count, $0.offset) }
            .prefix(maxWords)
            .map(\.element.shown)
    }
}
