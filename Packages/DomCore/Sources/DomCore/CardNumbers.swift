import CryptoKit
import Foundation

/// A section on a card that holds an account number.
public struct NumberSlot: Hashable, Sendable {
    public let card: CardID
    public let topFolder: String
    public let slot: String
    /// The section's number field.
    public let field: String

    public init(card: CardID, topFolder: String, slot: String, field: String) {
        self.card = card
        self.topFolder = topFolder
        self.slot = slot
        self.field = field
    }

    /// Whether a number of this kind may be written to the section.
    public func fits(_ kind: AccountNumberKind) -> Bool {
        kind.fields.contains(field)
    }
}

/// What a letter's labelled number means, decided from what the cards know. Pure; the reader adds the model's
/// guess and the owner's answer settles a new number.
public enum NumberReading: Equatable, Sendable {
    /// The number is on a card: no question, the letter goes where the card says.
    case known(shown: String, slot: NumberSlot)
    /// A number no card knows (or an unsettled tie). `sameCompany` are the sections of its kind whose insurer or
    /// provider is the letter's company, `guess` the section a shared customer number points at. With none of
    /// them only the reader's own guess can make Dom ask.
    case new(NewNumber)
    /// No number to go by.
    case none
}

public struct NewNumber: Equatable, Sendable {
    public let shown: String
    public let normalised: String
    public let kind: AccountNumberKind
    public let sameCompany: [NumberSlot]
    public let guess: NumberSlot?
}

/// What Dom knows: the numbers on every card's number lines, in their history and in "Letter says", and the links
/// the letters carry. Nothing is stored; it is read from the cards and the letters' details every time.
public struct CardNumbers: Sendable {
    public enum Source: Int, Sendable {
        case currentLine, pastLine, earlier
    }

    public struct Entry: Equatable, Sendable {
        public let normalised: String
        public let shown: String
        public let slot: NumberSlot
        public let source: Source
        /// The day of the letter it came from; the oldest day when the owner typed it.
        public let day: Day
        /// The section's insurer or provider on the card.
        public let company: String?
    }

    /// A section with a number field, whether or not its number line is filled.
    struct Section: Equatable, Sendable {
        let slot: NumberSlot
        let company: String?
        let isCurrent: Bool
    }

    public let entries: [Entry]
    let sections: [Section]
    let letters: [DocumentDetails]

    private static let unknownDay = Day(year: 1970, month: 1, day: 1)!

    public init(cards: [Card], letters: [DocumentDetails]) {
        self.letters = letters
        var entries: [Entry] = []
        var sections: [Section] = []
        // Current cards first, so their sections come first.
        for card in cards.filter(\.status.isCurrent) + cards.filter({ !$0.status.isCurrent }) {
            for slot in card.slots {
                guard let section = slot.section, let fieldID = section.numberField else { continue }
                let numberSlot = NumberSlot(card: card.id, topFolder: card.topFolder, slot: slot.id, field: fieldID)
                let company = section.keyField.flatMap { slot.field($0)?.text }
                sections.append(Section(slot: numberSlot, company: company, isCurrent: card.status.isCurrent))
                func add(_ text: String?, _ source: Source, _ day: Day?) {
                    guard let text, case let normalised = AccountNumbers.normalised(text), !normalised.isEmpty else { return }
                    entries.append(Entry(
                        normalised: normalised, shown: text, slot: numberSlot, source: source, day: day ?? Self.unknownDay, company: company
                    ))
                }
                if let line = slot.field(fieldID) {
                    add(line.text, card.status.isCurrent ? .currentLine : .pastLine, line.source?.letter?.day)
                }
                for past in slot.sources?.history ?? [] {
                    add(past.fields[fieldID], .earlier, past.letter?.day)
                }
                if let says = slot.sources?.letterSays[fieldID] {
                    add(says.value, .earlier, says.letter.day)
                }
            }
        }
        self.entries = entries
        self.sections = sections
    }

    public func isKnown(_ normalised: String) -> Bool {
        entries.contains { $0.normalised == normalised }
    }

    // MARK: Linking

