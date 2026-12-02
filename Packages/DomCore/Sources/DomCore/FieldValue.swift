import Foundation

public enum FactFieldType: Sendable {
    case text, day, amount, number, period
}

public struct FactField: Equatable, Sendable {
    public let key: String
    public let label: String
    public let type: FactFieldType
    /// One of the up to 3 rows a folder home tile shows.
    public let onTile: Bool

    init(_ key: String, _ label: String, _ type: FactFieldType, onTile: Bool = false) {
        self.key = key
        self.label = label
        self.type = type
        self.onTile = onTile
    }
}

/// A notice period: 1 to 36 days, weeks, months or years.
public struct FactPeriod: Codable, Equatable, Sendable {
    public enum Unit: String, Codable, CaseIterable, Sendable {
        case day, week, month, year
    }

    public var count: Int
    public var unit: Unit

    public init(count: Int, unit: Unit) {
        self.count = count
        self.unit = unit
    }
}

/// One field's value, read for its type.
public enum FactValue: Equatable, Sendable {
    case text(String)
    case day(Day)
    case amount(Amount)
    case number(Double)
    case period(FactPeriod)

    var json: JSONValue {
        switch self {
        case .text(let text): .string(text)
        case .day(let day): .string(day.description)
        case .amount(let amount): .object(["minor": .integer(amount.minor), "currency": .string(amount.currency)])
        case .number(let number): number.rounded() == number && abs(number) < 1e15 ? .integer(Int64(number)) : .number(number)
        case .period(let period): .object(["count": .integer(Int64(period.count)), "unit": .string(period.unit.rawValue)])
        }
    }

    init?(_ json: JSONValue, as type: FactFieldType) {
        switch (type, json) {
        case (.text, .string(let text)) where !text.isEmpty:
            self = .text(text)
        case (.day, .string(let text)):
            guard let day = Day(string: text) else { return nil }
            self = .day(day)
        case (.amount, .object(let object)):
            guard case .integer(let minor)? = object["minor"], case .string(let currency)? = object["currency"] else { return nil }
            self = .amount(Amount(minor: minor, currency: currency))
        case (.number, .integer(let number)):
            self = .number(Double(number))
        case (.number, .number(let number)):
            self = .number(number)
        case (.period, .object(let object)):
            guard case .integer(let count)? = object["count"], case .string(let raw)? = object["unit"],
                  let unit = FactPeriod.Unit(rawValue: raw), let count = Int(exactly: count)
            else { return nil }
            self = .period(FactPeriod(count: count, unit: unit))
        default:
            return nil
        }
    }
}

extension FactPeriod {
    /// "1 month", "3 months".
    public var text: String {
        "\(count) \(unit.rawValue)\(count == 1 ? "" : "s")"
    }

    /// "1 month", "3 Months", "2 weeks", "1 year"; `nil` for anything else.
    public init?(text: String) {
        let parts = text.lowercased().split(whereSeparator: \.isWhitespace)
        guard parts.count == 2, let count = Int(parts[0]) else { return nil }
        let word = parts[1].hasSuffix("s") ? parts[1].dropLast() : parts[1]
        guard let unit = Unit(rawValue: String(word)) else { return nil }
        self.init(count: count, unit: unit)
    }
}

extension Amount {
    private static let symbols: [String: String] = ["€": "EUR", "$": "USD", "£": "GBP", "¥": "JPY"]

    /// "1212.00 EUR", as written on a card.
    public var cardText: String {
        let sign = minor < 0 ? "-" : ""
        let whole = abs(minor) / 100
        let cents = abs(minor) % 100
        return "\(sign)\(whole).\(cents < 10 ? "0" : "")\(cents) \(currency)"
    }

    /// "1212.00 EUR", "1.212,00 €", "1212 EUR", "€1,212.00". A separator followed by exactly 3 digits groups
    /// thousands; otherwise the last separator marks the cents.
    public init?(cardText text: String) {
        var rest = text.trimmingCharacters(in: .whitespaces)
        var currency: String?
        for (symbol, code) in Self.symbols where rest.hasPrefix(symbol) || rest.hasSuffix(symbol) {
            currency = code
            rest = rest.replacingOccurrences(of: symbol, with: "")
        }
        let words = rest.split(whereSeparator: \.isWhitespace).map(String.init)
        if currency == nil, let code = words.first(where: { $0.count == 3 && $0.allSatisfy(\.isLetter) }) {
            currency = code.uppercased()
        }
        let numbers = words.filter { $0.first?.isNumber == true }
        guard let currency, numbers.count == 1, let minor = Self.minor(numbers[0]) else { return nil }
        self.init(minor: minor, currency: currency)
    }

    private static func minor(_ number: String) -> Int64? {
        guard number.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == "." || $0 == ",") }) else { return nil }
        let separators = number.indices.filter { number[$0] == "." || number[$0] == "," }
        var whole = number
        var cents = ""
        if let last = separators.last {
            let after = number[number.index(after: last)...]
            let isGrouping = after.count == 3 && (separators.count == 1 || number[separators[0]] == number[last])
            if !isGrouping {
                guard (1...2).contains(after.count) else { return nil }
                whole = String(number[..<last])
                cents = String(after)
            }
        }
        let digits = whole.filter(\.isNumber)
        guard !digits.isEmpty, let units = Int64(digits), units < Int64.max / 100,
              let centValue = Int64(cents.padding(toLength: 2, withPad: "0", startingAt: 0))
        else { return nil }
        return units * 100 + centValue
    }
}

extension FactValue {
    /// How the value is written on a card line: text as it is, `2027-12-31`, `1212.00 EUR`, `68`, `1 month`.
    public var cardText: String {
        switch self {
        case .text(let text): text
        case .day(let day): day.description
        case .amount(let amount): amount.cardText
        case .number(let number):
            number.rounded() == number && abs(number) < 1e15 ? String(Int64(number)) : String(number)
        case .period(let period): period.text
        }
    }

    /// Reads a card line's value for its type, leniently (`2019-04` is the 1st, `1.212,00 €` an amount).
    /// `nil` when it doesn't read: the line then shows as written and counts as text.
    public init?(cardText raw: String, as type: FactFieldType) {
        let text = raw.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return nil }
        switch type {
        case .text:
            self = .text(text)
        case .day:
            guard let day = Day(string: text) ?? Day(string: text + "-01") else { return nil }
            self = .day(day)
        case .amount:
            guard let amount = Amount(cardText: text) else { return nil }
            self = .amount(amount)
        case .number:
            let isDigit = { (character: Character) in character.isASCII && character.isNumber }
            let digits = text.prefix { isDigit($0) || $0 == "." || $0 == "," }
            let unit = text.dropFirst(digits.count)
            guard !digits.isEmpty, !unit.contains(where: isDigit),
                  let number = Double(digits.replacingOccurrences(of: ",", with: "."))
            else { return nil }
            self = .number(number)
        case .period:
            guard let period = FactPeriod(text: text) else { return nil }
            self = .period(period)
        }
    }
}
