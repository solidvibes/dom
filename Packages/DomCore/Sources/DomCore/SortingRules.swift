import CryptoKit
import Foundation

/// One of the owner's rules, a door on a folder: letters that fit all its conditions may go into the folder, and its
/// actions apply on the way. A rule only sets the suggestion. Card numbers are doors too (`CardDoors`), derived from the
/// cards and never stored.
public struct SortingRule: Equatable, Hashable, Sendable, Identifiable {
    /// The shape older builds read: one sender (From) or addressee (To) condition.
    public enum Kind: String, Sendable, CaseIterable {
        case from, to
    }

    /// Whether a door fits a letter. Before the model, conditions only its reading can decide are unknown.
    public enum Fit: Sendable {
        case yes, no, unknown
    }

    public enum Payment: String, Sendable, CaseIterable {
        case toPay, paid, none
    }

    /// The model's amount is over or under this one, in the same currency.
    public struct AmountBound: Equatable, Hashable, Sendable {
        public enum Side: String, Sendable, CaseIterable {
            case over, under
        }

        public var side: Side
        public var amount: Amount

        public init(_ side: Side, _ amount: Amount) {
            self.side = side
            self.amount = amount
        }
    }

    /// All set conditions must fit; at least one is set, one per kind.
    public struct Conditions: Equatable, Hashable, Sendable {
        /// A whole-word run anywhere in the letter's text.
        public var words: String?
        /// `AccountNumbers.normalised`; fits when the text has it.
        public var number: String?
        public var sender: String?
        public var addressee: String?
        /// A whole-word run in the model's type.
        public var type: String?
        public var amount: AmountBound?
        public var payment: Payment?

        public init(
            words: String? = nil, number: String? = nil, sender: String? = nil, addressee: String? = nil, type: String? = nil,
            amount: AmountBound? = nil, payment: Payment? = nil
        ) {
            self.words = words.map(SortingRule.cleanName)
            self.number = number.map(AccountNumbers.normalised)
            self.sender = sender.map(SortingRule.cleanName)
            self.addressee = addressee.map(SortingRule.cleanName)
            self.type = type.map(SortingRule.cleanName)
            self.amount = amount
            self.payment = payment
        }

        public var count: Int {
            [words != nil, number != nil, sender != nil, addressee != nil, type != nil, amount != nil, payment != nil].filter(\.self).count
        }

        /// At least one condition, every text one a letter can fit (2 letters or digits), a number, an amount not below 0.
        public var isValid: Bool {
            guard count > 0 else { return false }
            let texts = [words, sender, addressee, type].compactMap(\.self)
            return texts.allSatisfy { SortingRule.words($0).joined().count >= 2 } && number?.isEmpty != true
                && (amount.map { $0.amount.minor >= 0 } ?? true)
        }
    }

    /// What applies to a letter that passes the door.
    public struct Actions: Equatable, Hashable, Sendable {
        /// The letter as the door names it without the model.
        public struct AsIs: Equatable, Hashable, Sendable {
            public var type: String
            public var sender: String

            public init(type: String, sender: String) {
                self.type = SortingRule.cleanName(type)
                self.sender = SortingRule.cleanName(sender)
            }
        }

        /// At most `LabelRules.maxCount`.
        public var labels: [String]
        public var paid: Bool
        /// Sets the letter's `reminderOff`.
        public var reminderOff: Bool
        /// Only in a door with a words or number condition.
        public var asIs: AsIs?

        public init(labels: [String] = [], paid: Bool = false, reminderOff: Bool = false, asIs: AsIs? = nil) {
            self.labels = Array(labels.prefix(LabelRules.maxCount))
            self.paid = paid
            self.reminderOff = reminderOff
            self.asIs = asIs
        }

        public var isEmpty: Bool { labels.isEmpty && !paid && !reminderOff && asIs == nil }
    }

    public enum Source: Equatable, Hashable, Sendable {
        case owner
        /// A known number on a card's section; derived from the card, never stored.
        case card(CardID, slot: String)
        /// A rule idea not accepted yet.
        case idea
    }

    public static let maxNameLength = 60

    public var id: String
    /// When the door was made; the older door wins a tie. `RuleStore` back-fills it for rules from before doors.
    public var created: Date
    public var folder: FolderPath
    public var when: Conditions
    public var then: Actions
    public var source: Source

