import DomCore
import Foundation

public struct FactsAnswerError: Error, Equatable, CustomStringConvertible {
    /// Plain words, sent back to the model on the retry. Never logged.
    public let problem: String

    public var description: String { problem }
}

/// Checks the facts answer where it enters: everything from a letter is untrusted. Only an answer that isn't a JSON
/// object or has no `fields` object is wrong as a whole; any field that doesn't check out is dropped.
public enum FactsAnswer {
    static let maxAmount = 10_000_000.0

    public static func validate(_ json: String, kind: FactKind, today: Day) throws -> Facts {
        guard let answer = try? JSONDecoder().decode([String: JSONValue].self, from: Data(json.utf8)) else {
            throw FactsAnswerError(problem: "the answer is not a JSON object")
        }
        guard case .object(let fields)? = answer["fields"] else {
            throw FactsAnswerError(problem: "fields must be an object")
        }
        var facts = Facts(kind: kind, thing: FactRules.thing(string(answer["thing"])))
        for field in kind.fields {
            facts[field.key] = fields[field.key].flatMap { value($0, as: field.type) }.flatMap { FactRules.value($0, today: today) }
        }
        if case .array(let items)? = answer["extra"] {
            facts.extra = FactRules.extra(items.compactMap { item in
                guard case .object(let object) = item, let label = string(object["label"]), let value = string(object["value"]) else { return nil }
                return ExtraFact(label: label, value: value)
            })
        }
        return facts
    }

    private static func string(_ value: JSONValue?) -> String? {
        if case .string(let text)? = value { text } else { nil }
    }

    private static func number(_ value: JSONValue?) -> Double? {
        switch value {
        case .integer(let number)?: Double(number)
        case .number(let number)?: number
        default: nil
        }
    }

    private static func value(_ json: JSONValue, as type: FactFieldType) -> FactValue? {
        switch type {
        case .text:
            return string(json).map(FactValue.text)
        case .day:
            return string(json).flatMap { Day(string: $0.trimmingCharacters(in: .whitespaces)) }.map(FactValue.day)
        case .number:
            return number(json).map(FactValue.number)
        case .amount:
            guard case .object(let object) = json, let value = number(object["value"]), value.isFinite,
                  value >= 0, value < maxAmount, let currency = string(object["currency"])
            else { return nil }
            return .amount(Amount(minor: Int64((value * 100).rounded()), currency: currency))
        case .period:
            guard case .object(let object) = json, let count = number(object["count"]), count.rounded() == count,
                  abs(count) < 1000, let unit = string(object["unit"]).flatMap(FactPeriod.Unit.init(rawValue:))
            else { return nil }
            return .period(FactPeriod(count: Int(count), unit: unit))
        }
    }
}
