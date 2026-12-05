import DomCore
import Foundation
import Synchronization
import Testing

struct UpcomingDaysTests {
    static let calendar = UpcomingFeedTests.calendar
    static let gb = Locale(identifier: "en_GB")

    /// Tuesday 15 December 2026.
    static let today = day(15)
    static let week = day(14)...day(20)

    static func day(_ day: Int, month: Int = 12) -> Day { Day(year: 2026, month: month, day: day)! }

    static func date(_ day: Int, _ hour: Int = 0, minute: Int = 0, second: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute, second: second))!
    }

    static func event(
        _ title: String, from start: Date, to end: Date, allDay: Bool = false, id: String? = nil, notes: String? = nil
    ) -> CalendarEvent {
        CalendarEvent(
            externalID: id ?? "e-\(title)", title: title, start: start, end: end, isAllDay: allDay, calendarTitle: "Home",
            notes: notes
        )
    }

    static func reminder(_ title: String, _ day: Day?, dom: Bool = false, notes: String? = nil) -> ReminderItem {
        ReminderItem(id: "r-\(title)", title: title, dueDay: day, listTitle: dom ? "Dom" : "Reminders", isInDomList: dom, notes: notes)
    }

    static func build(
        events: [CalendarEvent] = [], reminders: [ReminderItem] = [], birthdays: [Birthday] = [], range: ClosedRange<Day> = week
    ) -> UpcomingDays {
        UpcomingDays.build(events: events, reminders: reminders, birthdays: birthdays, range: range, today: today, calendar: calendar)
    }

    static func titles(_ days: UpcomingDays, _ day: Int) -> [String] { days.items(on: Self.day(day)).map(\.title) }

    @Test func aDeadlineReminderDoesntHideTheLettersEvent() {
        let id = DocumentID(hex: String(repeating: "ab", count: 32))!
        let deadline = Self.reminder(
            "Book TÜV: 1 Mar 2036", Self.day(16), dom: true, notes: "Report.pdf\n\(DomLink.deadlineURL(for: id).absoluteString)"
        )
        let event = Self.event(
            "Pay TÜV Süd", from: Self.date(16), to: Self.date(17), allDay: true,
            notes: "Report.pdf\n\(DomLink.url(for: id).absoluteString)"
        )
        #expect(Self.titles(Self.build(events: [event], reminders: [deadline]), 16) == ["Book TÜV: 1 Mar 2036", "Pay TÜV Süd"])
        let toDo = Self.reminder("Pay TÜV Süd", Self.day(16), dom: true, notes: "Report.pdf\n\(DomLink.url(for: id).absoluteString)")
        #expect(Self.titles(Self.build(events: [event], reminders: [toDo]), 16) == ["Pay TÜV Süd"])
    }

    @Test func multiDayAllDayEventEndingAtMidnight() {
        let trip = Self.event("Trip", from: Self.date(16), to: Self.date(19), allDay: true)
        let days = Self.build(events: [trip])
        #expect([15, 16, 17, 18, 19].map { Self.titles(days, $0) } == [[], ["Trip"], ["Trip"], ["Trip"], []])
        #expect(days.items(on: Self.day(17)).first?.time == nil)
    }

    @Test func multiDayAllDayEventEndingAtTheLastSecond() {
        let trip = Self.event("Trip", from: Self.date(16), to: Self.date(18, 23, minute: 59, second: 59), allDay: true)
        let days = Self.build(events: [trip])
        #expect([15, 16, 17, 18, 19].map { Self.titles(days, $0) } == [[], ["Trip"], ["Trip"], ["Trip"], []])
    }

    @Test func multiDayEventOnlyInsideTheRange() {
        let trip = Self.event("Trip", from: Self.date(10), to: Self.date(16), allDay: true)
        let days = Self.build(events: [trip])
        #expect(Self.titles(days, 14) == ["Trip"])
        #expect(Self.titles(days, 15) == ["Trip"])
        #expect(days.byDay.keys.sorted() == [Self.day(14), Self.day(15)])
    }

    @Test func timedEventOverMidnight() {
        let party = Self.event("Party", from: Self.date(16, 23), to: Self.date(17, 1))
        let days = Self.build(events: [party])
        #expect(Self.titles(days, 16) == ["Party"])
        #expect(Self.titles(days, 17) == ["Party"])
        #expect(days.items(on: Self.day(16)).first?.time == Self.date(16, 23))
        #expect(days.items(on: Self.day(17)).first?.time == nil)
    }

    @Test func eventEndingAtMidnightStaysOnItsFirstDay() {
        let late = Self.event("Late", from: Self.date(16, 22), to: Self.date(17))
        let days = Self.build(events: [late])
        #expect(Self.titles(days, 16) == ["Late"])
        #expect(Self.titles(days, 17).isEmpty)
    }

    @Test func zeroLengthEventSitsOnItsStartDay() {
        let ping = Self.event("Ping", from: Self.date(16, 9), to: Self.date(16, 9))
        let midnight = Self.event("Midnight", from: Self.date(17), to: Self.date(17))
        let days = Self.build(events: [ping, midnight])
        #expect(Self.titles(days, 16) == ["Ping"])
        #expect(Self.titles(days, 17) == ["Midnight"])
    }

    @Test func repeatingEventHasOneIDPerOccurrence() {
        let monday = Self.event("Yoga", from: Self.date(14, 18), to: Self.date(14, 19), id: "yoga")
        let thursday = Self.event("Yoga", from: Self.date(17, 18), to: Self.date(17, 19), id: "yoga")
        let days = Self.build(events: [monday, thursday])
        let ids = [14, 17].compactMap { days.items(on: Self.day($0)).first?.id }
        #expect(ids.count == 2)
        #expect(Set(ids).count == 2)
    }

    @Test func domToDoHidesItsEvent() {
        let id = DocumentID(hex: String(repeating: "ab", count: 32))!
        let notes = "Bill.pdf\n\(DomLink.url(for: id).absoluteString)"
        let days = Self.build(
            events: [Self.event("Pay Lichtwerke", from: Self.date(16), to: Self.date(17), allDay: true, notes: notes)],
            reminders: [Self.reminder("Pay Lichtwerke", Self.day(16), dom: true, notes: notes)]
        )
        #expect(Self.titles(days, 16) == ["Pay Lichtwerke"])
        guard case .reminder = days.items(on: Self.day(16)).first?.kind else { Issue.record("the reminder should show"); return }
    }

    @Test func aLettersTimedEventShowsNextToItsReminder() {
        let id = DocumentID(hex: String(repeating: "ab", count: 32))!
        let notes = "Chimney.pdf\n\(DomLink.url(for: id).absoluteString)"
        let days = Self.build(
            events: [Self.event("Chimney sweep", from: Self.date(17, 8), to: Self.date(17, 12), notes: notes)],
            reminders: [Self.reminder("Chimney sweep", Self.day(16), dom: true, notes: notes)]
        )
        #expect(Self.titles(days, 16) == ["Chimney sweep"])
        #expect(Self.titles(days, 17) == ["Chimney sweep"])
        guard case .event = days.items(on: Self.day(17)).first?.kind else { Issue.record("the event should show"); return }
    }

    @Test func overdueReminderOnItsOwnDayAndInOverdue() {
        let days = Self.build(
            reminders: [Self.reminder("Car service", Self.day(14)), Self.reminder("Old", Self.day(1)), Self.reminder("Undated", nil, dom: true)]
        )
        #expect(Self.titles(days, 14) == ["Car service"])
        #expect(days.overdue.map(\.title) == ["Old", "Car service"])
        #expect(days.byDay.values.joined().allSatisfy { $0.title != "Undated" })
    }

    @Test func birthdayInRange() {
        let mia = Birthday(contactID: "m", name: "Mia Example", month: 12, day: 18, year: 1992)
        let days = Self.build(birthdays: [mia, Birthday(contactID: "o", name: "Out", month: 12, day: 25)])
        #expect(Self.titles(days, 18) == ["Mia Example"])
        guard case .birthday(_, let turns) = days.items(on: Self.day(18)).first?.kind else { Issue.record("not a birthday"); return }
        #expect(turns == 34)
        #expect(days.byDay.count == 1)
    }

    @Test func orderIsAllDayThenByTimeThenTitle() {
        let days = Self.build(events: [
            Self.event("Dinner", from: Self.date(16, 19), to: Self.date(16, 21)),
            Self.event("Standup", from: Self.date(16, 9), to: Self.date(16, 10)),
            Self.event("Holiday", from: Self.date(16), to: Self.date(17), allDay: true),
            Self.event("Anniversary", from: Self.date(16), to: Self.date(17), allDay: true),
        ])
        #expect(Self.titles(days, 16) == ["Anniversary", "Holiday", "Standup", "Dinner"])
    }

    @Test func sectionsAreRelativeToToday() {
        let days = Self.build(reminders: [Self.reminder("Now", Self.day(15)), Self.reminder("Soon", Self.day(18))], range: Self.day(14)...Self.day(25))
        #expect(days.items(on: Self.day(15)).first?.section == .today)
        #expect(days.items(on: Self.day(18)).first?.section == .thisWeek)
    }

    @Test func marksAreCappedAtThreeInOrder() {
        let days = Self.build(
            events: [
                Self.event("Standup", from: Self.date(16, 9), to: Self.date(16, 10)),
                Self.event("Dinner", from: Self.date(16, 19), to: Self.date(16, 21)),
            ],
            reminders: [Self.reminder("Pay", Self.day(16), dom: true)],
            birthdays: [Birthday(contactID: "m", name: "Mia", month: 12, day: 16)]
        )
        let items = days.items(on: Self.day(16))
        #expect(UpcomingDays.marks(for: items) == [.domToDo, .other, .other])
        #expect(UpcomingDays.marks(for: items.filter { $0.title != "Dinner" }) == [.domToDo, .other, .birthday])
        #expect(UpcomingDays.marks(for: []).isEmpty)
    }

    @Test func coveredDaysOfAnEvent() {
        func covered(_ event: CalendarEvent) -> ClosedRange<Day> { UpcomingDays.coveredDays(of: event, calendar: Self.calendar) }
        let oneDay = Self.event("A", from: Self.date(16, 9), to: Self.date(16, 10))
        #expect(covered(oneDay) == Self.day(16)...Self.day(16))
        let noLength = Self.event("B", from: Self.date(16, 9), to: Self.date(16, 9))
        #expect(covered(noLength) == Self.day(16)...Self.day(16))
        let toMidnight = Self.event("C", from: Self.date(16), to: Self.date(19), allDay: true)
        #expect(covered(toMidnight) == Self.day(16)...Self.day(18))
        let toLastSecond = Self.event("D", from: Self.date(16), to: Self.date(18, 23, minute: 59, second: 59), allDay: true)
        #expect(covered(toLastSecond) == Self.day(16)...Self.day(18))
        let overMidnight = Self.event("E", from: Self.date(16, 22), to: Self.date(17, 2))
        #expect(covered(overMidnight) == Self.day(16)...Self.day(17))
    }

    @Test func spokenLabels() {
        func label(_ day: Day, _ titles: [String]) -> String {
            let items = titles.map { Self.build(reminders: [Self.reminder($0, day)]).items(on: day)[0] }
            return UpcomingDays.spokenLabel(day: day, items: items, today: Self.today, calendar: Self.calendar, locale: Self.gb)
        }
        #expect(label(Self.day(17), []) == "Thursday 17 December. Nothing on this day.")
        #expect(label(Self.today, ["Pay Lichtwerke"]) == "Today, Tuesday 15 December. 1 thing: Pay Lichtwerke.")
        #expect(label(Self.today, ["Pay Lichtwerke", "Team lunch"]) == "Today, Tuesday 15 December. 2 things: Pay Lichtwerke, Team lunch.")
        #expect(label(Self.day(16), ["A", "B", "C", "D", "E"]) == "Wednesday 16 December. 5 things: A, B, C, and 2 more.")
        let past = Self.build(reminders: [Self.reminder("Renew passport", Self.day(10))], range: Self.day(8)...Self.day(20)).items(on: Self.day(10))
        #expect(
            UpcomingDays.spokenLabel(day: Self.day(10), items: past, today: Self.today, calendar: Self.calendar, locale: Self.gb)
                == "Thursday 10 December. 1 thing: Renew passport."
        )
    }

    @Test func spokenLabelPutsOverdueFirst() {
        let days = Self.build(
            events: [Self.event("Team lunch", from: Self.date(15, 12), to: Self.date(15, 13))],
            reminders: [Self.reminder("Renew passport", Self.day(10)), Self.reminder("Pay Lichtwerke", Self.day(12)), Self.reminder("Call", Self.today)]
        )
        let items = days.calendarItems(on: Self.today, today: Self.today)
        #expect(
            UpcomingDays.spokenLabel(day: Self.today, items: items, today: Self.today, calendar: Self.calendar, locale: Self.gb)
                == "Today, Tuesday 15 December. 2 overdue: Renew passport, Pay Lichtwerke. 2 things: Call, Team lunch."
        )
        let onlyOverdue = days.calendarItems(on: Self.today, today: Self.today).filter { $0.isOverdue(today: Self.today) }
        #expect(
            UpcomingDays.spokenLabel(day: Self.today, items: onlyOverdue, today: Self.today, calendar: Self.calendar, locale: Self.gb)
                == "Today, Tuesday 15 December. 2 overdue: Renew passport, Pay Lichtwerke."
        )
    }

    @Test func overdueRemindersMoveToTodayAndLeaveTheirOldDay() {
        let days = Self.build(reminders: [Self.reminder("Renew passport", Self.day(10)), Self.reminder("Call", Self.today)], range: Self.day(8)...Self.day(20))
        #expect(days.calendarItems(on: Self.today, today: Self.today).map(\.title) == ["Renew passport", "Call"])
        #expect(days.calendarItems(on: Self.day(10), today: Self.today).isEmpty)
        #expect(days.items(on: Self.day(10)).map(\.title) == ["Renew passport"])
    }

    @Test func aPastDayKeepsItsEventsAndBirthdays() {
        let days = Self.build(
            events: [Self.event("Dentist", from: Self.date(10, 9), to: Self.date(10, 10))],
            reminders: [Self.reminder("Renew passport", Self.day(10))],
            birthdays: [Birthday(contactID: "m", name: "Mia", month: 12, day: 10)], range: Self.day(8)...Self.day(20)
        )
        #expect(days.calendarItems(on: Self.day(10), today: Self.today).map(\.title) == ["Mia", "Dentist"])
    }

    @Test func laterDaysAreAsTheyAre() {
        let days = Self.build(reminders: [Self.reminder("Pay", Self.day(17))])
        #expect(days.calendarItems(on: Self.day(17), today: Self.today) == days.items(on: Self.day(17)))
    }

    @Test func loadAsksForTheWholeRange() async {
        let source = RecordingCalendar()
        let birthdays = FakeBirthdays(access: .full, found: [Birthday(contactID: "m", name: "Mia", month: 12, day: 16)])
        let days = await UpcomingDays.load(
            range: Self.week, source: source, birthdays: birthdays, showsBirthdays: true, now: Self.date(15, 10), calendar: Self.calendar
        )
        #expect(source.asked?.from == Self.date(14))
        #expect(source.asked?.to == Self.date(21))
        #expect(source.remindersBefore == Self.date(21))
        #expect(Self.titles(days, 16) == ["Mia"])
    }

    @Test func loadSkipsBirthdaysWhenSwitchedOff() async {
        let birthdays = FakeBirthdays(access: .full, found: [Birthday(contactID: "m", name: "Mia", month: 12, day: 16)])
        let days = await UpcomingDays.load(
            range: Self.week, source: RecordingCalendar(), birthdays: birthdays, showsBirthdays: false, now: Self.date(15, 10),
            calendar: Self.calendar
        )
        #expect(days.byDay.isEmpty)
    }
}

final class RecordingCalendar: CalendarReading {
    private struct State {
        var asked: (from: Date, to: Date)?
        var remindersBefore: Date?
    }

    let access = ToDoAccess(reminders: true, calendar: true)
    private let state = Mutex(State())

    var asked: (from: Date, to: Date)? { state.withLock { $0.asked } }
    var remindersBefore: Date? { state.withLock { $0.remindersBefore } }

    func events(from start: Date, to end: Date) async -> [CalendarEvent] {
        state.withLock { $0.asked = (start, end) }
        return []
    }

    func reminders(dueBefore end: Date) async -> [ReminderItem] {
        state.withLock { $0.remindersBefore = end }
        return []
    }
}