    public init(
        id: String = UUID().uuidString, created: Date = .distantPast, folder: FolderPath, when: Conditions,
        then: Actions = Actions(), source: Source = .owner
    ) {
        self.id = id
        self.created = created
        self.folder = folder
        self.when = when
        self.then = then
        self.source = source
    }

    /// A From or To door: one sender or addressee condition.
    public init(id: String = UUID().uuidString, kind: Kind, name: String, folder: FolderPath, created: Date = .distantPast) {
        self.init(id: id, created: created, folder: folder, when: kind == .from ? Conditions(sender: name) : Conditions(addressee: name))
    }

    /// Control characters out, runs of whitespace one space, at most 60 characters.
    public static func cleanName(_ name: String) -> String {
        let scalars = name.unicodeScalars.map { CharacterSet.controlCharacters.contains($0) ? " " : $0 }
        let collapsed = String(String.UnicodeScalarView(scalars)).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return String(collapsed.prefix(maxNameLength)).trimmingCharacters(in: .whitespaces)
    }

    /// The From or To shape: the only condition is a sender or an addressee.
    public var fromOrTo: (kind: Kind, name: String)? {
        guard when.count == 1, !isCardDoor else { return nil }
        if let sender = when.sender { return (.from, sender) }
        if let addressee = when.addressee { return (.to, addressee) }
        return nil
    }

    /// What older builds read and apply exactly: From or To, no actions.
    public var isSimple: Bool {
        fromOrTo != nil && then.isEmpty
    }

    public var isCardDoor: Bool {
        if case .card = source { true } else { false }
    }

    /// A From or To door's name appears in `text` as a run of whole words (a To name without its legal form);
    /// always `false` for any other door.
    public func fits(_ text: String?) -> Bool {
        guard let (kind, name) = fromOrTo else { return false }
        return kind == .from ? Self.run(name, in: text) : Self.addresseeRun(name, in: text)
    }

    /// Whether the door's top folder is on disk; a door whose top folder is gone is skipped.
    public func isTopOnDisk(_ folders: [String]) -> Bool {
        folders.compactMap(FolderPath.init(path:)).contains { $0.depth == 1 && $0.top.caseInsensitiveCompare(folder.top) == .orderedSame }
    }

    // MARK: Fit

    /// Before the model, on the letter's text. `number` is the known number the letter labels (`CardNumbers.reading`);
    /// it decides a card door. A sender printed in the head (`LetterHead`) fits only in a door that also has words or a
    /// number, since the head holds the address block too; otherwise it, an addressee printed there, the type, amount
    /// and payment are unknown. A name not in the head doesn't fit. `guess` takes a sender or addressee printed in the
    /// head as fitting, as the iPhone's first guess does.
    public func fit(text: String, number: NumberSlot?, guess: Bool = false) -> Fit {
        if case .card(let card, let slot) = source { return number?.card == card && number?.slot == slot ? .yes : .no }
        let head = LetterHead.head(of: text)
        let anchored = when.words != nil || when.number != nil
        var fits: [Fit] = []
        if let words = when.words { fits.append(Self.run(words, in: text) ? .yes : .no) }
        if let number = when.number { fits.append(Self.has(number, in: text) ? .yes : .no) }
        if let sender = when.sender { fits.append(Self.run(sender, in: head) ? (anchored || guess ? .yes : .unknown) : .no) }
        if let addressee = when.addressee { fits.append(Self.addresseeRun(addressee, in: head) ? (guess ? .yes : .unknown) : .no) }
        if when.type != nil || when.amount != nil || when.payment != nil { fits.append(.unknown) }
        return Self.all(fits)
    }

    /// After the model: everything is decided. Sender and addressee fit the model's reading as From and To rules always
    /// did; an amount only in the same currency.
    public func fit(text: String, number: NumberSlot?, answer: DoorWalk.Answer) -> Fit {
        if case .card(let card, let slot) = source { return number?.card == card && number?.slot == slot ? .yes : .no }
        var fits: [Bool] = []
        if let words = when.words { fits.append(Self.run(words, in: text)) }
        if let number = when.number { fits.append(Self.has(number, in: text)) }
        if let sender = when.sender { fits.append(Self.run(sender, in: answer.sender) || Self.run(sender, in: answer.senderFull)) }
        if let addressee = when.addressee { fits.append(Self.addresseeRun(addressee, in: answer.addressee)) }
        if let type = when.type { fits.append(Self.run(type, in: answer.type)) }
        if let bound = when.amount {
            fits.append(answer.amount.map { amount in
                amount.currency.caseInsensitiveCompare(bound.amount.currency) == .orderedSame
                    && (bound.side == .over ? amount.minor > bound.amount.minor : amount.minor < bound.amount.minor)
            } ?? false)
        }
        if let payment = when.payment {
            let paid: Bool = switch payment {
            case .toPay: answer.payment == .toPay
            case .paid: answer.payment == .paid
            case .none: answer.payment == nil
            }
            fits.append(paid)
        }
        return fits.allSatisfy(\.self) ? .yes : .no
    }

