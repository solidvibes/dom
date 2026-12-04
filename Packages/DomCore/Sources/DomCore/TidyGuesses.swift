import CryptoKit
import Foundation

/// Dom Sorter's guess at the topic folder one letter in an old folder belongs in.
public struct TidyGuess: Equatable, Sendable, Codable {
    /// The old folder the letter sat in when it was guessed (`Car/Kestrel`). A letter that left it is no longer guessed about.
    public var folder: String
    /// A topic from the list, or `nil` when none fits.
    public var topic: String?
    /// `TidyGuesses.listHash` of the topics the guess chose from: a longer list asks again.
    public var list: String

    public init(folder: String, topic: String?, list: String) {
        self.folder = folder
        self.topic = topic
        self.list = list
    }

    enum CodingKeys: String, CodingKey { case folder, topic, list }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        folder = try container.decode(String.self, forKey: .folder)
        topic = try container.decodeIfPresent(String.self, forKey: .topic)
        list = try container.decode(String.self, forKey: .list)
    }

    /// Writes `topic: null` when there is none, so the file says "asked, nothing fits".
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(folder, forKey: .folder)
        try container.encode(topic, forKey: .topic)
        try container.encode(list, forKey: .list)
    }
}

/// Dom Sorter's guess at where a To rule puts one filed letter that sits elsewhere.
public struct RuleGuess: Equatable, Sendable, Codable {
    /// The folder the letter was filed in when it was guessed. A letter that left it is no longer guessed about.
    public var folder: String
    /// `SortingRules.fingerprint` of the rules it was guessed with: other rules guess again.
    public var rules: String
    /// `TidyGuesses.listHash` of the topics the target offered (none for a plain folder): a changed list guesses again.
    public var list: String
    /// Who the letter is addressed to: from its details, or asked of the model when the details have none.
    public var addressee: String?
    /// The folder the rule puts it in, or `nil` when a question was asked and no rule puts it elsewhere.
    public var to: String?

    public init(folder: String, rules: String, list: String, addressee: String?, to: String?) {
        self.folder = folder
        self.rules = rules
        self.list = list
        self.addressee = addressee
        self.to = to
    }

    enum CodingKeys: String, CodingKey { case folder, rules, list, addressee, to }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        folder = try container.decode(String.self, forKey: .folder)
        rules = try container.decode(String.self, forKey: .rules)
        list = try container.decode(String.self, forKey: .list)
        addressee = try container.decodeIfPresent(String.self, forKey: .addressee)
        to = try container.decodeIfPresent(String.self, forKey: .to)
    }

    /// Writes `addressee` and `to` as null when there is none, so the file says "asked, nothing".
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(folder, forKey: .folder)
        try container.encode(rules, forKey: .rules)
        try container.encode(list, forKey: .list)
        try container.encode(addressee, forKey: .addressee)
        try container.encode(to, forKey: .to)
    }
}

/// Dom Sorter's guess that a filed letter's account number puts it in another folder. Holds no number.
public struct NumberGuess: Equatable, Sendable, Codable {
    /// The folder the letter was filed in when it was guessed. A letter that left it is no longer guessed about.
    public var folder: String
    /// Where the number's card and section put it (`NumberPlacement.folder`).
    public var to: String
    public var card: CardID
    public var slot: String
    /// `CardNumbers.fingerprint` of what the cards knew: other numbers on the cards make the guess stale.
    public var numbers: String

    public init(folder: String, to: String, card: CardID, slot: String, numbers: String) {
        self.folder = folder
        self.to = to
        self.card = card
        self.slot = slot
        self.numbers = numbers
    }
}

/// `.dom/tidy.json`, schema 1: `{"schema":1,"guesses":{"<id>":{"folder":"Car/Kestrel","topic":"Insurance"|null,"list":"<hash>"}},
/// "ruleGuesses":{"<id>":{"folder":"Bank & Tax/Tax","rules":"<hash>","list":"<hash>","addressee":"…"|null,"to":"…"|null}},
/// "numberGuesses":{"<id>":{"folder":"Bank & Tax/Insurance","to":"Apartment/Insurance","card":"<card id>",
/// "slot":"homeContents","numbers":"<hash>"}}}`. `ruleGuesses` and `numberGuesses` are written only when there is one.
/// Derived data. Only Dom Sorter writes it (whole and atomically, through `write(in:)`); the apps only read it. A missing, broken or newer file reads as no guesses.
public struct TidyGuesses: Equatable, Sendable {
    public static let currentSchema = 1

