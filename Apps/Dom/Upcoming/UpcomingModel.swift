import DomCore
import Foundation
import Observation

/// What's coming up, read live from Calendar, Reminders and Contacts; nothing is kept but which calendars to show.
@MainActor
@Observable
final class UpcomingModel {
    private(set) var groups: [UpcomingGroup] = []
    private(set) var isLoaded = false
    /// Sources Dom can't read: each gets a row that asks for access.
    private(set) var off: [AccessKind] = []
    private(set) var contactsLimited = false
    /// Changes when access was granted, so the change watch starts again on the new store.
    private(set) var generation = 0
    private(set) var choices = UpcomingChoices()
    /// Every calendar and reminder list, for "Show in Upcoming".
    private(set) var calendars: [UpcomingCalendar] = []
    /// Counts reminders ticked, for the haptic.
    private(set) var ticks = 0
    /// Calendars a new or edited event may go in, and the one a new event starts in.
    private(set) var writableCalendars: [WritableCalendar] = []
    private(set) var defaultCalendarID: String?
    private(set) var hasCalendarAccess = false
    /// Counts events saved or deleted, for the haptic.
    private(set) var eventWrites = 0
    /// The event detail or editor sheet, shown over Upcoming.
    var eventSheet: EventSheet?

    /// The day Day, Week and Month show; in memory only.
    var focusDay = Day(date: .now, calendar: .grid)
    /// What each day in `window` holds.
    private(set) var days = UpcomingDays()
    /// The days read for Day, Week or Month: the shown period and one either side. `nil` in List.
    private(set) var window: ClosedRange<Day>?

    /// Made again after access is granted: a store made before that sees nothing.
    @ObservationIgnored private var calendar: any UpcomingSource
    @ObservationIgnored private var birthdays: any BirthdayReading
    /// The Dom folder, where the choices are saved.
    @ObservationIgnored private var folder: DomFolder?
    /// Lets only the newest window read land.
    @ObservationIgnored private var requests = 0
    /// The last window asked for, read or still reading. Reloaded by `load()`, so a read dropped for a newer store comes back.
    @ObservationIgnored private var requested: ClosedRange<Day>?

    init() {
        (calendar, birthdays) = Self.makeSources()
    }

    /// The made-up calendar with the sample letters or when Dom Test runs its UI tests; otherwise Calendar, Reminders and Contacts.
    private static func makeSources() -> (any UpcomingSource, any BirthdayReading) {
        if FixtureCalendar.isOn { return (FixtureCalendar.shared, FixtureBirthdays()) }
        return (
            CalendarSource(
                domListName: Flavor.current.toDoName, hiding: Flavor.current.otherToDoName,
                writesOnlyTo: Flavor.current.isTest ? Flavor.current.toDoName : nil, choices: UpcomingChoices()
            ),
            BirthdaySource()
        )
    }

    /// The sample letters and the real calendar never mix: a switch drops everything read from the other.
    private func matchSources() -> Bool {
        guard FixtureCalendar.isOn != (calendar is FixtureCalendar) else { return false }
        (calendar, birthdays) = Self.makeSources()
        generation += 1
        groups = []
        days = UpcomingDays()
        window = nil
        return true
    }

    func load() async {
        _ = matchSources()
        if let folder {
            choices = await Task.detached { UpcomingChoices.read(in: folder) }.value
        }
        calendar.choices = choices
        calendars = calendar.calendars()
        hasCalendarAccess = calendar.access.calendar
        writableCalendars = calendar.writableCalendars()
        defaultCalendarID = calendar.defaultCalendarID()
        groups = await UpcomingFeed(calendar: calendar, birthdays: birthdays, showsBirthdays: choices.birthdays).load(calendar: .grid)
        let asked: [AccessKind] = choices.birthdays ? [.calendar, .reminders, .contacts] : [.calendar, .reminders]
        off = FixtureCalendar.isOn ? [] : asked.filter { !$0.isGranted }
        contactsLimited = choices.birthdays && birthdays.access == .limited
        isLoaded = true
        if let requested { await read(requested) }
    }

    /// Reads the period and one either side, unless that is already read or reading. The old window is dropped.
    /// On the Mac, Day and Month ask at once; the day's window sits inside the month's.
    func show(_ period: CalendarPeriod) async {
        let wanted = period.window(calendar: .grid)
        if !matchSources(), let requested, requested.contains(wanted.lowerBound), requested.contains(wanted.upperBound) { return }
        await read(wanted)
    }

