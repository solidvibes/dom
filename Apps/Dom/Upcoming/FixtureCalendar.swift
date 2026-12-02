import DomCore
import Foundation

/// A made-up calendar around the real today, for Dom Test's UI tests (`-DomCalendarFixture YES`). Ticks and event changes
/// stay in memory, with the same refusals as `CalendarSource`. A repeating event is only the occurrences listed here; a
/// new repeat adds none.
final class FixtureCalendar: UpcomingSource, @unchecked Sendable {
    static let shared = FixtureCalendar()

    /// With the sample letters, or in Dom Test's UI tests.
    @MainActor static var isOn: Bool {
        SampleLetters.isOn || (Flavor.current.isTest && UserDefaults.standard.bool(forKey: "DomCalendarFixture"))
    }

    var choices: UpcomingChoices {
        get { lock.withLock { shownChoices } }
        set { lock.withLock { shownChoices = newValue } }
    }
    let access = ToDoAccess(reminders: true, calendar: true)

    private struct Entry {
        var owner: UpcomingCalendar
        var event: CalendarEvent
        var alert = EventAlert.none
        var repeatRule = EventRepeat.never
    }

    private let home = UpcomingCalendar(kind: .events, title: "Home", account: "iCloud", color: .init(red: 0.2, green: 0.6, blue: 0.3))
    private let work = UpcomingCalendar(kind: .events, title: "Work", account: "iCloud", color: .init(red: 0.9, green: 0.5, blue: 0.1))
    /// Shared with the owner view-only.
    private let family = UpcomingCalendar(kind: .events, title: "Family", account: "iCloud", color: .init(red: 0.8, green: 0.2, blue: 0.4))
    private let list = UpcomingCalendar(kind: .reminders, title: "Reminders", account: "iCloud", color: .init(red: 0.6, green: 0.3, blue: 0.8))
    private let domList = UpcomingCalendar(kind: .reminders, title: Flavor.current.toDoName, account: "iCloud", color: .init(red: 0.3, green: 0.5, blue: 0.9))
    private let lock = NSLock()
    private var shownChoices = UpcomingChoices()
    private var entries: [Entry] = []
    private var allReminders: [(UpcomingCalendar, ReminderItem)] = []

    private var writable: [UpcomingCalendar] { [home, work] }

    private init() {
        let calendar = Calendar.grid
        let today = Day(date: .now, calendar: calendar)
        func at(_ offset: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
            calendar.date(byAdding: DateComponents(hour: hour, minute: minute), to: today.adding(days: offset).start(in: calendar))!
        }
        func event(
            _ title: String, _ owner: UpcomingCalendar, from start: Date, to end: Date, allDay: Bool = false,
            repeats: EventRepeat = .never
        ) -> Entry {
            Entry(
                owner: owner,
                event: CalendarEvent(
                    externalID: "fixture-\(title)", title: title, start: start, end: end, isAllDay: allDay, calendarTitle: owner.title,
                    eventID: "fixture-\(title)", calendarID: Self.id(of: owner), isRepeating: repeats != .never,
                    readOnly: owner == family ? .calendar : nil
                ),
                repeatRule: repeats
            )
        }
        func reminder(_ title: String, _ owner: UpcomingCalendar, _ offset: Int, notes: String? = nil) -> (UpcomingCalendar, ReminderItem) {
            (owner, ReminderItem(
                id: "fixture-\(title)", title: title, dueDay: today.adding(days: offset),
                listTitle: owner == domList ? Flavor.current.toDoLabel : owner.title,
                isInDomList: owner.title == Flavor.current.toDoName, notes: notes
            ))
        }
        entries = [
            event("Dentist", home, from: at(0, 10, 30), to: at(0, 11, 30)),
            event("Book club", home, from: at(-5, 19), to: at(-5, 21)),
            event("Team lunch", work, from: at(1, 12, 30), to: at(1, 13, 30)),
            event("Open day", family, from: at(2), to: at(3), allDay: true),
            event("Yoga", home, from: at(4, 18), to: at(4, 19), repeats: .weekly),
            event("Trip to New York", home, from: at(5), to: at(8), allDay: true),
            event("Flight SFO–JFK", home, from: at(5, 7, 40), to: at(5, 16, 5)),
            event("Yoga", home, from: at(11, 18), to: at(11, 19), repeats: .weekly),
            event("Insurance renewal", home, from: at(40), to: at(41), allDay: true),
        ]
        allReminders = [
            reminder("Pay Tallow Creek Electric $84.20", domList, 0),
            // Links to the fixture's VW Golf card, so Open card opens it at Insurance.
            reminder("Car service", list, -2, notes: "VW Golf\ndom://card/2a620ac92bc11628/insurance"),
        ]
    }

    private static func id(of calendar: UpcomingCalendar) -> String { "fixture-\(calendar.title)" }

    func calendars() -> [UpcomingCalendar] { [home, work, family, list, domList] }

    private func shows(_ calendar: UpcomingCalendar) -> Bool {
        shownChoices.shows(calendar, domName: Flavor.current.toDoName, otherName: Flavor.current.otherToDoName)
    }

    func events(from start: Date, to end: Date) async -> [CalendarEvent] {
        lock.withLock { entries.filter { shows($0.owner) && $0.event.start < end && $0.event.end > start }.map(\.event) }
    }

