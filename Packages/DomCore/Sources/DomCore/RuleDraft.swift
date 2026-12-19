import Foundation

/// A rule being made or changed in the rule sheet, pure: what a letter offers to tick, what is ticked, and the door it
/// makes. Every ticked condition must fit.
public struct RuleDraft: Equatable, Sendable, Identifiable {
    public enum Condition: Hashable, Sendable, CaseIterable {
        case sender, addressee, type, number, words, amount, payment
    }

    /// What a Mentions condition holds: words in the letter or a number.
    public enum MentionKind: Sendable {
        case words, number
    }

    /// A number Dom found on the letter: a labelled one (`AccountNumbers`) or a register number ("HRB 12345").
    public struct FoundNumber: Equatable, Sendable {
        public let shown: String
        /// "contract number", "register number"
        public let label: String
    }

    public let id: String
    public let isNew: Bool
    public var ticked: Set<Condition>
    public var sender = ""
    public var addressee = ""
    public var type = ""
    public var words = ""
    /// The number as shown; one number per rule.
    public var number = ""
    /// The numbers the letter offers; empty when there is no letter.
    public var numbers: [FoundNumber] = []
    public var amountSide: SortingRule.AmountBound.Side = .over
    public var amount: Amount?
    public var payment: SortingRule.Payment = .toPay
    public var folder: FolderPath?
    public var labels: [String] = []
    public var paid = false
    public var reminderOff = false
    public var fileAsIs = false
    public var asIsType = ""
    public var asIsSender = ""

    /// A new rule, nothing ticked.
    public init(folder: FolderPath? = nil) {
        id = UUID().uuidString
        isNew = true
        ticked = []
        self.folder = folder
    }

    /// An existing rule, as it is.
    public init(_ rule: SortingRule) {
        id = rule.id
        isNew = false
        let when = rule.when
        ticked = Set(Condition.allCases.filter { condition in
            switch condition {
            case .sender: when.sender != nil
            case .addressee: when.addressee != nil
            case .type: when.type != nil
            case .number: when.number != nil
            case .words: when.words != nil
            case .amount: when.amount != nil
            case .payment: when.payment != nil
            }
        })
        sender = when.sender ?? ""
        addressee = when.addressee ?? ""
        type = when.type ?? ""
        words = when.words ?? ""
        number = when.number ?? ""
        amountSide = when.amount?.side ?? .over
        amount = when.amount?.amount
        payment = when.payment ?? .toPay
        folder = rule.folder
        labels = rule.then.labels
        paid = rule.then.paid
        reminderOff = rule.then.reminderOff
        fileAsIs = rule.then.asIs != nil
        asIsType = rule.then.asIs?.type ?? ""
        asIsSender = rule.then.asIs?.sender ?? ""
    }

    /// A new rule from a letter: its sender, addressee, type, amount, payment and the numbers found in its text, with
    /// `tick` ticked (when the letter has it). File as-is is named after the letter.
    public init(letter details: DocumentDetails, text: String?, folder: FolderPath?, tick: Condition?) {
        self.init(folder: folder)
        sender = details.sender ?? ""
        addressee = details.addressee ?? ""
        type = details.type ?? ""
        amount = details.amount
        payment = switch details.payment {
        case .toPay: .toPay
        case .paid: .paid
        case nil: .none
        }
        numbers = Self.numbers(in: text ?? "", linked: details.accountNumber?.shown)
        number = details.accountNumber?.shown ?? numbers.first?.shown ?? ""
        asIsType = type
        asIsSender = sender
        if let tick, has(tick) { ticked = [tick] }
    }

    /// Whether the condition has a value to fit.
    public func has(_ condition: Condition) -> Bool {
        switch condition {
        case .sender: !SortingRule.cleanName(sender).isEmpty
        case .addressee: !SortingRule.cleanName(addressee).isEmpty
        case .type: !SortingRule.cleanName(type).isEmpty
        case .number: !AccountNumbers.normalised(number).isEmpty
        case .words: !SortingRule.cleanName(words).isEmpty
        case .amount: amount != nil
        case .payment: true
        }
    }

