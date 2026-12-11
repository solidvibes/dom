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

    /// The first whole date written in the text: "17.12.2026", "17.12.26", "2026-12-17", "17. Dezember 2026",
    /// "December 17, 2026". Month names come from Dom's own German and English table, never the device's language.
    /// `nil` without a year, and for "17/12/2026" or "12/17/2026", whose order can't be told.
    public static func day(in text: String) -> Day? {
        days(in: text).first
    }

    /// Every whole date written in the text (see `day(in:)`), in reading order.
    public static func days(in text: String) -> [Day] {
        let text = folded(text) as NSString
        let all = NSRange(location: 0, length: text.length)
        let found = dayPatterns.flatMap { pattern in
            pattern.expression.matches(in: text as String, range: all).map { (match: $0, order: pattern.order) }
        }
        return found.sorted(by: { $0.match.range.location < $1.match.range.location }).compactMap { match, order in
            func part(_ index: Int) -> String { text.substring(with: match.range(at: index + 1)) }
            guard let day = Int(part(order.day)), let month = Int(part(order.month)) ?? self.month(part(order.month)),
                  var year = Int(part(order.year)) else { return nil }
            if part(order.year).count == 2 { year += 2000 }
            return Day(year: year, month: month, day: day)
        }
    }

    private static func month(_ name: String) -> Int? {
        monthNames.firstIndex { $0.contains(name) }.map { $0 + 1 }
    }

    private static let monthPattern = monthNames.flatMap { $0 }.sorted { $0.count > $1.count }.joined(separator: "|")
    private static let space = "[ \\u00a0\\u202f]"
    /// Which capture group holds the day, the month and the year.
    private typealias Order = (day: Int, month: Int, year: Int)
    // The patterns are literals in this file, so these never fail.
    private static let dayPatterns: [(expression: NSRegularExpression, order: Order)] = [
        ("(?<![0-9.])([0-9]{1,2})\\.\(space)?([0-9]{1,2})\\.\(space)?([0-9]{4}|[0-9]{2})(?![0-9])", (0, 1, 2)),
        ("(?<![0-9])([0-9]{4})-([0-9]{2})-([0-9]{2})(?![0-9])", (2, 1, 0)),
        ("(?<![0-9])([0-9]{1,2})(?:st|nd|rd|th|\\.)?\(space)*(?:of\(space)+)?(\(monthPattern))(?![a-z])\\.?\(space)+([0-9]{4})(?![0-9])", (0, 1, 2)),
        ("(?<![a-z])(\(monthPattern))(?![a-z])\\.?\(space)+([0-9]{1,2})(?:st|nd|rd|th)?,?\(space)+([0-9]{4})(?![0-9])", (1, 0, 2)),
    ].map { (try! NSRegularExpression(pattern: $0.0), $0.1) }

    static func folded(_ text: String) -> String {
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

    static let countWords: [Int: [String]] = [
        1: ["one", "a", "an", "ein", "eine", "eines", "einem", "einer", "einen"], 2: ["two", "zwei"], 3: ["three", "drei"],
        4: ["four", "vier"], 5: ["five", "funf"], 6: ["six", "sechs"], 7: ["seven", "sieben"], 8: ["eight", "acht"],
        9: ["nine", "neun"], 10: ["ten", "zehn"], 12: ["twelve", "zwolf"], 14: ["fourteen", "vierzehn"],
        21: ["twenty-one", "einundzwanzig"], 28: ["twenty-eight", "achtundzwanzig"], 30: ["thirty", "dreissig"],
    ]

    static let unitWords: [FactPeriod.Unit: [String]] = [
        .day: ["days?", "calendar days?", "business days?", "working days?", "tagen?", "tage", "kalendertagen?", "werktagen?"],
        .week: ["weeks?", "wochen?"],
        .month: ["months?", "monaten?", "monate", "monats"],
        .year: ["years?", "jahren?", "jahre", "jahres"],
    ]
}