    /// Normalised here too, so a number set by hand never reaches the pattern with other characters; an empty one never fits.
    static func has(_ number: String, in text: String) -> Bool {
        let normalised = AccountNumbers.normalised(number)
        return !normalised.isEmpty && !AccountNumbers.matches([normalised], in: text).isEmpty
    }

    private static func all(_ fits: [Fit]) -> Fit {
        if fits.contains(.no) { return .no }
        return fits.contains(.unknown) ? .unknown : .yes
    }

    /// Whether `name`'s words appear as a run of whole words in `text`, ignoring case and accents. One way only:
    /// "HKV" fits "HKV Versicherungen"; "HKV Versicherungen" doesn't fit "HKV". A name with fewer than 2 letters or
    /// digits never fits.
    static func run(_ name: String, in text: String?) -> Bool {
        guard let text else { return false }
        let words = Self.words(name)
        guard words.joined().count >= 2 else { return false }
        let target = Self.words(text)
        guard target.count >= words.count else { return false }
        return (0...(target.count - words.count)).contains { Array(target[$0..<($0 + words.count)]) == words }
    }

    /// An addressee loses a trailing legal form first: "Example Ventures UG" fits "Example Ventures". Senders stay exact.
    static func addresseeRun(_ name: String, in text: String?) -> Bool {
        run(LegalForm.strip(name), in: text)
    }

    /// Case and accents folded; anything not a letter or digit splits words.
    static func words(_ text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
    }

    // MARK: Rank

    /// At one level: more conditions first, then a card-number door, then a door on who the letter is addressed to,
    /// then the older door, then the id.
    public static func ranks(_ a: SortingRule, before b: SortingRule) -> Bool {
        if a.when.count != b.when.count { return a.when.count > b.when.count }
        if a.isCardDoor != b.isCardDoor { return a.isCardDoor }
        let aTo = a.when.addressee != nil, bTo = b.when.addressee != nil
        if aTo != bTo { return aTo }
        if a.created != b.created { return a.created < b.created }
        return a.id < b.id
    }

    // MARK: Summary

    /// The rule as a sentence: "Letters from Finanzamt", "Letters that mention 40112993".
    public var summary: String { when.sentence }

    /// Sentences in one line, joined with " · ": each after the first starts lower case, unless it starts with a type.
    public static func joined(_ rules: [SortingRule]) -> String {
        rules.enumerated().map { $0.offset == 0 || $0.element.when.type != nil ? $0.element.summary : "l" + $0.element.summary.dropFirst() }
            .joined(separator: " · ")
    }

    // A Regex isn't Sendable; these are immutable.
    nonisolated(unsafe) private static let iban = #/[A-Z]{2}[0-9]{2}[A-Z0-9]{11,30}/#
    nonisolated(unsafe) private static let registerNumber = #/(HR[AB])([0-9]+)/#

    /// An IBAN in groups of 4, a register number with a space after its letters, any other number uppercased.
    static func shown(number: String) -> String {
        let upper = number.uppercased()
        if upper.wholeMatch(of: iban) != nil {
            return stride(from: 0, to: upper.count, by: 4).map { String(upper.dropFirst($0).prefix(4)) }.joined(separator: " ")
        }
        if let match = upper.wholeMatch(of: registerNumber) { return "\(match.1) \(match.2)" }
        return upper
    }
}

