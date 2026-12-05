import Foundation

/// One thing Dom knows about the owner, read from a card section: an ID paper, an address, a car, a home, an
/// insurance. Values stay on the card; this is only a view of them.
public struct ProfileEntry: Identifiable, Equatable, Sendable {
    public enum Kind: String, CaseIterable, Sendable {
        case idPaper, address, car, home, insurance

        /// The group's name on the Me page and in search.
        public var groupName: String {
            switch self {
            case .idPaper: "ID papers"
            case .address: "Where you live"
            case .car: "Cars"
            case .home: "Homes"
            case .insurance: "Insurance"
            }
        }
    }

    /// "<card hex>/<slot id>"; changes when the section's heading (its instance) changes.
    public let id: String
    public let kind: Kind
    /// "ID card", "Lindenstr. 12, 10115 Berlin", "VW Golf", "Health insurance".
    public let title: String
    /// The section's set fields: Number and Expires on, Moved in (and out), Plate, Insurer and its number.
    public let fields: [CardField]
    /// The newest letter behind the shown values, the owner, or not known yet.
    public let source: CardsHome.Source
    /// Every letter behind the section, now and in history, newest first.
    public let letters: [DocumentID]
    public let card: CardID
    /// Opens with `Route.card(card, slot: slot)`.
    public let slot: String
    /// `false` for an earlier address, a sold car, a moved-out home.
    public let isCurrent: Bool
    /// What search matches: the kind's words, then the title and the field texts.
    public let terms: [String]
}

/// What the cards know about the owner, worked out on every refresh and never stored. Only current person cards titled
/// "Me" count as the owner; cars and homes are every car and home card.
public struct Profile: Equatable, Sendable {
    public let name: String?
    /// Every other name on the Me cards, now and in history, each once.
    public let otherNames: [String]
    /// ID papers, addresses (newest first), cars, homes (current first), insurance.
    public let entries: [ProfileEntry]
    /// Every name the owner goes by: the Me cards' names, then the addressees of letters he said are his.
    public let names: [String]

    static let personFolders = ["Other", "Health", "Bank & Tax"]
    static let idPapers = ["passport", "idCard", "drivingLicence"]
    static let insurances = ["health", "extraHealth", "liability", "legal"]

    public init(cards: [Card], items: [LibraryItem] = [], today: Day) {
        self.init(cards: cards, letters: items.compactMap(\.details), today: today)
    }