    private var byID: [String: TidyGuess]
    private var rulesByID: [String: RuleGuess] = [:]
    private var numbersByID: [String: NumberGuess] = [:]

    public init(_ guesses: [DocumentID: TidyGuess] = [:], rules: [DocumentID: RuleGuess] = [:], numbers: [DocumentID: NumberGuess] = [:]) {
        byID = Dictionary(uniqueKeysWithValues: guesses.map { ($0.key.hex, $0.value) })
        rulesByID = Dictionary(uniqueKeysWithValues: rules.map { ($0.key.hex, $0.value) })
        numbersByID = Dictionary(uniqueKeysWithValues: numbers.map { ($0.key.hex, $0.value) })
    }

    public subscript(id: DocumentID) -> TidyGuess? {
        get { byID[id.hex] }
        set { byID[id.hex] = newValue }
    }

    public var guesses: [DocumentID: TidyGuess] {
        Dictionary(uniqueKeysWithValues: byID.compactMap { hex, guess in DocumentID(hex: hex).map { ($0, guess) } })
    }

    public subscript(rule id: DocumentID) -> RuleGuess? {
        get { rulesByID[id.hex] }
        set { rulesByID[id.hex] = newValue }
    }

    public var ruleGuesses: [DocumentID: RuleGuess] {
        Dictionary(uniqueKeysWithValues: rulesByID.compactMap { hex, guess in DocumentID(hex: hex).map { ($0, guess) } })
    }

    public subscript(number id: DocumentID) -> NumberGuess? {
        get { numbersByID[id.hex] }
        set { numbersByID[id.hex] = newValue }
    }

    public var numberGuesses: [DocumentID: NumberGuess] {
        Dictionary(uniqueKeysWithValues: numbersByID.compactMap { hex, guess in DocumentID(hex: hex).map { ($0, guess) } })
    }

    public var isEmpty: Bool { byID.isEmpty && rulesByID.isEmpty && numbersByID.isEmpty }

    /// Drops the guesses `keep` says no to.
    public mutating func prune(keeping keep: (DocumentID, TidyGuess) -> Bool) {
        byID = byID.filter { hex, guess in DocumentID(hex: hex).map { keep($0, guess) } ?? false }
    }

    /// Drops the rule guesses `keep` says no to.
    public mutating func pruneRules(keeping keep: (DocumentID, RuleGuess) -> Bool) {
        rulesByID = rulesByID.filter { hex, guess in DocumentID(hex: hex).map { keep($0, guess) } ?? false }
    }

    /// Drops the number guesses `keep` says no to.
    public mutating func pruneNumbers(keeping keep: (DocumentID, NumberGuess) -> Bool) {
        numbersByID = numbersByID.filter { hex, guess in DocumentID(hex: hex).map { keep($0, guess) } ?? false }
    }

    /// A short fingerprint of a topic list, whatever its order or case.
    public static func listHash(_ topics: [String]) -> String {
        let joined = topics.map { $0.lowercased() }.sorted().joined(separator: "\n")
        return SHA256.hash(data: Data(joined.utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    private struct File: Codable {
        var schema: Int
        var guesses: [String: TidyGuess]
        var ruleGuesses: [String: RuleGuess]?
        var numberGuesses: [String: NumberGuess]?
    }

    /// The guesses in the Dom folder; none when the file is missing, broken, newer or not here yet.
    public static func read(in folder: DomFolder) -> TidyGuesses {
        guard let data = try? Coordinated.read(folder.tidyURL),
              let file = try? JSONDecoder().decode(File.self, from: data), file.schema == currentSchema
        else { return TidyGuesses() }
        var guesses = TidyGuesses()
        guesses.byID = file.guesses.filter { DocumentID(hex: $0.key) != nil }
        guesses.rulesByID = (file.ruleGuesses ?? [:]).filter { DocumentID(hex: $0.key) != nil }
        guesses.numbersByID = (file.numberGuesses ?? [:]).filter { DocumentID(hex: $0.key) != nil }
        return guesses
    }

    /// Only Dom Sorter calls this.
    public func write(in folder: DomFolder) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(File(
            schema: Self.currentSchema, guesses: byID, ruleGuesses: rulesByID.isEmpty ? nil : rulesByID,
            numberGuesses: numbersByID.isEmpty ? nil : numbersByID
        ))
        try FileManager.default.createDirectory(at: folder.dataFolder, withIntermediateDirectories: true)
        try Coordinated.replace(folder.tidyURL, with: data)
    }
}
