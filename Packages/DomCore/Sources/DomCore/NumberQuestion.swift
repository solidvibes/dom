import Foundation

/// What the question on a letter shows: "New policy 40-112-993. What is it?" The guess first and selected, then
/// sections of the letter's company that fit the number's kind, at most three rows; "Something else" lists every
/// card's fitting sections. Pure over the cards and the letter's details.
public struct NumberQuestion: Equatable, Sendable {
    public struct Option: Equatable, Sendable, Identifiable {
        public let card: CardID
        public let slot: String
        /// The section's heading: "Home contents insurance".
        public let heading: String
        /// The card it is on: "Flat Lindenstraße", "Me".
        public let cardTitle: String

        public var id: String { "\(card.hex)·\(slot)" }
        public var choice: NumberChoice { .slot(card: card, slot: slot) }
    }

    public struct Group: Equatable, Sendable, Identifiable {
        public let topFolder: String
        public let options: [Option]
        public var id: String { topFolder }
    }

    public static let maxRows = 3

    public let shown: String
    public let normalised: String
    public let kind: AccountNumberKind
    /// The guess when it is still a section on a card, else `nil`.
    public let selected: Option?
    public let rows: [Option]
    /// Every card's fitting sections, by top folder.
    public let more: [Group]

    /// "New policy 40-112-993", "New customer number 40-112-993".
    public var title: String {
        "New \(kind.label) \(shown)"
    }

    /// `nil` unless the letter is in Inbox with an open number question.
    public init?(details: DocumentDetails, cards: [Card]) {
        guard details.folder == DomFolder.inboxName, let number = details.accountNumber, number.isOpen,
              let kind = number.field.flatMap(AccountNumberKind.init(field:))
        else { return nil }
        self.kind = kind
        shown = number.shown
        normalised = number.normalised

        func option(_ card: Card, _ slot: CardSlot) -> Option {
            Option(card: card.id, slot: slot.id, heading: slot.heading, cardTitle: card.shortTitle)
        }
        func fits(_ slot: CardSlot) -> Bool { slot.section?.numberField.map(kind.fields.contains) ?? false }
        let all = cards.flatMap { card in card.slots.filter(fits).map { option(card, $0) } }

        let guess = number.guess.flatMap { guess in all.first { $0.card == guess.card && $0.slot == guess.slot } }
        selected = guess
        let companies = [KnownCompanies.match(sender: details.sender, full: details.senderFull)?.short, details.sender].compactMap(\.self)
        let sameCompany = CardNumbers(cards: cards, letters: []).sections(for: kind, companies: companies)
            .compactMap { slot in all.first { $0.card == slot.card && $0.slot == slot.slot } }
        var rows = [guess].compactMap(\.self)
        for option in sameCompany where !rows.contains(option) && rows.count < Self.maxRows { rows.append(option) }
        self.rows = rows

        var groups: [Group] = []
        for card in cards {
            let options = card.slots.filter(fits).map { option(card, $0) }
            guard !options.isEmpty else { continue }
            if let index = groups.firstIndex(where: { $0.topFolder == card.topFolder }) {
                groups[index] = Group(topFolder: card.topFolder, options: groups[index].options + options)
            } else {
                groups.append(Group(topFolder: card.topFolder, options: options))
            }
        }
        more = groups
    }
}
