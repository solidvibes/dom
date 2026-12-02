import DomCore
import Foundation

public struct CardAnswerError: Error, Equatable, CustomStringConvertible {
    /// Plain words, sent back to the model on the retry. Never logged.
    public let problem: String

    public var description: String { problem }
}

/// Checks the card answers where they enter: everything from a letter is untrusted. Only an answer that isn't a
/// JSON object is wrong as a whole; a choice outside its list reads as none, and a value that doesn't check out
/// (`FactRules`) is dropped.
public enum CardAnswer {
    static let maxAmount = 10_000_000.0

    /// The card and section picked; a section `nil` is none.
    public struct Pick: Equatable, Sendable {
        public var card: CardPick
        public var section: String?
    }

    public static func pick(_ json: String, request: CardPickRequest) throws -> Pick {
        let answer = try object(json)
        let card = string(answer["card"]).flatMap { request.cardChoices.contains($0) ? $0 : nil }
        let section = string(answer["section"]).flatMap { request.sectionChoices.contains($0) && $0 != CardPickRequest.none ? $0 : nil }
        let pick: CardPick
        switch card {
        case CardPickRequest.new?:
            pick = .new
        case let choice? where choice != CardPickRequest.none:
            let index = request.cardChoices.firstIndex(of: choice)!
            pick = .card(request.cardIDs[index])
        default:
            pick = .none
        }
        return Pick(card: section == nil ? .none : pick, section: pick == .none ? nil : section)
    }

    /// The section's values and the identity values, by card field ID, as text written on a card.
    public struct Fields: Equatable, Sendable {
        public var values: [String: String] = [:]
        public var identity: [String: String] = [:]

        public var isEmpty: Bool { values.isEmpty && identity.isEmpty }
    }

    /// An amount takes the currency printed by it in `letter` (as `ModelAnswer` does), else the model's, else `localCurrency`.
    public static func fields(
        _ json: String, request: CardFieldsRequest, letter: String,
        localCurrency: String = Locale.current.currency?.identifier ?? "USD"
    ) throws -> Fields {
        let answer = try object(json)
        var fields = Fields()
        for field in request.fields {
            guard let text = answer[field.key].flatMap({
                cardText($0, as: field.type, today: request.today, letter: letter, localCurrency: localCurrency)
            }) else { continue }
            if field.isIdentity {
                fields.identity[field.id] = text
            } else {
                fields.values[field.id] = text
            }
        }
        return fields
    }

    /// Facts the owner fixed on a letter before cards, by matching field key; other keys are ignored.
    public static func fields(from facts: Facts, request: CardFieldsRequest) -> Fields {
        var fields = Fields()
        for field in request.fields where field.type != nil {
            guard let value = facts[field.key], let type = field.type,
                  let checked = FactRules.value(value, today: request.today),
                  FactValue(cardText: checked.cardText, as: type) == checked || type == .text
            else { continue }
            if field.isIdentity {
                fields.identity[field.id] = checked.cardText
            } else {
                fields.values[field.id] = checked.cardText
            }
        }
        return fields
    }

    private static func object(_ json: String) throws -> [String: JSONValue] {
        guard let answer = try? JSONDecoder().decode([String: JSONValue].self, from: Data(json.utf8)) else {
            throw CardAnswerError(problem: "the answer is not a JSON object")
        }
        return answer
    }

    /// The value checked by `FactRules`, as written on a card; a line the owner added is checked as text.
    static func cardText(_ json: JSONValue, as type: FactFieldType?, today: Day, letter: String, localCurrency: String) -> String? {
        guard let type else { return FactRules.text(string(json)) }
        return value(json, as: type, letter: letter, localCurrency: localCurrency)
            .flatMap { FactRules.value($0, today: today) }.map(\.cardText)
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

    private static func value(_ json: JSONValue, as type: FactFieldType, letter: String, localCurrency: String) -> FactValue? {
        switch type {
        case .text:
            return string(json).map(FactValue.text)
        case .day:
            return string(json).flatMap { Day(string: $0.trimmingCharacters(in: .whitespaces)) }.map(FactValue.day)
        case .number:
            return number(json).map(FactValue.number)
        case .amount:
            guard case .object(let object) = json, let value = number(object["value"]), value.isFinite,
                  value >= 0, value < maxAmount
            else { return nil }
            let minor = Int64((value * 100).rounded())
            let model = string(object["currency"]).map { $0.trimmingCharacters(in: .whitespaces) }
                .flatMap { LetterCurrency.currency($0.uppercased()) ?? LetterCurrency.currency($0) }
            return .amount(Amount(minor: minor, currency: LetterCurrency.detect(in: letter, minor: minor) ?? model ?? localCurrency))
        case .period:
            guard case .object(let object) = json, let count = number(object["count"]), count.rounded() == count,
                  abs(count) < 1000, let unit = string(object["unit"]).flatMap(FactPeriod.Unit.init(rawValue:))
            else { return nil }
            return .period(FactPeriod(count: Int(count), unit: unit))
        }
    }
}