    func reminders(dueBefore end: Date) async -> [ReminderItem] {
        lock.withLock {
            allReminders.filter { shows($0.0) && ($0.1.dueDay.map { $0.start(in: .grid) < end } ?? true) }.map(\.1)
        }
    }

    func complete(_ reminder: ReminderItem) throws {
        lock.withLock { allReminders.removeAll { $0.1.id == reminder.id } }
    }

    func changes() -> AsyncStream<Void> {
        AsyncStream { _ in }
    }
}

extension FixtureCalendar: EventWriting {
    func writableCalendars() -> [WritableCalendar] {
        writable.map { WritableCalendar(id: Self.id(of: $0), title: $0.title, account: $0.account) }
    }

    func defaultCalendarID() -> String? { Self.id(of: home) }

    func draft(for event: CalendarEvent) -> (draft: EventDraft, keepsOtherAlerts: Bool)? {
        lock.withLock {
            guard let entry = index(of: event).map({ entries[$0] }), entry.event.readOnly == nil else { return nil }
            let found = entry.event
            let draft = EventDraft(
                title: found.title, isAllDay: found.isAllDay, start: found.start, end: found.end, calendarID: found.calendarID,
                location: found.location ?? "", notes: found.notes ?? "", alert: entry.alert, repeatRule: entry.repeatRule
            )
            return (draft, false)
        }
    }

    func save(_ draft: EventDraft, editing: CalendarEvent?, span: EventSpan) throws {
        try lock.withLock {
            guard draft.problem(calendar: .grid) == nil else { throw EventWriteError.invalid }
            guard let owner = writable.first(where: { Self.id(of: $0) == draft.calendarID }) else {
                throw EventWriteError.calendarNotWritable
            }
            guard let editing else {
                let id = "fixture-new-\(UUID().uuidString)"
                var entry = Entry(
                    owner: owner,
                    event: CalendarEvent(
                        externalID: id, title: "", start: draft.start, end: draft.end, isAllDay: draft.isAllDay,
                        calendarTitle: owner.title, eventID: id, calendarID: draft.calendarID
                    )
                )
                apply(draft, owner: owner, start: draft.start, to: &entry)
                entries.append(entry)
                return
            }
            guard let index = index(of: editing) else { throw EventWriteError.notFound }
            let found = entries[index]
            guard found.event.readOnly == nil else { throw EventWriteError.readOnly }
            let repeatChanged = found.repeatRule != draft.repeatRule
            guard EventSpanChoice.saveAllows(
                span, isRepeating: found.event.isRepeating, repeatChanged: repeatChanged,
                calendarChanged: found.event.calendarID != draft.calendarID
            ) else { throw EventWriteError.spanNotAllowed }

            let shift = draft.start.timeIntervalSince(found.event.start)
            let later = span == .futureEvents && found.event.isRepeating
                ? entries.indices.filter { $0 != index && entries[$0].event.eventID == found.event.eventID && entries[$0].event.start > found.event.start }
                : []
            for other in later {
                apply(draft, owner: owner, start: entries[other].event.start.addingTimeInterval(shift), to: &entries[other])
            }
            apply(draft, owner: owner, start: draft.start, to: &entries[index])
            if repeatChanged, draft.repeatRule == .never {
                for other in later.sorted(by: >) { entries.remove(at: other) }
            }
        }
    }

    func delete(_ event: CalendarEvent, span: EventSpan) throws {
        try lock.withLock {
            guard let index = index(of: event) else { throw EventWriteError.notFound }
            let found = entries[index].event
            guard found.readOnly == nil else { throw EventWriteError.readOnly }
            if span == .futureEvents {
                entries.removeAll { $0.event.eventID == found.eventID && $0.event.start >= found.start }
            } else {
                entries.remove(at: index)
            }
        }
    }

    /// This occurrence: the same event and start, as `CalendarSource` finds it.
    private func index(of event: CalendarEvent) -> Int? {
        entries.firstIndex { $0.event.eventID == event.eventID && $0.event.start == event.start }
    }

    /// A custom repeat in the draft means "unchanged", as in `CalendarSource`.
    private func apply(_ draft: EventDraft, owner: UpcomingCalendar, start: Date, to entry: inout Entry) {
        entry.owner = owner
        entry.event.title = draft.title
        entry.event.isAllDay = draft.isAllDay
        entry.event.start = start
        entry.event.end = start.addingTimeInterval(draft.end.timeIntervalSince(draft.start))
        entry.event.calendarTitle = owner.title
        entry.event.calendarID = Self.id(of: owner)
        entry.event.location = draft.location.isEmpty ? nil : draft.location
        entry.event.notes = draft.notes.isEmpty ? nil : draft.notes
        entry.alert = draft.alert
        if draft.repeatRule != .custom { entry.repeatRule = draft.repeatRule }
        entry.event.isRepeating = entry.repeatRule != .never
        entry.event.isRepeating = entry.repeatRule != .never
    }
}

/// Mia Example, turning 34 three days from today.
struct FixtureBirthdays: BirthdayReading {
    let access = ContactsAccess.full

    func birthdays() async throws -> [Birthday] {
        let day = Day(date: .now, calendar: .grid).adding(days: 3)
        return [Birthday(contactID: "fixture-mia", name: "Mia Example", month: day.month, day: day.day, year: day.year - 34)]
    }
}
