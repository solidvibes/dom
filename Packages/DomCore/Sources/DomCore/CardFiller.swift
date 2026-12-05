import Foundation

/// What one letter says for a card: one section's values and the thing's identity.
public struct CardReading: Equatable, Sendable {
    public var letter: CardLetter
    /// The slot picked on the card, or a repeatable section's key (its identity then picks the instance).
    public var slot: String
    /// Field ID → text as written on a card, already checked by `FactRules`.
    public var values: [String: String]
    /// The kind's identity fields (car: make and model, plate, VIN) → text.
    public var identity: [String: String]

    public init(letter: CardLetter, slot: String, values: [String: String], identity: [String: String] = [:]) {
        self.letter = letter
        self.slot = slot
        self.values = values
        self.identity = identity
    }
}

/// The reader's pick of a card for a letter.
public enum CardPick: Equatable, Sendable {
    case card(CardID)
    case new
    case none
}

/// Which card a letter fills, after the deterministic identity check.
public enum CardDecision: Equatable, Sendable {
    case fill(CardID)
    /// A folder's first card, made without asking: "Me" in a person folder, the rule's name in a company folder.
    case makeFirst(String)
    case ask(CardQuestion)
    case nothing
}

/// "New car: BMW 320d · B-CD 567?", saved on the letter until the owner answers or a card comes to match it.
public struct CardQuestion: Codable, Equatable, Sendable {
    public var kind: CardKind
    public var title: String
    public var slot: String
    public var identity: [String: String]
    public var values: [String: String]
    /// The card the reader picked, when it picked one whose identity differs.
    public var picked: CardID?

    public init(kind: CardKind, title: String, slot: String, identity: [String: String], values: [String: String], picked: CardID? = nil) {
        self.kind = kind
        self.title = title
        self.slot = slot
        self.identity = identity
        self.values = values
        self.picked = picked
    }

    enum CodingKeys: String, CodingKey, CaseIterable {
        case kind, title, slot, identity, values, picked
    }

    /// Letters with the same normalised identity show as one question.
    public var group: String {
        let identity = kind.identityKeys.lazy.compactMap { key in self.identity[key].map { Card.identityText($0, key: key) } }.first { !$0.isEmpty }
        return "\(kind.rawValue)·\(identity ?? Card.normalised(title))"
    }

    /// The reading to fill once the owner answered (Add, or It's the …).
    public func reading(for letter: CardLetter) -> CardReading {
        CardReading(letter: letter, slot: slot, values: values, identity: identity)
    }
}

/// The fill rules, pure: which value a card keeps, which goes to history, which the owner sees as "Letter says".
/// A value Dom never wrote to that field is the owner's and is never written.
public enum CardFiller {
    // MARK: Which card

    /// Identity values are compared normalised before anything is asked; a match never asks. A company folder's first
    /// card is titled `companyTitle`, the To rule's name.
    public static func decide(pick: CardPick, reading: CardReading, kind: CardKind?, cards: [Card], companyTitle: String? = nil) -> CardDecision {
        if pick == .none { return .nothing }
        if let kind, let match = match(reading.identity, kind: kind, cards: cards) { return .fill(match.id) }
        if case .card(let id) = pick, let card = cards.first(where: { $0.id == id }), !differs(card, reading.identity) {
            return .fill(id)
        }
        if cards.isEmpty {
            if kind == .person { return .makeFirst(CardKind.meTitle) }
            if kind == .company, let companyTitle { return .makeFirst(companyTitle) }
        }
        if let kind, kind.identityKeys.contains(where: { reading.identity[$0].map(Card.normalised)?.isEmpty == false }),
           let title = kind.title(from: reading.identity) {
            var picked: CardID?
            if case .card(let id) = pick { picked = id }
            return .ask(CardQuestion(kind: kind, title: title, slot: reading.slot, identity: reading.identity, values: reading.values, picked: picked))
        }
        let current = cards.filter(\.status.isCurrent)
        if pick == .new, current.count == 1 { return .fill(current[0].id) }
        return .nothing
    }

    /// The card a waiting question now matches (made by another answer or by hand); it is applied there.
    public static func card(matching question: CardQuestion, in cards: [Card]) -> Card? {
        match(question.identity, kind: question.kind, cards: cards)
    }