    /// `letters`: every letter's details, for the addressees the owner said are his.
    public init(cards: [Card], letters: [DocumentDetails], today: Day) {
        let rank = { (card: Card) in Self.personFolders.firstIndex(of: card.topFolder) ?? Self.personFolders.count }
        let me = cards
            .filter { $0.kind == .person && $0.title == CardKind.meTitle && $0.status.isCurrent }
            .sorted { (rank($0), $0.path) < (rank($1), $1.path) }

        let current = me.compactMap { $0.slot("person")?.field("name")?.text }
        name = current.first
        var others: [String] = []
        for card in me {
            let history = (card.slot("person")?.sources?.history ?? []).reversed().compactMap { $0.fields["name"] }
            for text in [card.slot("person")?.field("name")?.text].compactMap(\.self) + history {
                let trimmed = text.trimmingCharacters(in: .whitespaces)
                guard !trimmed.isEmpty, !([name].compactMap(\.self) + others).contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame })
                else { continue }
                others.append(trimmed)
            }
        }
        otherNames = others
        var names = [name].compactMap(\.self) + others
        for addressee in letters.filter({ $0.forYou == .yes }).compactMap(\.addressee) {
            let trimmed = addressee.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, !names.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) else { continue }
            names.append(trimmed)
        }
        self.names = names

        let papers = me.flatMap { card in
            card.slots.filter { Self.idPapers.contains($0.section?.key ?? "") }.map { slot in
                Self.entry(.idPaper, card: card, slot: slot, today: today, title: slot.heading, fields: Self.summary(slot), isCurrent: true)
            }
        }
        let insurance = me.flatMap { card in
            card.slots.filter { slot in Self.insurances.contains(slot.section?.key ?? "") && slot.fields.contains { $0.text != nil } }
                .map { slot in
                    let keys = ["insurer", slot.section?.numberField].compactMap(\.self)
                    let fields = keys.compactMap { slot.field($0) }.filter { $0.text != nil }
                    return Self.entry(.insurance, card: card, slot: slot, today: today, title: slot.heading, fields: fields, isCurrent: true)
                }
        }
        let byTitle = { (a: Card, b: Card) in
            a.status.isCurrent != b.status.isCurrent ? a.status.isCurrent : a.title.localizedStandardCompare(b.title) == .orderedAscending
        }
        let things = { (kind: CardKind, entryKind: ProfileEntry.Kind) in
            cards.filter { $0.kind == kind }.sorted(by: byTitle).compactMap { card -> ProfileEntry? in
                guard let slot = card.slots.first(where: { $0.section?.key == kind.identitySection }) ?? card.slots.first else { return nil }
                let title = card.shortTitle
                let fields = Self.summary(slot).filter { $0.text != title }
                return Self.entry(entryKind, card: card, slot: slot, today: today, title: title, fields: fields, isCurrent: card.status.isCurrent)
            }
        }
        entries = papers + Self.addresses(me.first { $0.topFolder == "Other" }, today: today) + things(.car, .car) + things(.home, .home) + insurance
    }

    /// Other's Me card's Address sections, newest move-in first. Now is the newest without a move-out.
    private static func addresses(_ card: Card?, today: Day) -> [ProfileEntry] {
        guard let card else { return [] }
        let movedIn = { (slot: CardSlot) -> Day? in
            if case .day(let day)? = slot.field("movedIn")?.value { return day }
            return nil
        }
        let slots = card.slots
            .filter { $0.section?.key == "address" && ($0.field("address")?.text ?? $0.file.instance) != nil }
            .enumerated()
            .sorted { a, b in
                let (left, right) = (movedIn(a.element), movedIn(b.element))
                if left != right { return (left ?? .init(year: 1, month: 1, day: 1)!) > (right ?? .init(year: 1, month: 1, day: 1)!) }
                return a.offset < b.offset
            }
            .map(\.element)
        let now = slots.first { $0.field("movedOut")?.text == nil }?.id
        return slots.map { slot in
            let fields = ["movedIn", "movedOut"].compactMap { slot.field($0) }.filter { $0.text != nil }
            let title = slot.field("address")?.text ?? slot.file.instance!
            return entry(.address, card: card, slot: slot, today: today, title: title, fields: fields, isCurrent: slot.id == now)
        }
    }

    private static func summary(_ slot: CardSlot) -> [CardField] {
        (slot.section?.summary ?? []).compactMap { slot.field($0) }.filter { $0.text != nil }
    }

    private static func entry(
        _ kind: ProfileEntry.Kind, card: Card, slot: CardSlot, today: Day, title: String, fields: [CardField], isCurrent: Bool
    ) -> ProfileEntry {
        let behind = (slot.sources?.fields.values.compactMap(\.letter) ?? []) + (slot.sources?.history.compactMap(\.letter) ?? [])
        var letters: [DocumentID] = []
        for letter in behind.sorted(by: >) where !letters.contains(letter.id) { letters.append(letter.id) }
        return ProfileEntry(
            id: "\(card.id.hex)/\(slot.id)", kind: kind, title: title, fields: fields,
            source: CardsHome.row(slot, card: card, today: today).source, letters: letters, card: card.id, slot: slot.id,
            isCurrent: isCurrent, terms: kindWords(kind, section: slot.section?.key) + [title] + fields.compactMap(\.text)
        )
    }

    /// Fixed matching keys, English and German; a section's heading counts as one too.
    static func kindWords(_ kind: ProfileEntry.Kind, section: String?) -> [String] {
        switch kind {
        case .idPaper:
            let own: [String] = switch section {
            case "passport": ["passport", "Reisepass"]
            case "idCard": ["ID card", "identity card", "Personalausweis", "Ausweis"]
            case "drivingLicence": ["driving licence", "driver's license", "Führerschein"]
            default: []
            }
            return ["ID", "papers"] + own
        case .address: return ["address", "Adresse", "Meldebescheinigung", "Anmeldung", "lived", "Wohnung"]
        case .car: return ["car", "Auto"]
        case .home: return ["home", "flat", "apartment", "Wohnung"]
        case .insurance: return ["insurance", "Versicherung"]
        }
    }

    /// Every query word is a whole word of the kind's words (or an ID paper's or insurance's heading), or, from three
    /// characters on, the start of a word in the title or a field; case, accents and ß don't matter.
    public func entries(matching query: String) -> [ProfileEntry] {
        let words = Self.words(query)
        guard !words.isEmpty else { return [] }
        return entries.filter { entry in
            let isHeading = entry.kind == .idPaper || entry.kind == .insurance
            let section = entry.slot.components(separatedBy: "·")[0]
            let kind = Set((Self.kindWords(entry.kind, section: section) + (isHeading ? [entry.title] : [])).flatMap(Self.words))
            let text = ((isHeading ? [] : [entry.title]) + entry.fields.compactMap(\.text)).flatMap(Self.words)
            return words.allSatisfy { word in
                kind.contains(word) || word.count >= 3 && text.contains { $0.hasPrefix(word) }
            }
        }
    }

    /// A group's entries: all of them with no words, else the ones `entries(matching:)` finds.
    public func entries(of kind: ProfileEntry.Kind, matching query: String) -> [ProfileEntry] {
        let ofKind = entries.filter { $0.kind == kind }
        guard !Self.words(query).isEmpty else { return ofKind }
        let found = Set(entries(matching: query).map(\.id))
        return ofKind.filter { found.contains($0.id) }
    }

    static func words(_ text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .replacingOccurrences(of: "ß", with: "ss")
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
    }
}
