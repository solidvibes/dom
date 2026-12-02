import Foundation

/// The next day a card asks the owner to act by: the last day to cancel an insurance or contract, a check
/// that is due, a document that expires. Dom only reminds; it never cancels anything.
public struct Deadline: Equatable, Sendable {
    /// Insurances and contracts renew yearly; reminders roll forward at most this many years past the stated end.
    static let rollForwardYears = 2
    static let reminderDaysBefore = 28

    public let day: Day
    /// "Last day to cancel Kestrel car insurance", "Book TÜV", "Passport expires".
    public let title: String

    public init(day: Day, title: String) {
        self.day = day
        self.title = title
    }

    /// The last day to cancel, rolled forward a year at a time until it is today or later.
    private static func renewing(end: Day?, notice: FactPeriod?, today: Day) -> Day? {
        guard let end else { return nil }
        return (0...rollForwardYears).lazy
            .map { lastDayToCancel(end: end.adding(years: $0), notice: notice) }
            .first { $0 >= today }
    }

    static func lastDayToCancel(end: Day, notice: FactPeriod?) -> Day {
        guard let notice else { return end }
        switch notice.unit {
        case .day: return end.adding(days: -notice.count)
        case .week: return end.adding(days: -7 * notice.count)
        case .month: return end.adding(months: -notice.count)
        case .year: return end.adding(years: -notice.count)
        }
    }

    private static func cancelTitle(_ provider: String?, _ what: String) -> String {
        (["Last day to cancel", provider, what].compactMap(\.self)).joined(separator: " ")
    }

    /// "Last day to cancel Kestrel car insurance: 30 Nov 2027".
    public var reminderTitle: String { "\(title): \(day.text)" }

    /// Four weeks before, or today when that has passed; `nil` once the deadline is before today.
    public func reminderDay(today: Day) -> Day? {
        guard day >= today else { return nil }
        return max(day.adding(days: -Self.reminderDaysBefore), today)
    }
}

extension Deadline {
    /// A current card's deadlines in one section, by the field each is recorded under: "Last day to cancel Allianz
    /// insurance (VW Golf)", "Book TÜV (VW Golf)", "Passport expires" (a "Me" card adds no name). Only catalogue
    /// fields make deadlines; a value that doesn't read makes none.
    public static func next(card: Card, slot: CardSlot, today: Day) -> [String: Deadline] {
        guard card.status.isCurrent, let section = slot.section else { return [:] }
        let values = slot.values
        let text = { (key: String?) -> String? in
            if let key, case .text(let text)? = values[key] { text } else { nil }
        }
        let day = { (key: String) -> Day? in
            if case .day(let day)? = values[key] { day } else { nil }
        }
        let suffix = card.title == CardKind.meTitle ? "" : " (\(card.shortTitle))"
        var deadlines: [String: Deadline] = [:]
        for rule in section.deadlines {
            switch rule {
            case .cancel(let end, let notice):
                var period: FactPeriod?
                if case .period(let value)? = values[notice] { period = value }
                deadlines[rule.field] = renewing(end: day(end), notice: period, today: today)
                    .map { Deadline(day: $0, title: cancelTitle(text(section.keyField), section.noun) + suffix) }
            case .due(let field):
                let what = section.instanceField.flatMap(text).map { "\($0) \(section.noun)" } ?? section.noun
                deadlines[rule.field] = day(field).flatMap { $0 >= today ? $0 : nil }
                    .map { Deadline(day: $0, title: "Book \(what)\(suffix)") }
            case .expires(let field):
                deadlines[rule.field] = day(field).flatMap { $0 >= today ? $0 : nil }
                    .map { Deadline(day: $0, title: "\(section.name) expires\(suffix)") }
            }
        }
        return deadlines
    }
}
