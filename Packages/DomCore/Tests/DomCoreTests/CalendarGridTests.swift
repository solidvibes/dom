import DomCore
import Foundation
import Testing

struct CalendarGridTests {
    static func calendar(firstWeekday: Int) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        calendar.firstWeekday = firstWeekday
        return calendar
    }

    static let sunday = calendar(firstWeekday: 1)
    static let monday = calendar(firstWeekday: 2)

    static func day(_ year: Int, _ month: Int, _ day: Int) -> Day { Day(year: year, month: month, day: day)! }
    static func month(_ year: Int, _ month: Int) -> CalendarMonth { CalendarMonth(year: year, month: month)! }

    @Test func weekStartsOnTheFirstWeekday() {
        // Wednesday 4 November 2026.
        let wednesday = Self.day(2026, 11, 4)
        #expect(CalendarGrid.weekDays(containing: wednesday, calendar: Self.monday).first == Self.day(2026, 11, 2))
        #expect(CalendarGrid.weekDays(containing: wednesday, calendar: Self.sunday).first == Self.day(2026, 11, 1))
        #expect(CalendarGrid.weekDays(containing: Self.day(2026, 11, 1), calendar: Self.monday).first == Self.day(2026, 10, 26))
    }

    @Test func weekOverTheClockChangeHasSevenDays() {
        // Summer time ends on Sunday 25 October 2026.
        let monday = CalendarGrid.weekDays(containing: Self.day(2026, 10, 25), calendar: Self.monday)
        #expect(monday == (19...25).map { Self.day(2026, 10, $0) })
        let sunday = CalendarGrid.weekDays(containing: Self.day(2026, 10, 25), calendar: Self.sunday)
        #expect(sunday == (25...31).map { Self.day(2026, 10, $0) })
    }

    @Test func monthStartingOnTheFirstWeekday() {
        // 1 February 2026 is a Sunday, and February has 28 days.
        let sunday = CalendarGrid.weeks(of: Self.month(2026, 2), calendar: Self.sunday)
        #expect(sunday.count == 4)
        #expect(sunday.first?.first == Self.day(2026, 2, 1))
        #expect(sunday.last?.last == Self.day(2026, 2, 28))
        let monday = CalendarGrid.weeks(of: Self.month(2026, 2), calendar: Self.monday)
        #expect(monday.count == 5)
        #expect(monday.first?.first == Self.day(2026, 1, 26))
    }

    @Test func sixRowMonth() {
        // 1 August 2026 is a Saturday.
        let weeks = CalendarGrid.weeks(of: Self.month(2026, 8), calendar: Self.monday)
        #expect(weeks.count == 6)
        #expect(weeks.allSatisfy { $0.count == 7 })
        #expect(weeks.first?.first == Self.day(2026, 7, 27))
        #expect(weeks.last?.last == Self.day(2026, 9, 6))
    }

    @Test func februaryInALeapYear() {
        let month = Self.month(2028, 2)
        let days = CalendarGrid.weeks(of: month, calendar: Self.monday).flatMap { $0 }
        #expect(month.lastDay == Self.day(2028, 2, 29))
        #expect(days.filter(month.contains).count == 29)
        #expect(days.first == Self.day(2028, 1, 31))
        #expect(!month.contains(Self.day(2028, 3, 1)))
    }

    @Test func nextAndPreviousAcrossTheYear() {
        #expect(Self.month(2026, 12).adding(months: 1) == Self.month(2027, 1))
        #expect(Self.month(2027, 1).adding(months: -1) == Self.month(2026, 12))
        #expect(Self.month(2026, 3).adding(months: -15) == Self.month(2024, 12))
        #expect(CalendarPeriod.month(Self.month(2026, 12)).next() == .month(Self.month(2027, 1)))
        #expect(CalendarPeriod.month(Self.month(2027, 1)).previous() == .month(Self.month(2026, 12)))
        #expect(CalendarPeriod.day(Self.day(2026, 12, 31)).next() == .day(Self.day(2027, 1, 1)))
        #expect(CalendarPeriod.week(Self.day(2026, 12, 30)).next() == .week(Self.day(2027, 1, 6)))
        #expect(CalendarPeriod.week(Self.day(2027, 1, 2)).previous() == .week(Self.day(2026, 12, 26)))
    }

    @Test func periodDays() {
        #expect(CalendarPeriod.day(Self.day(2026, 11, 4)).days(calendar: Self.monday) == [Self.day(2026, 11, 4)])
        #expect(CalendarPeriod.week(Self.day(2026, 11, 4)).days(calendar: Self.monday) == (2...8).map { Self.day(2026, 11, $0) })
        let month = CalendarPeriod.month(Self.month(2026, 11)).days(calendar: Self.monday)
        #expect(month.first == Self.day(2026, 10, 26))
        #expect(month.last == Self.day(2026, 12, 6))
    }

    @Test func windowIsThePeriodAndOneEitherSide() {
        #expect(CalendarPeriod.day(Self.day(2026, 11, 4)).window(calendar: Self.monday) == Self.day(2026, 11, 3)...Self.day(2026, 11, 5))
        #expect(CalendarPeriod.week(Self.day(2026, 11, 4)).window(calendar: Self.monday) == Self.day(2026, 10, 26)...Self.day(2026, 11, 15))
        // October's grid starts on 28 September, December's ends on 3 January.
        let window = CalendarPeriod.month(Self.month(2026, 11)).window(calendar: Self.monday)
        #expect(window == Self.day(2026, 9, 28)...Self.day(2027, 1, 3))
        let shown = CalendarPeriod.month(Self.month(2026, 11)).days(calendar: Self.monday)
        #expect(shown.allSatisfy(window.contains))
    }
}