    /// The slot the counted entries point at. A line of a current card beats a line of a past card, which beats
    /// history and "Letter says"; then the newest source day. Two slots still tied go to the slot the newest letter
    /// with one of those numbers was linked to; with no such letter there is no link.
    func link(_ candidates: [Entry]) -> NumberSlot? {
        guard let best = candidates.min(by: { ($0.source.rawValue, $1.day) < ($1.source.rawValue, $0.day) }) else { return nil }
        let top = candidates.filter { $0.source == best.source && $0.day == best.day }
        let slots = sections.map(\.slot).filter { slot in top.contains { $0.slot == slot } }
        if slots.count == 1 { return slots[0] }
        let numbers = Set(top.map(\.normalised))
        let linked = letters
            .filter { details in
                guard let number = details.accountNumber, numbers.contains(number.normalised) else { return false }
                return slots.contains { $0.card == number.card && $0.slot == number.slot }
            }
            .max { CardLetter(details: $0) < CardLetter(details: $1) }
        return slots.first { $0.card == linked?.accountNumber?.card && $0.slot == linked?.accountNumber?.slot }
    }

    /// "None of these" is remembered through the letters: a letter with this number said none, and no letter with
    /// it was linked since.
    public func isIgnored(_ normalised: String) -> Bool {
        let with = letters.filter { $0.accountNumber?.normalised == normalised }
        guard let ignored = with.filter({ $0.accountNumber?.ignored == true }).map({ CardLetter(details: $0) }).max() else { return false }
        return !with.contains { $0.accountNumber?.card != nil && CardLetter(details: $0) > ignored }
    }

    /// A hash of everything known, so Tidy up looks again only when the cards' numbers changed. Holds no number.
    public var fingerprint: String {
        let lines = entries.map { "\($0.normalised)|\($0.slot.card.hex)|\($0.slot.slot)|\($0.source.rawValue)|\($0.day)|\($0.company ?? "")" }.sorted()
        return SHA256.hash(data: Data(lines.joined(separator: "\n").utf8)).map { String(format: "%02x", $0) }.joined()
    }

    // MARK: Which number a letter gets

    /// The sections of this kind on any card whose insurer or provider is the letter's company, current cards first.
    public func sections(for kind: AccountNumberKind, companies: [String]) -> [NumberSlot] {
        sections.filter { $0.slot.fits(kind) && Self.same($0.company, companies) }.map(\.slot)
    }

    private static func same(_ company: String?, _ companies: [String]) -> Bool {
        guard let company, !Card.normalised(company).isEmpty else { return false }
        return companies.contains { !Card.normalised($0).isEmpty && CardFiller.sameProvider(company, $0) }
    }

    /// Which number a letter's text gives. A known number counts only when the letter labels it, or its company
    /// (`companies`: the known company's short name, the sender) is the section's insurer or provider; a bank
    /// statement that lists a policy number counts for nothing.
    public func reading(text: String, companies: [String]) -> NumberReading {
        let found = AccountNumbers.find(in: text)
        let labelled = Set(found.map(\.normalised))
        let present = Set(AccountNumbers.matches(Array(Set(entries.map(\.normalised))), in: text))
        let counted = entries.filter { present.contains($0.normalised) && (labelled.contains($0.normalised) || Self.same($0.company, companies)) }
        let asking = { (number: AccountNumbers.Found, guess: NumberSlot?) -> NewNumber in
            let tied = Set(counted.filter { $0.normalised == number.normalised }.map(\.slot))
            let ofCompany = Set(sections(for: number.kind, companies: companies))
            let sameCompany = sections.map(\.slot).filter { $0.fits(number.kind) && (tied.contains($0) || ofCompany.contains($0)) }
            return NewNumber(shown: number.shown, normalised: number.normalised, kind: number.kind, sameCompany: sameCompany, guess: guess)
        }

        if let slot = link(counted) {
            // One customer number for every contract doesn't hide a new, more specific number on the same letter,
            // when that number can be asked about: the customer-number section takes it, or the company has a section
            // of its kind. Otherwise the customer number's link stands.
            if slot.field == "customerNumber",
               let new = found.first(where: { $0.kind.isSpecific && !isKnown($0.normalised) && !isIgnored($0.normalised) }) {
                let asked = asking(new, slot.fits(new.kind) ? slot : nil)
                if asked.guess != nil || !asked.sameCompany.isEmpty { return .new(asked) }
            }
            let mine = counted.filter { $0.slot == slot }
            let shown = found.first { number in mine.contains { $0.normalised == number.normalised } }?.shown ?? mine[0].shown
            return .known(shown: shown, slot: slot)
        }
        let asked = found.filter { !isIgnored($0.normalised) }.map { asking($0, nil) }
        return (asked.first { !$0.sameCompany.isEmpty } ?? asked.first).map(NumberReading.new) ?? .none
    }
}
