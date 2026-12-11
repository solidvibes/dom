import Foundation

/// Known card numbers as doors on their folders, derived from the cards every time and never stored: the card stays the
/// memory of numbers. One door per card section that knows a number; it fits when the letter's labelled number links
/// to that section (`CardNumbers.reading`), so editing it means editing the card.
public enum CardDoors {
    public static func doors(numbers: CardNumbers, cards: [Card], placement: FolderPlacement) -> [SortingRule] {
        var seen: Set<NumberSlot> = []
        return numbers.entries.compactMap { entry -> SortingRule? in
            guard seen.insert(entry.slot).inserted,
                  let card = cards.first(where: { $0.id == entry.slot.card }),
                  let folder = NumberPlacement.folder(card: card, slot: entry.slot.slot, placement: placement)
            else { return nil }
            return SortingRule(
                id: "card:\(entry.slot.card.hex):\(entry.slot.slot)", folder: folder, when: SortingRule.Conditions(number: entry.normalised),
                source: .card(entry.slot.card, slot: entry.slot.slot)
            )
        }
    }

    /// Per card door: card, section, folder and number, all from the cards. Hashed by `SortingRules.fingerprint`; no
    /// letter's link takes part.
    static func fingerprintLines(_ doors: [SortingRule]) -> [String] {
        doors.compactMap { door -> String? in
            guard case .card(let card, let slot) = door.source else { return nil }
            return ["card", card.hex, slot, door.folder.path, door.when.number ?? ""].joined(separator: "\t")
        }
        .sorted()
    }
}
