import Foundation

/// A rule being made or changed in the rule sheet, pure: up to three parts (From, For, Mentions), the parts of an
/// older rule the sheet keeps but doesn't offer, and the door it makes. Every condition must fit.
public struct RuleDraft: Equatable, Sendable, Identifiable {
    public enum Part: Hashable, Sendable, CaseIterable {
        case from, `for`, mentions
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

    /// What a saved rule carries beyond the three parts: it still works and can be removed, not added.
    public struct Kept: Equatable, Sendable {
        public enum Item: Hashable, Sendable {
            case type, amount, payment, number
        }

        public var type: String?
        public var amount: SortingRule.AmountBound?
        public var payment: SortingRule.Payment?
        /// A number next to words in Mentions.
        public var number: String?

        public var items: [Item] {
            [type.map { _ in Item.type }, amount.map { _ in .amount }, payment.map { _ in .payment }, number.map { _ in .number }]
                .compactMap(\.self)
        }

        /// "Type is Invoice", "Over €100.00", "To pay", "Mentions 40112993"
        public func text(_ item: Item) -> String {
            switch item {
            case .type: "Type is \(type ?? "")"
            case .amount: amount.map { "\($0.side == .over ? "Over" : "Under") \($0.amount.text)" } ?? ""
            case .payment:
                switch payment {
                case .some(.toPay): "To pay"
                case .some(.paid): "Marked paid"
                case .some(.none): "Nothing to pay"
                case nil: ""
                }
            case .number: "Mentions \(number.map(SortingRule.shown(number:)) ?? "")"
            }
        }

        public mutating func remove(_ item: Item) {
            switch item {
            case .type: type = nil
            case .amount: amount = nil
            case .payment: payment = nil
            case .number: number = nil
            }
        }
    }

    /// A value "Add a condition" offers: the letter's sender, addressee or a number it found, or an empty part.
    public struct Offer: Hashable, Sendable {
        public let part: Part
        /// Empty for an empty part.
        public let value: String
    }

    public let id: String
    public let isNew: Bool
    /// `nil` while the part isn't added.
    public var from: String?
    public var `for`: String?
    public var mentions: String?
    /// Kept as stored or picked; only typing in Mentions classifies it again (`setMentions(typed:)`).
    public private(set) var mentionKind: MentionKind = .words
    public var kept = Kept()
    /// The numbers the letter offers; empty when there is no letter.
    public var numbers: [FoundNumber] = []
    /// The letter's sender and addressee, for the offers.
    public var letterSender = ""
    public var letterAddressee = ""
    public var folder: FolderPath?
    public var labels: [String] = []
    public var paid = false
    public var reminderOff = false
    public var fileAsIs = false
    public var asIsType = ""
    public var asIsSender = ""

    /// A new rule with no parts.
    public init(folder: FolderPath? = nil) {
        id = UUID().uuidString
        isNew = true
        self.folder = folder
    }

    /// An existing rule, as it is: sender is From, addressee For, words or else the number Mentions; the rest is kept.
    public init(_ rule: SortingRule) {
        id = rule.id
        isNew = false
        let when = rule.when
        from = when.sender
        self.for = when.addressee
        if let words = when.words {
            mentions = words
            kept.number = when.number
        } else if let number = when.number {
            mentions = number
            mentionKind = .number
        }
        kept.type = when.type
        kept.amount = when.amount
        kept.payment = when.payment
        folder = rule.folder
        labels = rule.then.labels
        paid = rule.then.paid
        reminderOff = rule.then.reminderOff
        fileAsIs = rule.then.asIs != nil
        asIsType = rule.then.asIs?.type ?? ""
        asIsSender = rule.then.asIs?.sender ?? ""
    }

    /// A new rule from a letter, starting from `tick` when the letter has it: its number in Mentions, its addressee in
    /// For or its sender in From. File as-is is named after the letter.
    public init(letter details: DocumentDetails, text: String?, folder: FolderPath?, tick: Part?) {
        self.init(folder: folder)
        letterSender = details.sender ?? ""
        letterAddressee = details.addressee ?? ""
        numbers = Self.numbers(in: text ?? "", linked: details.accountNumber?.shown)
        asIsType = details.type ?? ""
        asIsSender = letterSender
        switch tick {
        case .from where !SortingRule.cleanName(letterSender).isEmpty: from = letterSender
        case .for where !SortingRule.cleanName(letterAddressee).isEmpty: self.for = letterAddressee
        case .mentions:
            if let number = details.accountNumber?.shown ?? numbers.first?.shown { pickNumber(number) }
        default: break
        }
    }

    public func value(of part: Part) -> String? {
        switch part {
        case .from: from
        case .for: self.for
        case .mentions: mentions
        }
    }

    public mutating func set(_ part: Part, to value: String?) {
        switch part {
        case .from: from = value
        case .for: self.for = value
        case .mentions:
            mentions = value
            if value == nil { keepNumberInMentions() }
        }
    }

