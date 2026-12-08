import Foundation

/// Where a letter goes judging by its text alone, with no model: the first step, pure. The doors are walked in guess
/// mode (`DoorWalk`): a known number the letter labels is a door on its card's folder, and a rule whose name is at the
/// top of the letter counts as fitting.
public enum FirstSort: Equatable, Sendable {
    /// The walk passed a known number's card door: the number the letter labels and where the walk got to.
    case number(shown: String, slot: NumberSlot, folder: FolderPath)
    /// The walk passed the owner's doors only: the last one passed and where the walk got to.
    case rule(SortingRule, folder: FolderPath)

    public var folder: FolderPath {
        switch self {
        case .number(_, _, let folder), .rule(_, let folder): folder
        }
    }

    /// The company list takes no part: it never decides. A new number decides nothing here (the reader asks about it).
    /// A number whose card or folder is gone is no door. `nil` when no door fits.
    public static func find(text: String, rules: SortingRules, numbers: CardNumbers, cards: [Card], placement: FolderPlacement) -> FirstSort? {
        var known: (shown: String, slot: NumberSlot)?
        if case .known(let shown, let slot) = numbers.reading(text: text, companies: []) { known = (shown, slot) }
        let cardDoors = CardDoors.doors(numbers: numbers, cards: cards, placement: placement)
        let path = DoorWalk(rules: rules, cardDoors: cardDoors, folders: placement.folderPaths)
            .walk(text: text, number: known?.slot, mode: .guess)
        guard let folder = path.folder, let last = path.doors.last else { return nil }
        if let known, path.cardDoor != nil { return .number(shown: known.shown, slot: known.slot, folder: folder) }
        return .rule(last, folder: folder)
    }
}
