import Foundation

/// The owner's changes to a card, made on his tap: values he types (checked by `FactRules`), sections added or
/// taken off, the title, the status, an earlier value or the letter's value brought back. Each change re-reads the
/// card right before the write (`CardStore.update`), touches only its own lines and never deletes a value: what
/// leaves the card goes to history, or with a removed section into the companion.
public struct CardEditor: Sendable {
    /// A typed value that doesn't read for its field: "two months" for a notice period.
    public struct NotValid: Error, Equatable {
        public let field: String
    }

    /// One change with the card before and after it, for Undo.
    public struct Edit: Sendable {
        public let id: CardID
        let before: Card
        let after: Card
    }

    /// A section the owner can add: one taken off this card earlier (its lines come back), or one from the catalogue.
    public struct SectionChoice: Equatable, Sendable, Identifiable {
        /// The slot ID of a removed section, or the catalogue key.
        public let id: String
        /// As it will read on the card: "Insurance", "Bank account · Deutsche Bank".
        public let name: String
        public let isRemoved: Bool
        /// In the card kind's starter list.
        public let isStarter: Bool
    }

    public enum Checked: Equatable, Sendable {
        case empty
        /// As it will be written on the card.
        case value(String)
        case notValid
    }

    let store: CardStore

    public init(folder: DomFolder) {
        store = CardStore(folder: folder)
    }

    // MARK: Checks

