import Foundation

/// A card's own ID: 16 lowercase hex characters, made once at random and written as `dom-card` on the card.
public struct CardID: Hashable, Sendable, Codable, CustomStringConvertible {
    public let hex: String

    public init?(hex: String) {
        guard hex.count == 16, hex.allSatisfy({ $0.isHexDigit && !$0.isUppercase }) else { return nil }
        self.hex = hex
    }

    public static func random() -> CardID {
        var generator = SystemRandomNumberGenerator()
        return CardID(hex: String(format: "%016llx", generator.next() as UInt64))!
    }

    /// The only form that may appear in logs.
    public var short: String { String(hex.prefix(8)) }

    public var description: String { short }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let id = CardID(hex: try container.decode(String.self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a card ID")
        }
        self = id
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(hex)
    }
}

/// One card: its `.md` and its companion, read together.
public struct Card: Equatable, Sendable {
    public let id: CardID
    /// Inside the Dom folder: `Car/VW Golf · M-AB 1234.md`.
    public let path: String
    public var file: CardFile
    public var sources: CardSources
    /// What was on disk when it was read; a write fails when the file changed since.
    let readText: String
    let readSources: CardSources?

    init(id: CardID, path: String, file: CardFile, sources: CardSources?) {
        self.id = id
        self.path = path
        self.file = file
        self.sources = sources ?? CardSources(id: id, file: path)
        readText = file.text
        readSources = sources
    }

    public var topFolder: String { path.components(separatedBy: FolderPath.separator)[0] }

    public var kind: CardKind? { file.kind }

    /// The `# ` heading, else the file name.
    public var title: String {
        file.title ?? URL(filePath: path).deletingPathExtension().lastPathComponent
    }

    /// "VW Golf" of "VW Golf · M-AB 1234".
    public var shortTitle: String { title.components(separatedBy: CardFile.instanceSeparator)[0] }

    public var status: CardStatus { file.status }

    /// Every section on the card, in the file's order.
    public var slots: [CardSlot] {
        var used: Set<String> = []
        return file.sections.map { section in
            let catalogue = CardSections.section(named: section.base)
            var id: String
            var typed = catalogue
            if let catalogue, let instanceField = catalogue.instanceField {
                let identity = section.fields.first { catalogue.field(label: $0.label)?.key == instanceField }?.value ?? ""
                let name = Card.normalised(identity.isEmpty ? section.instance ?? "" : identity)
                id = name.isEmpty ? catalogue.key : "\(catalogue.key)·\(name)"
            } else if let catalogue, section.instance == nil, !used.contains(catalogue.key) {
                id = catalogue.key
            } else {
                id = "own·\(Card.normalised(section.heading))"
                typed = nil
            }
            let base = id
            var number = 2
            while used.contains(id) {
                id = "\(base)·\(number)"
                number += 1
            }
            used.insert(id)
            return CardSlot(id: id, section: typed, file: section, sources: sources.slots[id])
        }
    }

    public func slot(_ id: String) -> CardSlot? {
        slots.first { $0.id == id }
    }

    /// The first set identity value, normalised, in the kind's order (a car's plate, else its VIN).
    public func identity(_ key: String) -> String? {
        guard let kind, let section = kind.identitySection, let slot = slots.first(where: { $0.section?.key == section }),
              let text = slot.field(key)?.text
        else { return nil }
        let normalised = Card.identityText(text, key: key)
        return normalised.isEmpty ? nil : normalised
    }

    /// An identity value as compared: normalised, and a name's words in any order ("EXAMPLE ALEX" is Alex Example).
    public static func identityText(_ text: String, key: String) -> String {
        guard key == "name" else { return normalised(text) }
        return text.split { !$0.isLetter && !$0.isNumber }.map { normalised(String($0)) }.sorted().joined()
    }

    /// Letters and digits only, lowercased: `M-AB 1234` and `m ab1234` are the same plate.
    public static func normalised(_ text: String) -> String {
        String(text.lowercased().filter { $0.isLetter || $0.isNumber })
    }
}

/// One section on a card, with its fields and where each value came from.
public struct CardSlot: Equatable, Sendable, Identifiable {
    /// The section key, `<key>·<identity>` for a repeatable section, or `own·<heading>` for one the owner added.
    public let id: String
    /// The catalogue section; `nil` for one the owner added.
    public let section: CardSection?
    public let file: CardFile.Section
    public let sources: CardSources.Slot?

    public var heading: String { file.heading }

    /// Every `Label: value` line; a label met twice counts once.
    public var fields: [CardField] {
        var used: Set<String> = []
        return file.fields.compactMap { line in
            let typed = section?.field(label: line.label)
            let id = typed?.key ?? "own·\(Card.normalised(line.label))"
            guard used.insert(id).inserted else { return nil }
            return CardField(id: id, label: line.label, type: typed?.type, line: line.line, text: line.value.isEmpty ? nil : line.value, source: sources?.fields[id])
        }
    }

    public func field(_ id: String) -> CardField? {
        fields.first { $0.id == id }
    }

    /// The catalogue fields' values that read, by key.
    public var values: [String: FactValue] {
        fields.reduce(into: [:]) { values, field in
            if let value = field.typedValue { values[field.id] = value }
        }
    }
}

/// One field line on a card.
public struct CardField: Equatable, Sendable {
    public enum Origin: Equatable, Sendable {
        case empty
        /// Typed by the owner: Dom never wrote this text to this field.
        case owner
        /// Written by Dom; `nil` when the letter is no longer known (a value brought back from history).
        case letter(CardLetter?)
    }

    /// The catalogue key, or `own·<label>` for a label the owner added.
    public let id: String
    public let label: String
    /// `nil` for a label the owner added: plain text that makes no deadline.
    public let type: FactFieldType?
    public let line: Int
    /// As written; `nil` when empty.
    public let text: String?
    let source: CardSources.FieldSource?

    /// The value read for its type; a typed value that doesn't read counts as text.
    public var value: FactValue? {
        guard let text else { return nil }
        return typedValue ?? .text(text)
    }

    /// The value only when it reads for the field's catalogue type.
    var typedValue: FactValue? {
        guard let text, let type else { return nil }
        return FactValue(cardText: text, as: type)
    }

    public var origin: Origin {
        guard let text else { return .empty }
        guard let source, source.wrote.contains(where: { CardField.same($0, text, type: type) }) else { return .owner }
        return .letter(source.letter)
    }

    /// The same value: as parsed values when both read for the type, else as trimmed text.
    public static func same(_ lhs: String, _ rhs: String, type: FactFieldType?) -> Bool {
        if let type, type != .text, let left = FactValue(cardText: lhs, as: type), let right = FactValue(cardText: rhs, as: type) {
            return left == right
        }
        return lhs.trimmingCharacters(in: .whitespaces) == rhs.trimmingCharacters(in: .whitespaces)
    }
}