    /// Current cards first. Per identity key in order (plate, then VIN), the first set on both decides.
    static func match(_ identity: [String: String], kind: CardKind, cards: [Card]) -> Card? {
        let ordered = cards.filter(\.status.isCurrent) + cards.filter { !$0.status.isCurrent }
        return ordered.first { card in
            for key in kind.identityKeys {
                guard let mine = card.identity(key), let theirs = identity[key].map({ Card.identityText($0, key: key) }), !theirs.isEmpty else { continue }
                return mine == theirs
            }
            return false
        }
    }

    static func differs(_ card: Card, _ identity: [String: String]) -> Bool {
        guard let kind = card.kind else { return false }
        for key in kind.identityKeys {
            guard let mine = card.identity(key), let theirs = identity[key].map({ Card.identityText($0, key: key) }), !theirs.isEmpty else { continue }
            return mine != theirs
        }
        return false
    }

    // MARK: Filling

    /// Fills the identity section and the picked section from one letter. A section no longer on the card keeps
    /// the letter's values in its history only.
    public static func fill(_ card: Card, with reading: CardReading, now: Date) -> Card {
        var card = card
        if let kind = card.kind, !reading.identity.isEmpty,
           let section = kind.identitySection, let slot = card.slots.first(where: { $0.section?.key == section }) {
            fillSlot(&card, at: slot.file.line, values: reading.identity, letter: reading.letter, now: now)
        }
        if let line = sectionLine(for: reading, in: &card) {
            addNewLines(&card, at: line, values: reading.values)
            fillSlot(&card, at: line, values: reading.values, letter: reading.letter, now: now)
        } else if !reading.values.isEmpty {
            var slot = card.sources.slots[reading.slot] ?? CardSources.Slot(updated: now)
            addHistory(&slot, reading.letter, reading.values)
            slot.updated = now
            card.sources.slots[reading.slot] = slot
        }
        return card
    }

    /// Writes a history entry's values back as Dom's (with that entry's letter); the current values go to history.
    public static func useHistory(_ card: Card, slot id: String, entry index: Int, now: Date) -> Card {
        var card = card
        guard let slot = card.slot(id), var sources = card.sources.slots[id], sources.history.indices.contains(index) else { return card }
        let entry = sources.history.remove(at: index)
        var displaced: [CardLetter?: [String: String]] = [:]
        var notOnCard: [String: String] = [:]
        for (fieldID, text) in entry.fields {
            guard let field = slot.field(fieldID) else {
                notOnCard[fieldID] = text
                continue
            }
            if let current = field.text {
                guard !CardField.same(current, text, type: field.type) else { continue }
                displaced[field.origin == .owner ? nil : sources.fields[fieldID]?.letter, default: [:]][fieldID] = current
            }
            if entry.letter == nil {
                // A value the owner typed comes back as his, so no letter writes over it.
                card.file.setValue(text, atLine: field.line)
            } else {
                write(text, to: field, letter: entry.letter, in: &card, sources: &sources)
            }
        }
        addHistory(&sources, entry.letter, notOnCard)
        for (letter, fields) in displaced { addHistory(&sources, letter, fields) }
        sources.updated = now
        card.sources.slots[id] = sources
        return card
    }

    /// Writes what the newest letter says over a value the owner typed; the owner's value goes to history.
    public static func useLetterValue(_ card: Card, slot id: String, field fieldID: String, now: Date) -> Card {
        var card = card
        guard let field = card.slot(id)?.field(fieldID), var sources = card.sources.slots[id],
              let says = sources.letterSays.removeValue(forKey: fieldID)
        else { return card }
        if let current = field.text { addHistory(&sources, nil, [fieldID: current]) }
        write(says.value, to: field, letter: says.letter, in: &card, sources: &sources)
        sources.updated = now
        card.sources.slots[id] = sources
        return card
    }

