import Foundation

/// Whether a date or a time to act is written in a letter's text (English or German), so a due date the model
/// made up never reaches the owner.
public enum LetterDates {
    /// "17.12.2026", "17/12/26", "12/17/2026", "2026-12-17", "bis 17.12.", "17 December", "December 17th", "17. Dez.".
    /// The year isn't required: letters often leave it out.
    public static func mentions(_ day: Day, in text: String) -> Bool {
        let text = folded(text)
        let d = "0?\(day.day)", m = "0?\(day.month)", y = "(\(day.year)|\(day.year % 100))"
        let names = monthNames[day.month - 1].joined(separator: "|")
        let patterns = [
            "\(d)[./-]\(m)[./-]\(y)", "\(m)/\(d)/\(y)", "\(day.year)-0?\(day.month)-0?\(day.day)", "\(d)\\.\(m)\\.",
            "\(d)(st|nd|rd|th|\\.)?\\s*(of\\s+)?(\(names))\\b", "\\b(\(names))\\.?\\s+\(d)(st|nd|rd|th)?",
        ]
        return patterns.contains { has("(?<![0-9])(\($0))(?![0-9])", in: text) }
    }

    /// "within 30 days", "innerhalb von 14 Tagen", "a 30-day period", "binnen zwei Wochen".
    public static func mentions(_ period: FactPeriod, in text: String) -> Bool {
        let counts = (["\(period.count)"] + (countWords[period.count] ?? [])).joined(separator: "|")
        let units = unitWords[period.unit]!.joined(separator: "|")
        return has("(?<![0-9a-z])(\(counts))\\s*-?\\s*(\(units))\\b", in: folded(text))
    }

    private static func folded(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).replacingOccurrences(of: "ß", with: "ss")
    }

    private static func has(_ pattern: String, in text: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }

    private static let monthNames: [[String]] = [
        ["january", "januar", "jan", "janner"], ["february", "februar", "feb"], ["march", "marz", "mar"],
        ["april", "apr"], ["may", "mai"], ["june", "juni", "jun"], ["july", "juli", "jul"], ["august", "aug"],
        ["september", "sept", "sep"], ["october", "oktober", "oct", "okt"], ["november", "nov"], ["december", "dezember", "dec", "dez"],
    ]

    private static let countWords: [Int: [String]] = [
        1: ["one", "a", "an", "ein", "eine", "einem", "einer", "einen"], 2: ["two", "zwei"], 3: ["three", "drei"],
        4: ["four", "vier"], 5: ["five", "funf"], 6: ["six", "sechs"], 7: ["seven", "sieben"], 8: ["eight", "acht"],
        9: ["nine", "neun"], 10: ["ten", "zehn"], 12: ["twelve", "zwolf"], 14: ["fourteen", "vierzehn"],
        21: ["twenty-one", "einundzwanzig"], 28: ["twenty-eight", "achtundzwanzig"], 30: ["thirty", "dreissig"],
    ]

    private static let unitWords: [FactPeriod.Unit: [String]] = [
        .day: ["days?", "calendar days?", "business days?", "working days?", "tagen?", "tage", "kalendertagen?", "werktagen?"],
        .week: ["weeks?", "wochen?"],
        .month: ["months?", "monaten?", "monate", "monats"],
        .year: ["years?", "jahren?", "jahre", "jahres"],
    ]
}
