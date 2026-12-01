import Foundation

/// The one check for facts, where they come in: the model's answer and the owner's edit. A value that fails is
/// dropped (`nil`), never fixed up.
public enum FactRules {
    public static let maxText = 60
    public static let maxThing = 60
    public static let maxExtra = 3
    public static let maxExtraLabel = 30
    public static let maxExtraValue = 60
    public static let periodCounts = 1...36
    static let earliestDay = Day(year: 1950, month: 1, day: 1)!
    static let maxAmountMinor: Int64 = 1_000_000_000
    static let maxNumber = 100_000.0

    /// Control characters become spaces, runs of whitespace one space, trimmed, then capped. Empty is `nil`.
    public static func text(_ raw: String?, cap: Int = maxText) -> String? {
        guard let raw else { return nil }
        let scalars = raw.unicodeScalars.map { CharacterSet.controlCharacters.contains($0) ? " " : $0 }
        let cleaned = String(String.UnicodeScalarView(scalars)).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let capped = String(cleaned.prefix(cap)).trimmingCharacters(in: .whitespaces)
        return capped.isEmpty ? nil : capped
    }

    /// From 1 Jan 1950 to today + 30 years.
    public static func day(_ day: Day, today: Day) -> Day? {
        day >= earliestDay && day <= today.adding(years: 30) ? day : nil
    }

    /// At least 0 and below 10,000,000, with a three-letter currency code.
    public static func amount(_ amount: Amount) -> Amount? {
        let currency = amount.currency.trimmingCharacters(in: .whitespaces).uppercased()
        guard (0..<maxAmountMinor).contains(amount.minor), currency.count == 3,
              currency.unicodeScalars.allSatisfy({ ("A"..."Z").contains($0) })
        else { return nil }
        return Amount(minor: amount.minor, currency: currency)
    }

    public static func number(_ number: Double) -> Double? {
        number.isFinite && number > 0 && number < maxNumber ? number : nil
    }

    public static func period(_ period: FactPeriod) -> FactPeriod? {
        periodCounts.contains(period.count) ? period : nil
    }

    public static func value(_ value: FactValue, today: Day) -> FactValue? {
        switch value {
        case .text(let raw): text(raw).map(FactValue.text)
        case .day(let raw): day(raw, today: today).map(FactValue.day)
        case .amount(let raw): amount(raw).map(FactValue.amount)
        case .number(let raw): number(raw).map(FactValue.number)
        case .period(let raw): period(raw).map(FactValue.period)
        }
    }

    public static func thing(_ raw: String?) -> String? {
        text(raw, cap: maxThing)
    }

    /// The first 3 extra facts with both a label and a value.
    public static func extra(_ raw: [ExtraFact]) -> [ExtraFact] {
        Array(raw.compactMap { fact in
            guard let label = text(fact.label, cap: maxExtraLabel), let value = text(fact.value, cap: maxExtraValue) else { return nil }
            return ExtraFact(label: label, value: value)
        }.prefix(maxExtra))
    }

    /// Every field of the kind checked again (a field that fails or doesn't read is dropped), the thing and the
    /// extra facts cleaned. Keys the kind doesn't know (from a newer Dom) are kept as they are.
    public static func cleaned(_ facts: Facts, today: Day) -> Facts {
        var cleaned = facts
        cleaned.thing = thing(facts.thing)
        cleaned.extra = extra(facts.extra)
        for field in facts.kind.fields where facts.fields[field.key] != nil {
            cleaned[field.key] = facts[field.key].flatMap { value($0, today: today) }
        }
        return cleaned
    }
}
