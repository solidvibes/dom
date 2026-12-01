import DomCore
import Foundation
import Testing

struct CalendarLayoutTests {
    static let calendar = UpcomingFeedTests.calendar

    static func day(_ day: Int) -> Day { Day(year: 2026, month: 12, day: day)! }

    static func date(_ day: Int, _ hour: Int = 0, minute: Int = 0, second: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute, second: second))!
    }

    private func segment(_ event: CalendarEvent, _ day: Int, row: Int) -> CalendarLayout.BarSegment {
        CalendarLayout.segment(of: event, on: Self.day(day), rowStart: Self.day(row), calendar: Self.calendar)
    }

    @Test func oneDayBar() {
        let event = UpcomingDaysTests.event("Day off", from: Self.date(16), to: Self.date(17), allDay: true)
        #expect(segment(event, 16, row: 14) == .init(continuesBefore: false, continuesAfter: false, showsTitle: true))
    }

    @Test func threeDayBarInsideOneWeek() {
        let event = UpcomingDaysTests.event("Trip", from: Self.date(15), to: Self.date(18), allDay: true)
        #expect(segment(event, 15, row: 14) == .init(continuesBefore: false, continuesAfter: true, showsTitle: true))
        #expect(segment(event, 16, row: 14) == .init(continuesBefore: true, continuesAfter: true, showsTitle: false))
        #expect(segment(event, 17, row: 14) == .init(continuesBefore: true, continuesAfter: false, showsTitle: false))
    }

    @Test func barCrossingTheWeekRowShowsItsTitleAgain() {
        let event = UpcomingDaysTests.event("Trip", from: Self.date(19), to: Self.date(23), allDay: true)
        #expect(segment(event, 20, row: 14) == .init(continuesBefore: true, continuesAfter: true, showsTitle: false))
        #expect(segment(event, 21, row: 21) == .init(continuesBefore: true, continuesAfter: true, showsTitle: true))
        #expect(segment(event, 22, row: 21) == .init(continuesBefore: true, continuesAfter: false, showsTitle: false))
    }

    @Test func allDayEndsAtNextMidnightOrLastSecond() {
        let midnight = UpcomingDaysTests.event("A", from: Self.date(16), to: Self.date(18), allDay: true)
        let lastSecond = UpcomingDaysTests.event("B", from: Self.date(16), to: Self.date(17, 23, minute: 59, second: 59), allDay: true)
        #expect(segment(midnight, 17, row: 14) == segment(lastSecond, 17, row: 14))
        #expect(segment(midnight, 17, row: 14).continuesAfter == false)
    }

    private func lanes(_ spans: [(Int, Int)]) -> [[Int]] {
        CalendarLayout.lanes(spans.map { (start: $0.0, end: $0.1) }).map { [$0.lane, $0.count] }
    }

    @Test func separateBlocksGetOneLaneEach() {
        #expect(lanes([(60, 120), (120, 180), (300, 360)]) == [[0, 1], [0, 1], [0, 1]])
    }

    @Test func twoOverlappingBlocksShareTwoLanes() {
        #expect(lanes([(60, 120), (90, 150)]) == [[0, 2], [1, 2]])
    }

    @Test func aChainIsOneClusterAndTheLastBlockReusesLaneZero() {
        #expect(lanes([(60, 120), (100, 180), (150, 210)]) == [[0, 2], [1, 2], [0, 2]])
    }

    @Test func sameStartPutsTheLongerBlockFirst() {
        #expect(lanes([(60, 90), (60, 180)]) == [[1, 2], [0, 2]])
    }

    @Test func aLaterClusterStartsOverAtLaneZero() {
        #expect(lanes([(60, 120), (90, 150), (400, 460)]) == [[0, 2], [1, 2], [0, 1]])
    }

    @Test func minutesAreWallClock() {
        let sunday = Self.day(1)
        #expect(CalendarLayout.minutes(of: Self.date(1, 9, minute: 30), on: sunday, calendar: Self.calendar) == 570)
        let clockChange = Day(year: 2026, month: 10, day: 25)!
        let threeAM = Self.calendar.date(from: DateComponents(year: 2026, month: 10, day: 25, hour: 3))!
        #expect(CalendarLayout.minutes(of: threeAM, on: clockChange, calendar: Self.calendar) == 180)
    }

    @Test func minutesAreClampedToTheDay() {
        let day = Self.day(16)
        #expect(CalendarLayout.minutes(of: Self.date(15, 22), on: day, calendar: Self.calendar) == 0)
        #expect(CalendarLayout.minutes(of: Self.date(17, 2), on: day, calendar: Self.calendar) == 1440)
        #expect(CalendarLayout.minutes(of: Self.date(17), on: day, calendar: Self.calendar) == 1440)
    }
}
