import DomCore
import Foundation
import Testing

struct EventDraftTests {
    static let calendar = UpcomingFeedTests.calendar

    static func day(_ day: Int) -> Day { Day(year: 2026, month: 12, day: day)! }

    static func date(_ day: Int, _ hour: Int = 0, minute: Int = 0, second: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute, second: second))!
    }

    private func new(_ day: Int, hour: Int? = nil, now: Date) -> EventDraft {
        EventDraft.new(on: Self.day(day), hour: hour, now: now, calendar: Self.calendar, calendarID: "home")
    }

    private func timed(_ start: Date, _ end: Date, title: String = "Dentist") -> EventDraft {
        EventDraft(title: title, isAllDay: false, start: start, end: end, calendarID: "home")
    }

    private func allDay(_ start: Date, _ end: Date, title: String = "Trip") -> EventDraft {
        EventDraft(title: title, isAllDay: true, start: start, end: end, calendarID: "home")
    }

    // MARK: new

    @Test func newTodayStartsAtTheNextFullHour() {
        let draft = new(15, now: Self.date(15, 14, minute: 20))
        #expect(draft.start == Self.date(15, 15))
        #expect(draft.end == Self.date(15, 16))
        #expect(!draft.isAllDay)
        #expect(draft.calendarID == "home")
    }

    @Test func newTodayLateStaysOnThatDay() {
        let draft = new(15, now: Self.date(15, 23, minute: 30))
        #expect(draft.start == Self.date(15, 23))
        #expect(draft.end == Self.date(16))
    }

    @Test func newOnAnotherDayStartsAtNine() {
        let draft = new(18, now: Self.date(15, 14, minute: 20))
        #expect(draft.start == Self.date(18, 9))
        #expect(draft.end == Self.date(18, 10))
    }

    @Test func newAtAnHour() {
        let draft = new(18, hour: 18, now: Self.date(15, 14, minute: 20))
        #expect(draft.start == Self.date(18, 18))
        #expect(draft.end == Self.date(18, 19))
    }

    @Test func newAllDayIsThatDayOnly() {
        let draft = EventDraft.allDay(on: Self.day(18), calendar: Self.calendar, calendarID: "home")
        #expect(draft.isAllDay)
        #expect(draft.firstDay(calendar: Self.calendar) == Self.day(18))
        #expect(draft.lastDay(calendar: Self.calendar) == Self.day(18))
    }

    // MARK: moving and all-day

    @Test func movingStartKeepsTheLength() {
        let draft = timed(Self.date(15, 10), Self.date(15, 11, minute: 30)).movingStart(to: Self.date(17, 8), calendar: Self.calendar)
        #expect(draft.start == Self.date(17, 8))
        #expect(draft.end == Self.date(17, 9, minute: 30))
    }

    @Test func movingStartKeepsAllDayDays() {
        let draft = allDay(Self.date(5), Self.date(8)).movingStart(to: Self.date(20, 9), calendar: Self.calendar)
        #expect(draft.start == Self.date(20))
        #expect(draft.firstDay(calendar: Self.calendar) == Self.day(20))
        #expect(draft.lastDay(calendar: Self.calendar) == Self.day(22))
    }

    @Test func allDayOnKeepsTheDays() {
        let draft = timed(Self.date(15, 10), Self.date(16, 11)).settingAllDay(true, calendar: Self.calendar)
        #expect(draft.isAllDay)
        #expect(draft.start == Self.date(15))
        #expect(draft.lastDay(calendar: Self.calendar) == Self.day(16))
    }

    @Test func allDayOffKeepsTheDaysAtNineToTen() {
        let draft = allDay(Self.date(5), Self.date(8)).settingAllDay(false, calendar: Self.calendar)
        #expect(!draft.isAllDay)
        #expect(draft.start == Self.date(5, 9))
        #expect(draft.end == Self.date(7, 10))
    }

    @Test func oneDayAllDayOffIsNineToTen() {
        let draft = allDay(Self.date(5), Self.date(6)).settingAllDay(false, calendar: Self.calendar)
        #expect(draft.start == Self.date(5, 9))
        #expect(draft.end == Self.date(5, 10))
    }

    @Test func settingTheLastDay() {
        let draft = allDay(Self.date(5), Self.date(6)).settingLastDay(Self.day(9), calendar: Self.calendar)
        #expect(draft.lastDay(calendar: Self.calendar) == Self.day(9))
    }

    // MARK: problem

    @Test func blankTitleIsAProblem() {
        #expect(timed(Self.date(15, 10), Self.date(15, 11), title: "").problem(calendar: Self.calendar) == .noTitle)
        #expect(timed(Self.date(15, 10), Self.date(15, 11), title: "  \n").problem(calendar: Self.calendar) == .noTitle)
        #expect(timed(Self.date(15, 10), Self.date(15, 11)).problem(calendar: Self.calendar) == nil)
    }

    @Test func timedEndNotAfterStartIsAProblem() {
        #expect(timed(Self.date(15, 10), Self.date(15, 10)).problem(calendar: Self.calendar) == .endsBeforeStart)
        #expect(timed(Self.date(15, 10), Self.date(15, 9)).problem(calendar: Self.calendar) == .endsBeforeStart)
    }

    @Test func allDayDaysProblem() {
        #expect(allDay(Self.date(15), Self.date(16)).problem(calendar: Self.calendar) == nil)
        #expect(allDay(Self.date(15), Self.date(14)).problem(calendar: Self.calendar) == .endsBeforeStart)
    }

    // MARK: EventKit dates

    @Test func lastDayReadsBothAllDayEnds() {
        #expect(allDay(Self.date(5), Self.date(8)).lastDay(calendar: Self.calendar) == Self.day(7))
        #expect(allDay(Self.date(5), Self.date(7, 23, minute: 59, second: 59)).lastDay(calendar: Self.calendar) == Self.day(7))
    }

    @Test func ekDates() {
        let allDayDates = allDay(Self.date(5), Self.date(8)).ekDates(calendar: Self.calendar)
        #expect(allDayDates.start == Self.date(5))
        #expect(allDayDates.end == Self.date(7))
        let timedDates = timed(Self.date(15, 10), Self.date(15, 11)).ekDates(calendar: Self.calendar)
        #expect(timedDates.start == Self.date(15, 10))
        #expect(timedDates.end == Self.date(15, 11))
    }

    // MARK: repeat and alert

    @Test func repeatFromARule() {
        #expect(EventRepeat.from(frequency: .weekly, interval: 1, hasEnd: false, hasDays: false) == .weekly)
        #expect(EventRepeat.from(frequency: .weekly, interval: 2, hasEnd: false, hasDays: false) == .custom)
        #expect(EventRepeat.from(frequency: .daily, interval: 1, hasEnd: true, hasDays: false) == .custom)
        #expect(EventRepeat.from(frequency: .weekly, interval: 1, hasEnd: false, hasDays: true) == .custom)
    }

    @Test func alertFromOffsets() {
        #expect(EventAlert.from(offsets: [], isAllDay: false) == (.none, false))
        #expect(EventAlert.from(offsets: [-900], isAllDay: false) == (.offset(-900), false))
        #expect(EventAlert.from(offsets: [-900, -3600], isAllDay: false) == (.offset(-900), true))
        #expect(EventAlert.from(offsets: [-123], isAllDay: false) == (.custom(-123), false))
        #expect(EventAlert.from(offsets: [32400], isAllDay: true) == (.offset(32400), false))
        #expect(EventAlert.from(offsets: [-54000], isAllDay: true) == (.offset(-54000), false))
    }

    @Test func flippingAllDayRemapsTheAlert() {
        var timedDraft = timed(Self.date(15, 10), Self.date(15, 11))
        timedDraft.alert = .offset(-900)
        #expect(timedDraft.settingAllDay(true, calendar: Self.calendar).alert == .offset(32400))
        timedDraft.alert = .offset(-86400)
        #expect(timedDraft.settingAllDay(true, calendar: Self.calendar).alert == .offset(-54000))
        timedDraft.alert = .custom(-123)
        #expect(timedDraft.settingAllDay(true, calendar: Self.calendar).alert == EventAlert.none)
        var allDayDraft = allDay(Self.date(5), Self.date(6))
        allDayDraft.alert = .offset(32400)
        #expect(allDayDraft.settingAllDay(false, calendar: Self.calendar).alert == .offset(0))
        allDayDraft.alert = .offset(-572400)
        #expect(allDayDraft.settingAllDay(false, calendar: Self.calendar).alert == .offset(-86400))
        allDayDraft.alert = .none
        #expect(allDayDraft.settingAllDay(false, calendar: Self.calendar).alert == EventAlert.none)
    }

    // MARK: spans

    @Test func deleteSpans() {
        #expect(EventSpanChoice.forDelete(isRepeating: false) == [.thisEvent])
        #expect(EventSpanChoice.forDelete(isRepeating: true) == [.thisEvent, .futureEvents])
    }

    @Test func saveSpans() {
        #expect(EventSpanChoice.forSave(isRepeating: false, repeatChanged: true, calendarChanged: true) == [])
        #expect(EventSpanChoice.forSave(isRepeating: true, repeatChanged: false, calendarChanged: false) == [.thisEvent, .futureEvents])
        #expect(EventSpanChoice.forSave(isRepeating: true, repeatChanged: true, calendarChanged: false) == [.futureEvents])
        #expect(EventSpanChoice.forSave(isRepeating: true, repeatChanged: false, calendarChanged: true) == [.futureEvents])
    }
}