    /// File as-is needs a words or number condition.
    public var canFileAsIs: Bool {
        ticked.contains(.words) || ticked.contains(.number)
    }

    /// The ticked conditions that have a value.
    public var conditions: SortingRule.Conditions {
        func value(_ condition: Condition, _ text: String) -> String? {
            ticked.contains(condition) && has(condition) ? text : nil
        }
        return SortingRule.Conditions(
            words: value(.words, words), number: value(.number, number), sender: value(.sender, sender),
            addressee: value(.addressee, addressee), type: value(.type, type),
            amount: ticked.contains(.amount) ? amount.map { SortingRule.AmountBound(amountSide, $0) } : nil,
            payment: ticked.contains(.payment) ? payment : nil
        )
    }

    /// File as-is with both names, only when it can be used.
    public var asIs: SortingRule.Actions.AsIs? {
        guard fileAsIs, canFileAsIs else { return nil }
        let asIs = SortingRule.Actions.AsIs(type: asIsType, sender: asIsSender)
        return asIs.type.isEmpty || asIs.sender.isEmpty ? nil : asIs
    }

    /// `nil` until there is a folder and the ticked conditions make a door (`SortingRule.Conditions.isValid`), and while
    /// file as-is is on without both names.
    public var rule: SortingRule? {
        guard let folder, conditions.isValid, !(fileAsIs && canFileAsIs && asIs == nil) else { return nil }
        return SortingRule(
            id: id, folder: folder, when: conditions,
            then: SortingRule.Actions(labels: labels, paid: paid, reminderOff: reminderOff, asIs: asIs)
        )
    }

    // MARK: Numbers

    /// A number when it reads as one (`AccountNumbers.isValid(shown:)`) and every token has a digit, except a leading
    /// "HRA" or "HRB" or an IBAN's 2-letter country code: "40-112-993", "HRB 12345". Otherwise words: "Steuer 2025".
    public static func mentionKind(_ text: String) -> MentionKind {
        var tokens = text.split(whereSeparator: \.isWhitespace)
        let isCountry = { (first: Substring) in
            first.count == 2 && first.allSatisfy(\.isUppercase) && tokens.dropFirst().first?.prefix(2).allSatisfy(\.isNumber) == true
        }
        if let first = tokens.first, ["HRA", "HRB"].contains(first.uppercased()) || isCountry(first) {
            tokens.removeFirst()
        }
        guard AccountNumbers.isValid(shown: text), !tokens.isEmpty, tokens.allSatisfy({ $0.contains(where: \.isNumber) }) else { return .words }
        return .number
    }

    /// The labelled numbers, then register numbers, then the number the letter is linked by; each once.
    static func numbers(in text: String, linked: String?) -> [FoundNumber] {
        let labelled = AccountNumbers.find(in: text).map { FoundNumber(shown: $0.shown, label: $0.kind.label) }
        let register = registerNumbers(in: text).map { FoundNumber(shown: $0, label: "register number") }
        let link = linked.map { [FoundNumber(shown: $0, label: "number")] } ?? []
        var seen: Set<String> = []
        return (labelled + register + link).filter { seen.insert(AccountNumbers.normalised($0.shown)).inserted }
    }

    private static let register = try! NSRegularExpression(pattern: "(?<![A-Za-z0-9])HR\\s?([AB])\\s?(\\d{1,6})(?![A-Za-z0-9])")

    /// Commercial register numbers, "HRB 12345".
    static func registerNumbers(in text: String) -> [String] {
        register.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            guard let kind = Range(match.range(at: 1), in: text), let digits = Range(match.range(at: 2), in: text) else { return nil }
            return "HR\(text[kind]) \(text[digits])"
        }
    }
}
