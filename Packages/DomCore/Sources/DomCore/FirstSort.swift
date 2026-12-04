import Foundation

/// Where a letter goes judging by its text alone, with no model: the first step, pure. A known number the letter
/// labels decides; a rule whose name is at the top of the letter only suggests.
public enum FirstSort: Equatable, Sendable {
    /// A known number the letter labels, and the folder of its card's section.
    case number(shown: String, slot: NumberSlot, folder: FolderPath)
    /// A rule whose name is in the head of the letter, and the rule's folder.
    case rule(SortingRule, folder: FolderPath)

    public var folder: FolderPath {
        switch self {
        case .number(_, _, let folder), .rule(_, let folder): folder
        }
    }

    /// A number the letter labels beats a rule. The company list takes no part: it never decides. A new number
    /// decides nothing here (the reader asks about it). A number whose card or folder is gone falls through to the
    /// rules. `nil` when neither fits.
    public static func find(text: String, rules: SortingRules, numbers: CardNumbers, cards: [Card], placement: FolderPlacement) -> FirstSort? {
        if case .known(let shown, let slot) = numbers.reading(text: text, companies: []),
           let card = cards.first(where: { $0.id == slot.card }),
           let folder = NumberPlacement.folder(card: card, slot: slot.slot, placement: placement) {
            return .number(shown: shown, slot: slot, folder: folder)
        }
        guard let rule = rules.firstMatch(letterHead: LetterHead.head(of: text), folders: placement.folderPaths) else { return nil }
        return .rule(rule, folder: rule.folder)
    }
}
