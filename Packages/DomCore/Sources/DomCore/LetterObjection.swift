import Foundation

/// The time to object to an official decision, read from its legal-remedy notice: "Gegen diesen Bescheid kann
/// innerhalb eines Monats nach Bekanntgabe Einspruch eingelegt werden", "You may object within 30 days".
public enum LetterObjection {
    /// The to-do for the deadline; its reminder alerts a week ahead.
    public static let toDo = "Check decision; object if needed"
    /// How far around a remedy word the time to object may be written.
    static let window = 300

    private static let decision = try! NSRegularExpression(
        pattern: #"rechtsbehelfsbelehrung|rechtsmittelbelehrung|bescheid|\bdecision\b|\bassessment\b|\bruling\b"#
    )
    private static let remedy = try! NSRegularExpression(
        pattern: #"rechtsbehelfsbelehrung|rechtsmittelbelehrung|einspruch|widerspruch|\bobject(ion)?s?\b|\bappeal"#
    )
    private static let period: NSRegularExpression = {
        let counts = (["[0-9]{1,3}"] + LetterDates.countWords.values.flatMap { $0 }).joined(separator: "|")
        let units = LetterDates.unitWords.values.flatMap { $0 }.joined(separator: "|")
        return try! NSRegularExpression(pattern: #"\b(innerhalb|binnen|within)\s+(von\s+|of\s+)?("# + counts + #")\s*-?\s*("# + units + #")\b"#)
    }()

    /// `nil` unless the text is a decision and a remedy word has a period near it.
    public static func period(in text: String) -> FactPeriod? {
        let text = LetterDates.folded(text) as NSString
        let all = NSRange(location: 0, length: text.length)
        guard decision.firstMatch(in: text as String, range: all) != nil else { return nil }
        for word in remedy.matches(in: text as String, range: all) {
            let start = max(0, word.range.location - window)
            let end = min(text.length, word.range.upperBound + window)
            guard let found = period.firstMatch(in: text as String, range: NSRange(location: start, length: end - start)),
                  let parsed = parse(count: text.substring(with: found.range(at: 3)), unit: text.substring(with: found.range(at: 4)))
            else { continue }
            return parsed
        }
        return nil
    }

    private static func parse(count: String, unit: String) -> FactPeriod? {
        guard let count = Int(count) ?? LetterDates.countWords.first(where: { $0.value.contains(count) })?.key, count > 0,
              let unit = LetterDates.unitWords.first(where: { words in
                  words.value.contains { unit.range(of: "^(\($0))$", options: .regularExpression) != nil }
              })?.key
        else { return nil }
        return FactPeriod(count: count, unit: unit)
    }
}
