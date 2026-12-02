import Foundation

/// The letter a card value came from, ordered by its day, then when Dom brought it in, then its ID.
public struct CardLetter: Hashable, Comparable, Sendable {
    public let id: DocumentID
    public let day: Day
    public let added: Date

    public init(id: DocumentID, day: Day, added: Date) {
        self.id = id
        self.day = day
        self.added = added
    }

    /// The letter's date, else the day Dom brought it in.
    public init(details: DocumentDetails) {
        self.init(id: details.id, day: details.documentDate ?? Day(date: details.addedAt), added: details.addedAt)
    }

    public static func < (lhs: CardLetter, rhs: CardLetter) -> Bool {
        (lhs.day, lhs.added, lhs.id.hex) < (rhs.day, rhs.added, rhs.id.hex)
    }
}

/// The hidden companion of one card, `.dom/cards/<card id>.json` (schema 1): where each value came from, its
/// history, what a newer letter says about a value the owner typed, and the deadline reminders. Written whole,
/// keeping keys Dom doesn't know. Losing it only makes every value on the card count as the owner's.
public struct CardSources: Equatable, Sendable {
    public static let currentSchema = 1
    static let maxWrote = 20

    public var id: CardID
    /// The card's path inside the Dom folder, so a renamed or not yet downloaded card is still known.
    public var file: String?
    public var slots: [String: Slot]
    var unknown: [String: JSONValue]

    public init(id: CardID, file: String? = nil, slots: [String: Slot] = [:]) {
        self.id = id
        self.file = file
        self.slots = slots
        unknown = [:]
    }

    /// One section's sources.
    public struct Slot: Equatable, Sendable {
        public var updated: Date
        public var fields: [String: FieldSource]
        /// Oldest letter first; one entry per letter (or per value the owner typed) that was replaced.
        public var history: [HistoryEntry]
        /// The newest letter's value for a field the owner typed.
        public var letterSays: [String: LetterSays]
        /// By deadline field.
        public var reminders: [String: SlotReminder]
        /// The section was taken off the card; its values stay here.
        public var removed: Date?
        /// The section's lines as they were on the card when it was taken off, so adding it back restores them.
        public var removedLines: [String]?
        var unknown: [String: JSONValue]

        public init(updated: Date) {
            self.updated = updated
            fields = [:]
            history = []
            letterSays = [:]
            reminders = [:]
            unknown = [:]
        }
    }

    public struct FieldSource: Equatable, Sendable {
        /// Every text Dom wrote to the field's line, newest last. A value on the card that matches none is the owner's.
        public var wrote: [String]
        public var letter: CardLetter?

        public init(wrote: [String] = [], letter: CardLetter? = nil) {
            self.wrote = wrote
            self.letter = letter
        }

        mutating func record(_ text: String) {
            wrote.removeAll { $0 == text }
            wrote.append(text)
            wrote = Array(wrote.suffix(CardSources.maxWrote))
        }
    }

    public struct HistoryEntry: Equatable, Sendable {
        /// `nil` for values the owner typed.
        public var letter: CardLetter?
        /// Field ID → text as it was written.
        public var fields: [String: String]

        public init(letter: CardLetter?, fields: [String: String]) {
            self.letter = letter
            self.fields = fields
        }
    }

    public struct LetterSays: Equatable, Sendable {
        public var value: String
        public var letter: CardLetter

        public init(value: String, letter: CardLetter) {
            self.value = value
            self.letter = letter
        }
    }

    public struct SlotReminder: Codable, Equatable, Sendable {
        public var deadline: Day
        public var externalID: String
        /// Ticked done; written only when true.
        public var completed: Bool?

        public init(deadline: Day, externalID: String, completed: Bool? = nil) {
            self.deadline = deadline
            self.externalID = externalID
            self.completed = completed
        }
    }
}

// MARK: Merging iCloud versions