extension SortingRule.Conditions {
    /// `[<type> ]letters[ from <sender>][ for <addressee>][ over|under <amount>][ to pay|marked paid|with nothing to
    /// pay][ that mention <words>[ and <number>]]`; a type keeps its spelling. Words of more than one word are quoted.
    public var sentence: String {
        var parts = [type.map { "\($0) letters" } ?? "Letters"]
        if let sender { parts.append("from \(sender)") }
        if let addressee { parts.append("for \(addressee)") }
        if let amount { parts.append("\(amount.side == .over ? "over" : "under") \(amount.amount.text)") }
        if let payment {
            let part = switch payment {
            case .toPay: "to pay"
            case .paid: "marked paid"
            case .none: "with nothing to pay"
            }
            parts.append(part)
        }
        let mentions = [words.map { $0.contains(" ") ? "“\($0)”" : $0 }, number.map(SortingRule.shown(number:))].compactMap(\.self)
        if !mentions.isEmpty { parts.append("that mention " + mentions.joined(separator: " and ")) }
        return parts.joined(separator: " ")
    }
}

/// The owner's doors from `.dom/rules.json`, both lists, in the order they were read.
public struct SortingRules: Equatable, Sendable {
    public var rules: [SortingRule]

    public init(rules: [SortingRule] = []) {
        self.rules = rules
    }

    /// The doors in walk order: by folder depth, then rank.
    public var ranked: [SortingRule] {
        rules.sorted { a, b in a.folder.depth != b.folder.depth ? a.folder.depth < b.folder.depth : SortingRule.ranks(a, before: b) }
    }

    /// Whether a folder above the door has a door of its own. A door without one is tried at the top level.
    public func hasParentDoor(_ rule: SortingRule) -> Bool {
        rules.contains { $0.folder.depth < rule.folder.depth && $0.folder.contains(rule.folder) }
    }

    /// Top-level doors whose only condition is the addressee, in rank order: what To rules were. They say a name is the
    /// owner's (`AddresseeCheck`), make company cards and guide Tidy up.
    public var toRules: [SortingRule] {
        rules.filter { $0.fromOrTo?.kind == .to && !hasParentDoor($0) }.sorted(by: SortingRule.ranks)
    }

    /// After the model: the first top-level From or To door in rank order that fits and whose top folder is on disk.
    /// From doors look at the sender and the full sender, To doors at the addressee. `folders` come from
    /// `DomFolder.folderPaths()`.
    public func firstMatch(sender: String?, senderFull: String?, addressee: String?, folders: [String]) -> SortingRule? {
        rules.filter { $0.fromOrTo != nil && !hasParentDoor($0) }.sorted(by: SortingRule.ranks).first { rule in
            guard rule.isTopOnDisk(folders) else { return false }
            return rule.fromOrTo?.kind == .from ? rule.fits(sender) || rule.fits(senderFull) : rule.fits(addressee)
        }
    }

    /// That sender's From door: one whose name is the sender, ignoring case and accents.
    public func fromRule(forSender sender: String) -> SortingRule? {
        let words = SortingRule.words(sender)
        return rules.first { rule in
            guard let (kind, name) = rule.fromOrTo, kind == .from else { return false }
            return SortingRule.words(name) == words
        }
    }

    public func rule(id: String) -> SortingRule? {
        rules.first { $0.id == id }
    }

    /// Bumped when what a door fits changes, so the reader looks at ready Inbox letters once more.
    static let fitVersion = 3

    /// A short hash of the owner's doors and the fit version: when it changes, the reader looks at ready Inbox letters
    /// again.
    public var fingerprint: String {
        fingerprint(cardDoors: [])
    }

    /// The owner's doors and the card doors: for a card door only its card, section, number and folder, so a letter's
    /// number link changes nothing.
    public func fingerprint(cardDoors: [SortingRule]) -> String {
        let lines = rules.sorted { $0.id < $1.id }.map(Self.line) + CardDoors.fingerprintLines(cardDoors)
        return Self.hash((["fit\(Self.fitVersion)"] + lines).joined(separator: "\n"))
    }

    private static func line(_ rule: SortingRule) -> String {
        let when = rule.when, then = rule.then
        let conditions = [
            when.words ?? "", when.number ?? "", when.sender ?? "", when.addressee ?? "", when.type ?? "",
            when.amount.map { "\($0.side.rawValue) \($0.amount.minor) \($0.amount.currency)" } ?? "", when.payment?.rawValue ?? "",
        ]
        let actions = [
            then.labels.joined(separator: ","), then.paid ? "paid" : "", then.reminderOff ? "noReminder" : "",
            then.asIs.map { "\($0.type)|\($0.sender)" } ?? "",
        ]
        return ([rule.id, "\(rule.created.timeIntervalSinceReferenceDate)", rule.folder.path] + conditions + actions).joined(separator: "\t")
    }

    static func hash(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
    }
}
