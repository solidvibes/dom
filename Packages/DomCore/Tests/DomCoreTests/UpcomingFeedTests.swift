import DomCore
import Foundation
import Testing

struct UpcomingFeedTests {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        calendar.firstWeekday = 2
        return calendar
    }()

    /// Wednesday 4 November 2026, 10:00.
    static let now = date(2026, 11, 4, 10)

    static func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    static func event(
        _ title: String, _ day: Int, month: Int = 11, hour: Int? = 9, notes: String? = nil
    ) -> CalendarEvent {
        let start = date(2026, month, day, hour ?? 0)
        return CalendarEvent(
            externalID: "e-\(title)", title: title, start: start, end: start.addingTimeInterval(hour == nil ? 86399 : 3600),
            isAllDay: hour == nil, calendarTitle: "Home", notes: notes
        )
    }

    static func reminder(_ title: String, _ day: Day?, list: String = "Reminders", dom: Bool = false, notes: String? = nil) -> ReminderItem {
        ReminderItem(id: "r-\(title)", title: title, dueDay: day, listTitle: list, isInDomList: dom, notes: notes)
    }

    static func build(
        events: [CalendarEvent] = [], reminders: [ReminderItem] = [], birthdays: [Birthday] = []
    ) -> [UpcomingGroup] {
        UpcomingFeed.build(events: events, reminders: reminders, birthdays: birthdays, now: now, calendar: calendar)
    }

    static func titles(_ groups: [UpcomingGroup], _ section: UpcomingSection) -> [String] {
        groups.first { $0.section == section }?.items.map(\.title) ?? []
    }

    static let id = DocumentID(hex: String(repeating: "ab", count: 32))!

    @Test func groupsTodayThisWeekLaterAndNoDate() {
        let groups = Self.build(
            events: [Self.event("Dentist", 4), Self.event("Party", 7), Self.event("Hike", 9), Self.event("Late", 12)],
            reminders: [
                Self.reminder("Overdue", Day(year: 2026, month: 10, day: 20)),
                Self.reminder("Pay rent", Day(year: 2026, month: 11, day: 8)),
                Self.reminder("Undated Dom", nil, list: "Dom", dom: true),
            ]
        )
        #expect(groups.map(\.section) == [.today, .thisWeek, .later, .noDate])
        #expect(Self.titles(groups, .today) == ["Overdue", "Dentist"])
        #expect(Self.titles(groups, .thisWeek) == ["Party", "Pay rent"])
        #expect(Self.titles(groups, .later) == ["Hike", "Late"])
        #expect(Self.titles(groups, .noDate) == ["Undated Dom"])
    }

    @Test func emptyGroupsAreLeftOut() {
        #expect(Self.build().isEmpty)
        #expect(Self.build(events: [Self.event("Hike", 20)]).map(\.section) == [.later])
    }

    @Test func undatedRemindersOnlyFromTheDomList() {
        let groups = Self.build(reminders: [Self.reminder("Someday", nil), Self.reminder("Mine", nil, list: "Dom", dom: true)])
        #expect(Self.titles(groups, .noDate) == ["Mine"])
    }

    @Test func nothingBeyondNinetyDays() {
        let last = Day(date: Self.now, calendar: Self.calendar).adding(days: 90)
        let past = last.adding(days: 1)
        let groups = Self.build(
            reminders: [Self.reminder("Last day", last), Self.reminder("Too far", past)],
            birthdays: [Birthday(contactID: "a", name: "Near", month: last.month, day: last.day),
                        Birthday(contactID: "b", name: "Far", month: past.month, day: past.day)]
        )
        #expect(Self.titles(groups, .later) == ["Last day", "Near"])
    }

    @Test func birthdayShowsTheAgeTurned() {
        let groups = Self.build(birthdays: [Birthday(contactID: "m", name: "Mia Example", month: 11, day: 5, year: 1992)])
        #expect(Self.titles(groups, .thisWeek) == ["Mia Example"])
        guard case .birthday(_, let turns) = groups[0].items[0].kind else { Issue.record("not a birthday"); return }
        #expect(turns == 34)
    }

    @Test func domEventIsHiddenWhenItsReminderShows() {
        let notes = "Bill.pdf\n\(DomLink.url(for: Self.id).absoluteString)"
        let both = Self.build(
            events: [Self.event("Pay Lichtwerke", 15, hour: nil, notes: notes), Self.event("Dentist", 15)],
            reminders: [Self.reminder("Pay Lichtwerke", Day(year: 2026, month: 11, day: 15), list: "Dom", dom: true, notes: notes)]
        )
        #expect(Self.titles(both, .later) == ["Pay Lichtwerke", "Dentist"])
        guard case .reminder = both[0].items[0].kind else { Issue.record("the reminder should show"); return }

        let eventOnly = Self.build(events: [Self.event("Pay Lichtwerke", 15, hour: nil, notes: notes)])
        #expect(Self.titles(eventOnly, .later) == ["Pay Lichtwerke"])
    }

    @Test func aLettersTimedEventShowsNextToItsReminder() {
        let notes = "Chimney.pdf\n\(DomLink.url(for: Self.id).absoluteString)"
        let groups = Self.build(
            events: [Self.event("Chimney sweep Wed 8:00–12:00", 11, hour: 8, notes: notes)],
            reminders: [Self.reminder("Chimney sweep Wed 8:00–12:00", Day(year: 2026, month: 11, day: 10), list: "Dom", dom: true, notes: notes)]
        )
        #expect(Self.titles(groups, .later) == ["Chimney sweep Wed 8:00–12:00", "Chimney sweep Wed 8:00–12:00"])
        let kinds = groups.flatMap(\.items).map { if case .event = $0.kind { "event" } else { "reminder" } }
        #expect(kinds == ["reminder", "event"])
    }

    @Test func aDeadlineReminderDoesntHideTheLettersEvent() {
        let notes = "Policy.pdf\n\(DomLink.url(for: Self.id).absoluteString)"
        var deadline = Self.reminder(
            "Last day to cancel Kestrel car insurance: 30 Nov 2026", Day(year: 2026, month: 11, day: 15), list: "Dom", dom: true,
            notes: "Policy.pdf\n\(DomLink.deadlineURL(for: Self.id).absoluteString)"
        )
        deadline.url = DomLink.url(for: Self.id)
        #expect(deadline.isDeadline)
        #expect(deadline.documentID == Self.id)
        let groups = Self.build(events: [Self.event("Pay Kestrel", 15, hour: nil, notes: notes)], reminders: [deadline])
        #expect(Self.titles(groups, .later) == ["Last day to cancel Kestrel car insurance: 30 Nov 2026", "Pay Kestrel"])
    }

    @Test func orderWithinADayIsAllDayThenByTime() {
        let groups = Self.build(events: [
            Self.event("Dinner", 4, hour: 19), Self.event("Standup", 4, hour: 11), Self.event("Holiday", 4, hour: nil),
        ])
        #expect(Self.titles(groups, .today) == ["Holiday", "Standup", "Dinner"])
    }

    @Test func theListAnchorsOnTheChosenDay() {
        let today = Day(year: 2026, month: 11, day: 4)!
        let groups = Self.build(
            events: [Self.event("Standup", 4, hour: 11), Self.event("Dentist", 10), Self.event("Dinner", 20, hour: 19)],
            reminders: [Self.reminder("Undated", nil, dom: true)]
        )
        func anchor(_ day: Int, month: Int = 11) -> UpcomingAnchor {
            UpcomingFeed.anchor(for: Day(year: 2026, month: month, day: day)!, in: groups, today: today)
        }
        func id(_ title: String) -> UpcomingAnchor {
            .item(groups.flatMap(\.items).first { $0.title == title }!.id)
        }
        #expect(anchor(1) == .top)
        #expect(anchor(4) == .top)
        #expect(anchor(10) == id("Dentist"))
        #expect(anchor(12) == id("Dinner"))
        #expect(anchor(25) == id("Dinner"))
        #expect(anchor(30, month: 12) == id("Dinner"))
        #expect(UpcomingFeed.anchor(for: Day(year: 2026, month: 11, day: 12)!, in: [], today: today) == .top)
    }

    @Test func eventThatBeganEarlierStillCountsToday() {
        let start = Self.date(2026, 11, 2)
        let trip = CalendarEvent(
            externalID: "t", title: "Trip", start: start, end: Self.date(2026, 11, 6), isAllDay: true, calendarTitle: "Home"
        )
        let ended = CalendarEvent(
            externalID: "o", title: "Over", start: start, end: Self.date(2026, 11, 3, 23), isAllDay: false, calendarTitle: "Home"
        )
        #expect(Self.titles(Self.build(events: [trip, ended]), .today) == ["Trip"])
    }

    @Test func loadReadsTheSourcesAndSkipsThoseWithoutAccess() async {
        let calendar = FakeCalendar(events: [Self.event("Dentist", 4)], reminders: [Self.reminder("Pay", Day(year: 2026, month: 11, day: 5))])
        let birthdays = FakeBirthdays(access: .denied, found: [Birthday(contactID: "m", name: "Mia", month: 11, day: 5)])
        let groups = await UpcomingFeed(calendar: calendar, birthdays: birthdays, showsBirthdays: true)
            .load(now: Self.now, calendar: Self.calendar)
        #expect(Self.titles(groups, .today) == ["Dentist"])
        #expect(Self.titles(groups, .thisWeek) == ["Pay"])
    }

    @Test func birthdaysSwitchedOffAreLeftOut() async {
        let birthdays = FakeBirthdays(access: .full, found: [Birthday(contactID: "m", name: "Mia", month: 11, day: 5)])
        let on = await UpcomingFeed(calendar: FakeCalendar(), birthdays: birthdays, showsBirthdays: true)
            .load(now: Self.now, calendar: Self.calendar)
        let off = await UpcomingFeed(calendar: FakeCalendar(), birthdays: birthdays, showsBirthdays: false)
            .load(now: Self.now, calendar: Self.calendar)
        #expect(Self.titles(on, .thisWeek) == ["Mia"])
        #expect(off.isEmpty)
    }
}

struct FakeCalendar: CalendarReading {
    var access = ToDoAccess(reminders: true, calendar: true)
    var events: [CalendarEvent] = []
    var reminders: [ReminderItem] = []

    func events(from start: Date, to end: Date) async -> [CalendarEvent] { events }
    func reminders(dueBefore end: Date) async -> [ReminderItem] { reminders }
}

struct FakeBirthdays: BirthdayReading {
    var access: ContactsAccess
    var found: [Birthday]

    func birthdays() async throws -> [Birthday] { access.canRead ? found : [] }
}
