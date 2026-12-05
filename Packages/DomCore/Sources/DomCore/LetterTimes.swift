import Foundation

/// A time of day printed on a letter, stored as `HH:mm`.
public struct TimeOfDay: Hashable, Comparable, Sendable, Codable, CustomStringConvertible {
    public let hour: Int
    public let minute: Int

    public init?(hour: Int, minute: Int) {
        guard (0..<24).contains(hour), (0..<60).contains(minute) else { return nil }
        self.hour = hour
        self.minute = minute
    }

    /// Only `HH:mm`, as the model is asked to write it.
    public init?(string: String) {
        let parts = string.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, parts.allSatisfy({ $0.count == 2 && $0.allSatisfy { $0.isASCII && $0.isNumber } }),
              let hour = Int(parts[0]), let minute = Int(parts[1])
        else { return nil }
        self.init(hour: hour, minute: minute)
    }

    /// "08:00"
    public var description: String { String(format: "%02d:%02d", hour, minute) }

    /// "8:00", as the owner reads it.
    public var shown: String { String(format: "%d:%02d", hour, minute) }

    /// This time on the day, read in `calendar`.
    public func date(on day: Day, calendar: Calendar) -> Date? {
        calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: hour, minute: minute))
    }

    public static func < (lhs: TimeOfDay, rhs: TimeOfDay) -> Bool {
        (lhs.hour, lhs.minute) < (rhs.hour, rhs.minute)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let time = TimeOfDay(string: try container.decode(String.self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not an HH:mm time")
        }
        self = time
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }
}

/// Whether a letter prints an appointment's start and end next to its day (English or German), so a time the model
/// made up never reaches the calendar.
public enum LetterTimes {
    /// Both times on the day's line or in its sentence. Lines about opening, office or service hours never count.
    public static func mentions(start: TimeOfDay, end: TimeOfDay, near day: Day, in text: String) -> Bool {
        segments(of: text).contains { LetterDates.mentions(day, in: $0) && times(in: $0).isSuperset(of: [start, end]) }
    }

    /// The lines without service hours, and the sentences they make (a blank line ends one).
    static func segments(of text: String) -> [String] {
        let lines = text.components(separatedBy: .newlines).filter { line in
            let folded = LetterDates.folded(line)
            return !serviceHours.contains { folded.contains($0) }
        }
        let sentences = lines.split { $0.trimmingCharacters(in: .whitespaces).isEmpty }.flatMap { paragraph in
            let joined = paragraph.joined(separator: " ")
            let range = NSRange(joined.startIndex..., in: joined)
            let marked = sentenceEnd.stringByReplacingMatches(in: joined, range: range, withTemplate: "\n")
            return marked.components(separatedBy: "\n")
        }
        return lines + sentences
    }

    /// Every time printed in the text: "8:00", "8.00 Uhr", "8 Uhr", "8–12 Uhr", "8 bis 12 Uhr", "zwischen 8 und 12 Uhr",
    /// "8am", "2:30 pm". A bare "8" is not a time.
    static func times(in text: String) -> Set<TimeOfDay> {
        let text = LetterDates.folded(text)
        let range = NSRange(text.startIndex..., in: text)
        func number(_ match: NSTextCheckingResult, _ group: Int) -> Int? {
            Range(match.range(at: group), in: text).flatMap { Int(text[$0]) }
        }
        var found = Set<TimeOfDay>()
        for pattern in [uhrRange, between] {
            for match in pattern.matches(in: text, range: range) {
                found.formUnion([
                    number(match, 1).flatMap { TimeOfDay(hour: $0, minute: number(match, 2) ?? 0) },
                    number(match, 3).flatMap { TimeOfDay(hour: $0, minute: number(match, 4) ?? 0) },
                ].compactMap(\.self))
            }
        }
        for pattern in [uhr, colon] {
            for match in pattern.matches(in: text, range: range) {
                if let time = number(match, 1).flatMap({ TimeOfDay(hour: $0, minute: number(match, 2) ?? 0) }) { found.insert(time) }
            }
        }
        for match in twelveHour.matches(in: text, range: range) {
            guard let hour = number(match, 1), (1...12).contains(hour),
                  let isPM = Range(match.range(at: 3), in: text).map({ text[$0] == "p" })
            else { continue }
            if let time = TimeOfDay(hour: hour % 12 + (isPM ? 12 : 0), minute: number(match, 2) ?? 0) { found.insert(time) }
        }
        return found
    }

    private static let serviceHours = ["sprechzeit", "offnungszeit", "servicezeit", "erreichbar", "opening hours", "office hours"]

    private static let time = #"(\d{1,2})(?:[:.](\d{2}))?"#
    private static let start = #"(?<![\d.:,])"#
    // The patterns are literals in this file, so these never fail.
    private static let uhrRange = try! NSRegularExpression(pattern: start + time + #"\s*(?:-|–|—|bis)\s*"# + time + #"\s*uhr(?![a-z])"#)
    private static let between = try! NSRegularExpression(pattern: #"zwischen\s+"# + time + #"\s+und\s+"# + time + #"\s*uhr(?![a-z])"#)
    private static let uhr = try! NSRegularExpression(pattern: start + time + #"\s*uhr(?![a-z])"#)
    private static let colon = try! NSRegularExpression(pattern: start + #"(\d{1,2}):(\d{2})(?![\d:])(?!\s*[ap]\.?m(?![a-z]))"#)
    private static let twelveHour = try! NSRegularExpression(pattern: start + #"(\d{1,2})(?::(\d{2}))?\s*([ap])\.?m\.?(?![a-z])"#)
    /// A full stop, question or exclamation mark after a letter or a year, not a short number, so "9.12." and "8.00"
    /// stay whole.
    private static let sentenceEnd = try! NSRegularExpression(pattern: #"(?<=(?:[\p{L})]|(?<!\d)\d{4})[.!?])\s+"#)
}
