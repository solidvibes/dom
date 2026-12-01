import Foundation

/// A month of the Gregorian calendar, as the Month view shows it.
public struct CalendarMonth: Hashable, Sendable {
    public let year: Int
    public let month: Int

    public init(containing day: Day) {
        year = day.year
        month = day.month
    }

    public init?(year: Int, month: Int) {
        guard let first = Day(year: year, month: month, day: 1) else { return nil }
        self.init(containing: first)
    }

    public var firstDay: Day { Day(year: year, month: month, day: 1)! }
    public var lastDay: Day { adding(months: 1).firstDay.adding(days: -1) }

    public func adding(months: Int) -> CalendarMonth {
        let index = year * 12 + (month - 1) + months
        return CalendarMonth(containing: Day(year: index / 12, month: index % 12 + 1, day: 1)!)
    }

    public func contains(_ day: Day) -> Bool { day.year == year && day.month == month }
}

/// Weeks and month grids. The calendar must be Gregorian, like `Day`; it gives the first weekday.
public enum CalendarGrid {
    /// The seven days of the week `day` is in, from the calendar's first weekday.
    public static func weekDays(containing day: Day, calendar: Calendar) -> [Day] {
        let weekday = calendar.component(.weekday, from: day.start(in: calendar))
        let first = day.adding(days: -((weekday - calendar.firstWeekday + 7) % 7))
        return (0..<7).map { first.adding(days: $0) }
    }

    /// Four to six rows of seven days. Days of the months before and after fill the first and last rows.
    public static func weeks(of month: CalendarMonth, calendar: Calendar) -> [[Day]] {
        var weeks = [weekDays(containing: month.firstDay, calendar: calendar)]
        while let last = weeks.last?.last, last < month.lastDay {
            weeks.append(weekDays(containing: last.adding(days: 1), calendar: calendar))
        }
        return weeks
    }
}

/// What Day, Week or Month shows.
public enum CalendarPeriod: Hashable, Sendable {
    case day(Day)
    /// The week this day is in.
    case week(Day)
    case month(CalendarMonth)

    public func next() -> CalendarPeriod { moved(by: 1) }
    public func previous() -> CalendarPeriod { moved(by: -1) }

    private func moved(by step: Int) -> CalendarPeriod {
        switch self {
        case .day(let day): .day(day.adding(days: step))
        case .week(let day): .week(day.adding(days: 7 * step))
        case .month(let month): .month(month.adding(months: step))
        }
    }

    /// The days on screen: one, a week, or the month's whole grid.
    public func days(calendar: Calendar) -> [Day] {
        switch self {
        case .day(let day): [day]
        case .week(let day): CalendarGrid.weekDays(containing: day, calendar: calendar)
        case .month(let month): CalendarGrid.weeks(of: month, calendar: calendar).flatMap { $0 }
        }
    }

    /// The days to read: this period and one either side, so the next swipe shows at once.
    public func window(calendar: Calendar) -> ClosedRange<Day> {
        previous().days(calendar: calendar).first!...next().days(calendar: calendar).last!
    }
}

extension Day {
    /// Midnight at the start of this day, in the calendar's time zone.
    public func start(in calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }
}