    /// Back in List: nothing extra is read or kept.
    func leaveCalendar() {
        requests += 1
        requested = nil
        window = nil
        days = UpcomingDays()
    }

    private func read(_ range: ClosedRange<Day>) async {
        requests += 1
        requested = range
        let request = requests
        let generation = generation
        let read = await UpcomingDays.load(
            range: range, source: calendar, birthdays: birthdays, showsBirthdays: choices.birthdays, calendar: .grid
        )
        guard request == requests, generation == self.generation else { return }
        days = read
        window = range
    }

    /// Loads now and again whenever Calendar or Reminders change, here or on another device.
    func keepFresh(folder: DomFolder?) async {
        self.folder = folder
        await load()
        for await _ in calendar.changes() {
            await load()
        }
    }

    /// From Settings, which may open before Upcoming has: how many are shown, and a folder to save choices into.
    func prepare(folder: DomFolder?) async {
        self.folder = folder
        if !isLoaded { await load() }
    }

    /// `false` when the answer is no.
    func allow(_ kind: AccessKind) async -> Bool {
        let granted = await kind.ensure()
        if granted {
            (calendar, birthdays) = Self.makeSources()
            generation += 1
        }
        await load()
        return granted
    }

    /// Never asks: picks up a switch the owner flipped in System Settings while Dom was running.
    func refreshAccess() async {
        (calendar, birthdays) = Self.makeSources()
        generation += 1
        await load()
    }

    /// Saves the choice in the Dom folder, so every device shows the same. `false` when that failed.
    func set(_ calendar: UpcomingCalendar, shown: Bool) async -> Bool {
        var changed = choices
        changed.set(calendar, shown: shown)
        return await save(changed)
    }

    func setBirthdays(_ shown: Bool) async -> Bool {
        var changed = choices
        changed.birthdays = shown
        return await save(changed)
    }

    /// Every calendar, reminder list and birthdays at once; the flavor's own list and calendar always show.
    func setAll(shown: Bool) async -> Bool {
        var changed = choices
        for calendar in calendars where ![Flavor.current.toDoName, Flavor.current.otherToDoName].contains(calendar.title) {
            changed.set(calendar, shown: shown)
        }
        changed.birthdays = shown
        return await save(changed)
    }

    private func save(_ changed: UpcomingChoices) async -> Bool {
        guard let folder else { return false }
        choices = changed
        let saved = await Task.detached { (try? changed.write(in: folder)) != nil }.value
        await load()
        return saved
    }

    /// Ticks the reminder done in Reminders. `false` when that failed.
    func complete(_ reminder: ReminderItem) async -> Bool {
        let done = (try? calendar.complete(reminder)) != nil
        if done { ticks += 1 }
        await load()
        return done
    }

    /// A new event on `day` in the default calendar: at `hour`, or the next full hour today and 09:00 on other days.
    func newDraft(on day: Day, hour: Int? = nil) -> EventDraft? {
        defaultCalendarID.map { EventDraft.new(on: day, hour: hour, now: .now, calendar: .grid, calendarID: $0) }
    }

    func newAllDayDraft(on day: Day) -> EventDraft? {
        defaultCalendarID.map { EventDraft.allDay(on: day, calendar: .grid, calendarID: $0) }
    }

    /// The event as Calendar has it now; `nil` when it is gone or read-only.
    func draft(for event: CalendarEvent) -> (draft: EventDraft, keepsOtherAlerts: Bool)? {
        calendar.draft(for: event)
    }

    /// Adds the draft, or saves it over `editing`, in Calendar. `false` when that failed.
    func save(_ draft: EventDraft, editing: CalendarEvent?, span: EventSpan) async -> Bool {
        let done = (try? calendar.save(draft, editing: editing, span: span)) != nil
        if done { eventWrites += 1 }
        await load()
        return done
    }

    /// Deletes the event from Calendar. `false` when that failed.
    func delete(_ event: CalendarEvent, span: EventSpan) async -> Bool {
        let done = (try? calendar.delete(event, span: span)) != nil
        if done { eventWrites += 1 }
        await load()
        return done
    }

    /// "Show in Upcoming" hides it, so an event saved there won't show here.
    func isHidden(_ calendar: WritableCalendar) -> Bool {
        !choices.shows(
            UpcomingCalendar(kind: .events, title: calendar.title, account: calendar.account),
            domName: Flavor.current.toDoName, otherName: Flavor.current.otherToDoName
        )
    }
}