extension CardSources {
    /// Per slot the newest `updated` wins; `wrote`, history and reminders are unions. The newest version names the file.
    public static func merge(_ versions: [(value: CardSources, modified: Date)]) -> CardSources {
        let sorted = versions.sorted { $0.modified < $1.modified }
        var merged = sorted.last!.value
        for (version, _) in sorted {
            merged.unknown.merge(version.unknown) { current, _ in current }
            for (id, slot) in version.slots {
                guard var kept = merged.slots[id] else {
                    merged.slots[id] = slot
                    continue
                }
                if slot.updated > kept.updated {
                    let union = kept
                    kept = slot
                    kept.absorb(union)
                } else {
                    kept.absorb(slot)
                }
                merged.slots[id] = kept
            }
        }
        return merged
    }
}

extension CardSources.Slot {
    /// Adds the other version's written texts, history entries and reminders to this one.
    mutating func absorb(_ other: Self) {
        for (id, source) in other.fields {
            var field = fields[id] ?? CardSources.FieldSource()
            let mine = field.wrote
            field.wrote = []
            for text in source.wrote + mine { field.record(text) }
            fields[id] = field
        }
        reminders.merge(other.reminders) { mine, _ in mine }
        for entry in other.history where !history.contains(entry) {
            history.append(entry)
        }
        sortHistory()
    }

    /// Letters oldest first; the owner's typed values after them, in the order they were replaced.
    mutating func sortHistory() {
        history = history.enumerated().sorted { lhs, rhs in
            switch (lhs.element.letter, rhs.element.letter) {
            case let (left?, right?): left == right ? lhs.offset < rhs.offset : left < right
            case (.some, nil): true
            case (nil, .some): false
            case (nil, nil): lhs.offset < rhs.offset
            }
        }.map(\.element)
    }
}

// MARK: JSON

extension CardSources: Codable {
    struct Key: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init(_ string: String) { stringValue = string }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: Key.self)
        let schema = try container.decodeIfPresent(Int.self, forKey: Key("schema")) ?? 1
        guard schema <= Self.currentSchema else {
            throw DecodingError.dataCorrupted(.init(codingPath: [Key("schema")], debugDescription: "Newer card schema"))
        }
        id = try container.decode(CardID.self, forKey: Key("id"))
        file = try container.decodeIfPresent(String.self, forKey: Key("file"))
        slots = try container.decodeIfPresent([String: Slot].self, forKey: Key("slots")) ?? [:]
        unknown = try Self.unknownKeys(in: container, known: ["schema", "id", "file", "slots"])
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: Key.self)
        for (key, value) in unknown { try container.encode(value, forKey: Key(key)) }
        try container.encode(Self.currentSchema, forKey: Key("schema"))
        try container.encode(id, forKey: Key("id"))
        try container.encodeIfPresent(file, forKey: Key("file"))
        try container.encode(slots, forKey: Key("slots"))
    }

    static func unknownKeys(in container: KeyedDecodingContainer<Key>, known: Set<String>) throws -> [String: JSONValue] {
        var unknown: [String: JSONValue] = [:]
        for key in container.allKeys where !known.contains(key.stringValue) {
            unknown[key.stringValue] = try container.decode(JSONValue.self, forKey: key)
        }
        return unknown
    }

    static func decode(_ data: Data) throws -> CardSources {
        try decoder.decode(CardSources.self, from: data)
    }

    static func encode(_ sources: CardSources) throws -> Data {
        try encoder.encode(sources)
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}

extension CardSources.Slot: Codable {
    private static let known: Set<String> = ["updated", "fields", "history", "letterSays", "reminders", "removed", "lines"]