    /// The section a reading fills. A repeatable section is picked by its identity (IBAN, what): the instance with
    /// that identity, else one with none yet, else a new instance at the end of the card. A starter section the card
    /// lacks is added at its end, unless the owner removed it; a removed instance is never added again.
    private static func sectionLine(for reading: CardReading, in card: inout Card) -> Int? {
        let key = reading.slot.components(separatedBy: "·")[0]
        guard !reading.slot.hasPrefix("own·"), let section = CardSections.section(key), let instanceField = section.instanceField else {
            if let slot = card.slot(reading.slot) { return slot.file.line }
            guard !reading.values.isEmpty, let section = card.missingStarterSections.first(where: { $0.key == reading.slot }) else { return nil }
            card.file.addSection(section.name, labels: section.fields.map(\.label))
            return card.file.sections.last?.line
        }
        // An instance named for another bank is never filled with this one's values.
        let keyValue = section.keyField.flatMap { reading.values[$0] }
        let fits = { (slot: CardSlot) -> Bool in
            guard let keyField = section.keyField, let keyValue, let current = slot.field(keyField)?.text else { return true }
            return sameProvider(keyValue, current)
        }
        let instances = card.slots.filter { $0.section?.key == key }
        let identity = reading.values[instanceField].map(Card.normalised) ?? ""
        let unnamed = instances.first { $0.field(instanceField)?.text == nil && fits($0) }
        if identity.isEmpty {
            let fitting = instances.filter(fits)
            return (instances.first { $0.id == reading.slot } ?? unnamed ?? (fitting.count == 1 ? fitting[0] : nil))?.file.line
        }
        if let match = instances.first(where: { $0.field(instanceField)?.text.map(Card.normalised) == identity }) ?? unnamed {
            return match.file.line
        }
        guard card.sources.slots["\(key)·\(identity)"].map(\.wasTakenOff) != true, !instances.isEmpty || !card.isRemoved(key) else { return nil }
        let name = reading.values[section.keyField ?? instanceField] ?? reading.values[instanceField]!
        card.file.addSection("\(section.name)\(CardFile.instanceSeparator)\(name)", labels: section.fields.map(\.label))
        return card.file.sections.last?.line
    }

    /// A line for a field new to the catalogue that the answer fills, as Dom's own; never one the owner deleted or
    /// renamed (Dom wrote it before).
    private static func addNewLines(_ card: inout Card, at line: Int, values: [String: String]) {
        guard let slot = card.slots.first(where: { $0.file.line == line }) else { return }
        for field in slot.missingNewFields where values[field.key] != nil {
            card.file.addField(field.label, value: "", toSectionAt: line)
        }
    }

    private static func fillSlot(_ card: inout Card, at line: Int, values: [String: String], letter: CardLetter, now: Date) {
        guard let slot = card.slots.first(where: { $0.file.line == line }) else { return }
        var sources = card.sources.slots[slot.id] ?? CardSources.Slot(updated: now)
        let before = sources
        let textBefore = card.file.text

        if let keyField = slot.section?.keyField, let newKey = values[keyField], let current = slot.field(keyField),
           let currentKey = current.text, current.origin != .owner, !sameProvider(newKey, currentKey) {
            if let currentLetter = sources.fields[keyField]?.letter, letter < currentLetter, letter.id != currentLetter.id {
                // An older letter from the provider before: only history.
                addHistory(&sources, letter, values.filter { slot.field($0.key) != nil })
                save(&card, slot: slot, sources: sources, changed: sources != before, now: now)
                return
            }
            // A newer letter from another provider: the old contract's other values go to history.
            var moved: [CardLetter?: [String: String]] = [:]
            for field in slot.fields where values[field.id] == nil && field.origin != .owner {
                guard let text = field.text else { continue }
                moved[sources.fields[field.id]?.letter, default: [:]][field.id] = text
                card.file.setValue("", atLine: field.line)
                sources.fields[field.id]?.letter = nil
            }
            for (letter, fields) in moved { addHistory(&sources, letter, fields) }
        }

        // A plate or address counts as the same however it is spelled.
        let identityKeys = card.kind.map { Set($0.identityKeys) } ?? []
        let same = { (new: String, field: CardField) in
            identityKeys.contains(field.id)
                ? Card.identityText(new, key: field.id) == Card.identityText(field.text!, key: field.id)
                : CardField.same(new, field.text!, type: field.type)
        }
        for field in slot.fields {
            guard let new = values[field.id] else { continue }
            switch field.origin {
            case .empty:
                write(new, to: field, letter: letter, in: &card, sources: &sources)
            case .owner:
                let newest = sources.letterSays[field.id].map { $0.letter <= letter } ?? true
                if newest {
                    sources.letterSays[field.id] = same(new, field)
                        ? nil : CardSources.LetterSays(value: new, letter: letter)
                }
            case .letter(let from):
                let isSame = same(new, field)
                if from?.id == letter.id {
                    if !isSame { write(new, to: field, letter: letter, in: &card, sources: &sources) }
                } else if from == nil || from! < letter {
                    if isSame {
                        sources.fields[field.id]?.letter = letter
                    } else {
                        addHistory(&sources, from, [field.id: field.text!])
                        write(new, to: field, letter: letter, in: &card, sources: &sources)
                    }
                } else if !isSame {
                    addHistory(&sources, letter, [field.id: new])
                }
            }
        }
        save(&card, slot: slot, sources: sources, changed: sources != before || card.file.text != textBefore, now: now)
    }