    /// Typing in Mentions: a number when it reads as one (`mentionKind(_:)`), else words.
    public mutating func setMentions(typed text: String) {
        mentions = text
        mentionKind = Self.mentionKind(text)
        if mentionKind == .number { kept.number = nil }
    }

    /// A number the letter offers is always a number.
    public mutating func pickNumber(_ shown: String) {
        mentions = shown
        mentionKind = .number
        kept.number = nil
    }

    /// Moves a part's text to an unused part.
    public mutating func change(_ part: Part, to other: Part) {
        guard part != other, value(of: other) == nil else { return }
        let text = value(of: part) ?? ""
        set(part, to: nil)
        if other == .mentions { setMentions(typed: text) } else { set(other, to: text) }
    }

    /// Without words in Mentions, a kept number becomes the Mentions part.
    private mutating func keepNumberInMentions() {
        guard let number = kept.number else { return }
        kept.number = nil
        pickNumber(number)
    }

    /// The letter's sender, addressee and numbers for unused parts, then each unused part empty.
    public var offers: [Offer] {
        var offers: [Offer] = []
        if from == nil, !SortingRule.cleanName(letterSender).isEmpty { offers.append(Offer(part: .from, value: letterSender)) }
        if self.for == nil, !SortingRule.cleanName(letterAddressee).isEmpty { offers.append(Offer(part: .for, value: letterAddressee)) }
        if mentions == nil { offers += numbers.map { Offer(part: .mentions, value: $0.shown) } }
        return offers + Part.allCases.filter { value(of: $0) == nil }.map { Offer(part: $0, value: "") }
    }

    public mutating func add(_ offer: Offer) {
        guard value(of: offer.part) == nil else { return }
        if offer.part == .mentions, !offer.value.isEmpty {
            pickNumber(offer.value)
        } else {
            set(offer.part, to: offer.value)
            if offer.part == .mentions { mentionKind = .words }
        }
    }

    /// A part with text no letter could fit: fewer than 2 letters or numbers.
    public func isTooShort(_ part: Part) -> Bool {
        guard part != .mentions || mentionKind == .words, let text = value(of: part) else { return false }
        let name = SortingRule.cleanName(text)
        return !name.isEmpty && name.filter { $0.isLetter || $0.isNumber }.count < 2
    }

    /// File as-is needs a words or number condition.
    public var canFileAsIs: Bool {
        conditions.words != nil || conditions.number != nil
    }

    /// The parts that have a value, plus the kept parts.
    public var conditions: SortingRule.Conditions {
        func text(_ value: String?) -> String? {
            value.flatMap { SortingRule.cleanName($0).isEmpty ? nil : $0 }
        }
        let mentioned = text(mentions)
        let number = mentionKind == .number ? mentioned.flatMap { AccountNumbers.normalised($0).isEmpty ? nil : $0 } : kept.number
        return SortingRule.Conditions(
            words: mentionKind == .words ? mentioned : nil, number: number, sender: text(from), addressee: text(self.for),
            type: kept.type, amount: kept.amount, payment: kept.payment
        )
    }

    /// The sentence in pieces, so the sheet can mark the part being edited; joined with spaces it is
    /// `conditions.sentence`. Empty without a condition.
    public var segments: [(text: String, part: Part?)] {
        let when = conditions
        guard when.count > 0 else { return [] }
        let sentence = when.sentence
        var segments: [(text: String, part: Part?)] = []
        var rest = Substring(sentence)
        func cut(_ fragment: String?, _ part: Part?) {
            guard let fragment, let range = rest.range(of: fragment) else { return }
            let before = rest[..<range.lowerBound].trimmingCharacters(in: .whitespaces)
            if !before.isEmpty { segments.append((before, nil)) }
            segments.append((fragment, part))
            rest = rest[range.upperBound...]
        }
        cut(when.sender.map { "from \($0)" }, .from)
        cut(when.addressee.map { "for \($0)" }, .for)
        let mentioned = mentionKind == .number ? when.number.map(SortingRule.shown(number:)) : when.words.map { $0.contains(" ") ? "“\($0)”" : $0 }
        cut(mentioned.map { "that mention \($0)" }, .mentions)
        let tail = rest.trimmingCharacters(in: .whitespaces)
        if !tail.isEmpty { segments.append((tail, nil)) }
        return segments
    }

    /// File as-is with both names, only when it can be used.
    public var asIs: SortingRule.Actions.AsIs? {
        guard fileAsIs, canFileAsIs else { return nil }
        let asIs = SortingRule.Actions.AsIs(type: asIsType, sender: asIsSender)
        return asIs.type.isEmpty || asIs.sender.isEmpty ? nil : asIs
    }

    /// `nil` until there is a folder and the conditions make a door (`SortingRule.Conditions.isValid`), and while file
    /// as-is is on without both names.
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