    public init(from decoder: Decoder) throws {
        typealias Key = CardSources.Key
        let container = try decoder.container(keyedBy: Key.self)
        updated = try container.decodeIfPresent(Date.self, forKey: Key("updated")) ?? .distantPast
        fields = try container.decodeIfPresent([String: CardSources.FieldSource].self, forKey: Key("fields")) ?? [:]
        history = try container.decodeIfPresent([CardSources.HistoryEntry].self, forKey: Key("history")) ?? []
        letterSays = try container.decodeIfPresent([String: CardSources.LetterSays].self, forKey: Key("letterSays")) ?? [:]
        reminders = try container.decodeIfPresent([String: CardSources.SlotReminder].self, forKey: Key("reminders")) ?? [:]
        removed = try container.decodeIfPresent(Date.self, forKey: Key("removed"))
        removedLines = try container.decodeIfPresent([String].self, forKey: Key("lines"))
        unknown = try CardSources.unknownKeys(in: container, known: Self.known)
    }

    public func encode(to encoder: Encoder) throws {
        typealias Key = CardSources.Key
        var container = encoder.container(keyedBy: Key.self)
        for (key, value) in unknown { try container.encode(value, forKey: Key(key)) }
        try container.encode(updated, forKey: Key("updated"))
        if !fields.isEmpty { try container.encode(fields, forKey: Key("fields")) }
        if !history.isEmpty { try container.encode(history, forKey: Key("history")) }
        if !letterSays.isEmpty { try container.encode(letterSays, forKey: Key("letterSays")) }
        if !reminders.isEmpty { try container.encode(reminders, forKey: Key("reminders")) }
        try container.encodeIfPresent(removed, forKey: Key("removed"))
        try container.encodeIfPresent(removedLines, forKey: Key("lines"))
    }
}

/// `source`, `day` and `added` of a letter, written flat next to the value they belong to.
fileprivate enum LetterKeys: String, CodingKey {
    case source, day, added
}

extension CardLetter {
    fileprivate init?(from container: KeyedDecodingContainer<LetterKeys>) throws {
        guard let id = try container.decodeIfPresent(DocumentID.self, forKey: .source),
              let day = try container.decodeIfPresent(Day.self, forKey: .day)
        else { return nil }
        self.init(id: id, day: day, added: try container.decodeIfPresent(Date.self, forKey: .added) ?? .distantPast)
    }

    fileprivate func encode(to container: inout KeyedEncodingContainer<LetterKeys>) throws {
        try container.encode(id, forKey: .source)
        try container.encode(day, forKey: .day)
        try container.encode(added, forKey: .added)
    }
}

extension CardSources.FieldSource: Codable {
    private enum Keys: String, CodingKey { case wrote }

    public init(from decoder: Decoder) throws {
        wrote = try decoder.container(keyedBy: Keys.self).decodeIfPresent([String].self, forKey: .wrote) ?? []
        letter = try CardLetter(from: decoder.container(keyedBy: LetterKeys.self))
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: Keys.self)
        try container.encode(wrote, forKey: .wrote)
        var letterContainer = encoder.container(keyedBy: LetterKeys.self)
        try letter?.encode(to: &letterContainer)
    }
}

extension CardSources.HistoryEntry: Codable {
    private enum Keys: String, CodingKey { case fields }

    public init(from decoder: Decoder) throws {
        fields = try decoder.container(keyedBy: Keys.self).decodeIfPresent([String: String].self, forKey: .fields) ?? [:]
        letter = try CardLetter(from: decoder.container(keyedBy: LetterKeys.self))
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: Keys.self)
        try container.encode(fields, forKey: .fields)
        var letterContainer = encoder.container(keyedBy: LetterKeys.self)
        try letter?.encode(to: &letterContainer)
    }
}

extension CardSources.LetterSays: Codable {
    private enum Keys: String, CodingKey { case value }

    public init(from decoder: Decoder) throws {
        value = try decoder.container(keyedBy: Keys.self).decode(String.self, forKey: .value)
        guard let letter = try CardLetter(from: decoder.container(keyedBy: LetterKeys.self)) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "No letter"))
        }
        self.letter = letter
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: Keys.self)
        try container.encode(value, forKey: .value)
        var letterContainer = encoder.container(keyedBy: LetterKeys.self)
        try letter.encode(to: &letterContainer)
    }
}