    /// The owner's text for a field, checked by `FactRules`: a typed field must read for its type, a line he added is
    /// text. Text longer than `FactRules.maxText` is refused, never cut.
    public static func check(_ text: String, type: FactFieldType?, today: Day) -> Checked {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return .empty }
        guard let type, type != .text else {
            guard let cleaned = FactRules.text(text, cap: .max) else { return .empty }
            return cleaned.count <= FactRules.maxText ? .value(cleaned) : .notValid
        }
        guard let value = FactValue(cardText: text.trimmingCharacters(in: .whitespaces), as: type),
              let checked = FactRules.value(value, today: today)
        else { return .notValid }
        return .value(checked.cardText)
    }

    /// Sections taken off this card first, then the kind's starter sections, then the rest of the catalogue. A
    /// section already on the card is left out, except one that repeats (Bank account, Vaccination); one taken off
    /// shows only as removed, so a new one never takes over its saved lines.
    public static func sectionsToAdd(for card: Card) -> [SectionChoice] {
        let onCard = Set(card.slots.map(\.id))
        let removed = card.sources.slots
            .filter { $0.value.removed != nil && !($0.value.removedLines ?? []).isEmpty && !onCard.contains($0.key) }
            .sorted { $0.key < $1.key }
            .compactMap { id, slot -> SectionChoice? in
                guard let heading = slot.removedLines?.first.map(CardFile.content), heading.hasPrefix("## ") else { return nil }
                return SectionChoice(id: id, name: String(heading.dropFirst(3)).trimmingCharacters(in: .whitespaces), isRemoved: true, isStarter: false)
            }
        let starters = Set(card.kind?.starterSections(topFolder: card.topFolder) ?? [])
        let removedIDs = Set(removed.map(\.id))
        let catalogue = CardSections.all
            .filter { !removedIDs.contains($0.key) && ($0.isRepeatable || !onCard.contains($0.key)) }
            .map { SectionChoice(id: $0.key, name: $0.name, isRemoved: false, isStarter: starters.contains($0.key)) }
        return removed + catalogue.filter(\.isStarter) + catalogue.filter { !$0.isStarter }
    }

    // MARK: Changes, pure

    /// The owner's values for one section, by field ID; only changed ones need to be given. A value Dom wrote
    /// goes to history with its letter, and the new one is the owner's from now on (taken out of `wrote`), so no
    /// letter writes over it. Empty clears the line.
    public static func setting(_ values: [String: String], slot id: String, on card: Card, today: Day, now: Date) throws -> Card {
        var card = card
        guard let slot = card.slot(id) else { return card }
        var sources = card.sources.slots[id] ?? CardSources.Slot(updated: now)
        var changed = false
        for field in slot.fields {
            guard let raw = values[field.id] else { continue }
            let new: String
            switch check(raw, type: field.type, today: today) {
            case .empty: new = ""
            case .value(let text): new = text
            case .notValid: throw NotValid(field: field.id)
            }
            if let current = field.text {
                if !new.isEmpty, CardField.same(new, current, type: field.type) { continue }
                let letter: CardLetter? = if case .letter(let from) = field.origin { from } else { nil }
                CardFiller.addHistory(&sources, letter, [field.id: current])
            } else if new.isEmpty {
                continue
            }
            card.file.setValue(new, atLine: field.line)
            if var source = sources.fields[field.id] {
                source.wrote.removeAll { CardField.same($0, new, type: field.type) }
                source.letter = nil
                sources.fields[field.id] = source
            }
            if new.isEmpty || sources.letterSays[field.id].map({ CardField.same($0.value, new, type: field.type) }) == true {
                sources.letterSays[field.id] = nil
            }
            changed = true
        }
        guard changed else { return card }
        sources.updated = now
        card.sources.slots[id] = sources
        return card
    }

    /// Takes the section off the card; its lines and values stay in the companion, so adding it back restores them.
    public static func removing(slot id: String, from card: Card, now: Date) -> Card {
        var card = card
        guard let slot = card.slot(id) else { return card }
        var sources = card.sources.slots[id] ?? CardSources.Slot(updated: now)
        var lines = card.file.removeSection(at: slot.file.line)
        while let last = lines.last, CardFile.content(last).trimmingCharacters(in: .whitespaces).isEmpty { lines.removeLast() }
        sources.removedLines = lines
        sources.removed = now
        sources.updated = now
        card.sources.slots[id] = sources
        return card
    }

    /// Adds a section at the end of the card: a removed one with its lines as they were, else the catalogue's
    /// empty lines. Values letters brought while it was off the card (kept as history) are then filled by the
    /// usual rules, newest last.
    public static func adding(_ choice: SectionChoice, to card: Card, now: Date) -> Card {
        var card = card
        let id: String
        if choice.isRemoved, let lines = card.sources.slots[choice.id]?.removedLines {
            id = choice.id
            card.file.appendLines(lines)
        } else if let section = CardSections.section(choice.id) {
            card.file.addSection(section.name, labels: section.fields.map(\.label))
            id = card.slots.last?.id ?? section.key
        } else {
            return card
        }
        guard var sources = card.sources.slots[id] else { return card }
        sources.removed = nil
        sources.removedLines = nil
        sources.updated = now
        card.sources.slots[id] = sources
        let newest = sources.fields.values.compactMap(\.letter).max()
        let waiting = sources.history.filter { entry in
            guard let letter = entry.letter else { return false }
            return newest.map { letter > $0 } ?? true
        }
        for entry in waiting {
            card = CardFiller.fill(card, with: CardReading(letter: entry.letter!, slot: id, values: entry.fields), now: now)
        }
        return card
    }

    // MARK: Writing

    /// Writes the owner's values for one section; `nil` when the card is gone.
    @discardableResult
    public func setValues(_ values: [String: String], slot: String, of id: CardID, today: Day, now: Date) throws -> Card? {
        var notValid: NotValid?
        let card = try store.update(id) { card in
            do {
                return try Self.setting(values, slot: slot, on: card, today: today, now: now)
            } catch {
                notValid = error as? NotValid
                return card
            }
        }
        if let notValid { throw notValid }
        return card
    }

    /// "Use this value": the history entry's values come back, the current ones go to history.
    public func useHistory(_ entry: CardSources.HistoryEntry, slot: String, of id: CardID, now: Date) throws -> Edit? {
        try edit(id) { card in
            guard let index = card.sources.slots[slot]?.history.firstIndex(of: entry) else { return card }
            return CardFiller.useHistory(card, slot: slot, entry: index, now: now)
        }
    }

    /// "Use it": what the newest letter says replaces the value the owner typed, which goes to history.
    public func useLetterValue(slot: String, field: String, of id: CardID, now: Date) throws -> Edit? {
        try edit(id) { CardFiller.useLetterValue($0, slot: slot, field: field, now: now) }
    }

    public func removeSection(_ slot: String, of id: CardID, now: Date) throws -> Edit? {
        try edit(id) { Self.removing(slot: slot, from: $0, now: now) }
    }

    @discardableResult
    public func addSection(_ choice: SectionChoice, to id: CardID, now: Date) throws -> Card? {
        try store.update(id) { Self.adding(choice, to: $0, now: now) }
    }

    /// Current, or past with a date: "sold 2023-06-30" for a car, "moved out" for a home, "left" for a job.
    @discardableResult
    public func setStatus(_ status: CardStatus, of id: CardID) throws -> Card? {
        try store.update(id) { card in
            var card = card
            if card.status != status { card.file.setStatus(status) }
            return card
        }
    }

    /// The `# ` heading, then the file's name (never replacing: a taken name gets " (2)"). `nil` for an empty
    /// title or a card that is gone.
    public func rename(_ id: CardID, to title: String) throws -> Card? {
        guard let title = FactRules.text(title, cap: CardFile.maxFileName) else { return nil }
        guard let card = try store.update(id, { card in
            var card = card
            if card.file.title != title { card.file.setTitle(title) }
            return card
        }) else { return nil }
        guard URL(filePath: card.path).deletingPathExtension().lastPathComponent != CardFile.fileName(for: title) else { return card }
        return try store.rename(card, to: title)
    }

    /// Puts the card back as it was before `edit`, only while nothing else changed it since. `false` when it did.
    /// Slots it changes are stamped `now`, so an iCloud merge keeps the undo.
    public func undo(_ edit: Edit, now: Date) throws -> Bool {
        var undone = false
        try store.update(edit.id) { current in
            guard current.file.text == edit.after.file.text, Self.sameSources(current.sources, edit.after.sources) else { return current }
            undone = true
            var card = current
            card.file = edit.before.file
            card.sources = edit.before.sources
            for (id, slot) in card.sources.slots where slot != current.sources.slots[id] {
                card.sources.slots[id]?.updated = now
            }
            return card
        }
        return undone
    }

    private func edit(_ id: CardID, _ change: (Card) -> Card) throws -> Edit? {
        var before: Card?
        guard let after = try store.update(id, { card in
            before = card
            return change(card)
        }), let before else { return nil }
        guard after.file.text != before.file.text || !Self.sameSources(after.sources, before.sources) else { return nil }
        // As read back from disk, so Undo compares like with like (dates are stored to the second).
        return Edit(id: id, before: before, after: try store.read(after.path) ?? after)
    }

    /// The same, apart from the path the companion names (a rename in between).
    private static func sameSources(_ lhs: CardSources, _ rhs: CardSources) -> Bool {
        var left = lhs
        left.file = rhs.file
        return left == rhs
    }
}