    /// Records the slot under its ID as it reads after the write (a repeatable one is named by its new identity).
    private static func save(_ card: inout Card, slot: CardSlot, sources: CardSources.Slot, changed: Bool, now: Date) {
        guard changed else { return }
        var sources = sources
        sources.updated = now
        let id = card.slots.first { $0.file.line == slot.file.line }?.id ?? slot.id
        if id != slot.id { card.sources.slots[slot.id] = nil }
        card.sources.slots[id] = sources
    }

    private static func write(_ text: String, to field: CardField, letter: CardLetter?, in card: inout Card, sources: inout CardSources.Slot) {
        card.file.setValue(text, atLine: field.line)
        var source = sources.fields[field.id] ?? CardSources.FieldSource()
        source.record(text)
        source.letter = letter
        sources.fields[field.id] = source
        if let letter, let index = sources.history.firstIndex(where: { $0.letter?.id == letter.id }) {
            sources.history[index].fields[field.id] = nil
            if sources.history[index].fields.isEmpty { sources.history.remove(at: index) }
        }
    }

    /// One entry per letter: a letter's values join its entry (Read again replaces its own earlier ones).
    static func addHistory(_ slot: inout CardSources.Slot, _ letter: CardLetter?, _ fields: [String: String]) {
        guard !fields.isEmpty else { return }
        if let letter, let index = slot.history.firstIndex(where: { $0.letter?.id == letter.id }) {
            slot.history[index].fields.merge(fields) { _, new in new }
        } else {
            slot.history.append(CardSources.HistoryEntry(letter: letter, fields: fields))
        }
        slot.sortHistory()
    }

    /// The same insurer or provider however a letter spells it: `VHV` and `VHV Allgemeine Versicherung AG`.
    static func sameProvider(_ lhs: String, _ rhs: String) -> Bool {
        let left = Card.normalised(lhs)
        let right = Card.normalised(rhs)
        if left == right { return true }
        let (short, long) = left.count < right.count ? (left, right) : (right, left)
        if short.count >= 3, long.hasPrefix(short) { return true }
        let firstWord = { (text: String) in Card.normalised(text.split { $0.isWhitespace || $0 == "-" }.first.map(String.init) ?? "") }
        let first = firstWord(lhs)
        return first.count >= 3 && first == firstWord(rhs)
    }
}

extension Card {
    /// The kind's starter sections for its top folder that the card lacks, except one the owner took off (its key or
    /// any of its `key·*` instances): the card step may add them as Dom's own.
    public var missingStarterSections: [CardSection] {
        guard let kind else { return [] }
        let onCard = Set(slots.compactMap(\.section?.key))
        return kind.starterSections(topFolder: topFolder)
            .filter { !onCard.contains($0) && !isRemoved($0) }
            .compactMap { CardSections.section($0) }
    }

    /// The owner took the section with this key, or one of its instances, off the card.
    func isRemoved(_ key: String) -> Bool {
        sources.slots.contains { $0.value.wasTakenOff && $0.key.components(separatedBy: "·")[0] == key }
    }
}

extension CardSources.Slot {
    /// For a section not on the card: removed in the app, or deleted or renamed by hand after Dom wrote to it.
    var wasTakenOff: Bool { removed != nil || !fields.isEmpty }
}

extension CardSlot {
    /// Fields new to the catalogue that the section has no line for and Dom never wrote: a line Dom wrote and the
    /// owner deleted or renamed stays as he left it.
    public var missingNewFields: [FactField] {
        guard let section else { return [] }
        return section.addedFields
            .filter { field($0) == nil && sources?.fields[$0] == nil }
            .compactMap { section.field($0) }
    }
}
