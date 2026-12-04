import Foundation

/// A calendar day without a time, written as `YYYY-MM-DD`.
public struct Day: Hashable, Comparable, Sendable, Codable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    private static let calendar = Calendar(identifier: .gregorian)

    public init?(year: Int, month: Int, day: Int) {
        let components = DateComponents(year: year, month: month, day: day)
        guard (1...9999).contains(year), components.isValidDate(in: Self.calendar) else { return nil }
        self.year = year
        self.month = month
        self.day = day
    }

    public init?(string: String) {
        let parts = string.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              parts.allSatisfy({ $0.allSatisfy(\.isASCII) && $0.allSatisfy(\.isNumber) }),
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2])
        else { return nil }
        self.init(year: year, month: month, day: day)
    }

    public init(date: Date, calendar: Calendar = .current) {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        self.year = components.year!
        self.month = components.month!
        self.day = components.day!
    }

    public var dateComponents: DateComponents {
        DateComponents(calendar: Self.calendar, year: year, month: month, day: day)
    }

    public func adding(years: Int) -> Day {
        let date = Self.calendar.date(from: dateComponents)!
        return Day(date: Self.calendar.date(byAdding: .year, value: years, to: date)!, calendar: Self.calendar)
    }

    /// Clamped to the month's end: 31 Dec − 1 month = 30 Nov, 31 Jan + 1 month = 28 Feb.
    public func adding(months: Int) -> Day {
        let date = Self.calendar.date(from: dateComponents)!
        return Day(date: Self.calendar.date(byAdding: .month, value: months, to: date)!, calendar: Self.calendar)
    }

    /// "30 Nov 2027", in English whatever the device's language.
    public var text: String {
        let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        return "\(day) \(months[month - 1]) \(year)"
    }

    /// Months and years clamp to the month's end, like `adding(months:)`.
    public func adding(_ period: FactPeriod) -> Day {
        switch period.unit {
        case .day: adding(days: period.count)
        case .week: adding(days: 7 * period.count)
        case .month: adding(months: period.count)
        case .year: adding(years: period.count)
        }
    }

    public func adding(days: Int) -> Day {
        let date = Self.calendar.date(from: dateComponents)!
        return Day(date: Self.calendar.date(byAdding: .day, value: days, to: date)!, calendar: Self.calendar)
    }

    public var description: String { String(format: "%04d-%02d-%02d", year, month, day) }

    public static func < (lhs: Day, rhs: Day) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let day = Day(string: try container.decode(String.self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a YYYY-MM-DD date")
        }
        self = day
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }
}
