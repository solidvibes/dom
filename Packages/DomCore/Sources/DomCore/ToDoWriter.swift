import EventKit
import Foundation

public struct ToDoAccess: Equatable, Sendable {
    public var reminders: Bool
    public var calendar: Bool

    public init(reminders: Bool, calendar: Bool) {
        self.reminders = reminders
        self.calendar = calendar
    }
}

public enum ToDoWriterError: Error, Equatable {
    /// No account on this Mac takes reminders, so the list can't be made.
    case noReminderAccount
    /// No account on this Mac takes events, so the calendar can't be made.
    case noCalendarAccount
}

/// One reminder or event for a document: all-day on the due date, or timed for an appointment.
public struct ToDoItem: Equatable, Sendable {
    public var id: DocumentID
    public var title: String
    public var dueDate: Day?
    /// The document's name, shown in the notes.
    public var fileName: String
    /// Saved earlier; found again by this before anything is created.
    public var existing: ExternalItem?
    /// On the due date: a timed event, and a reminder the evening before.
    public var appointment: Appointment?

    public init(
        id: DocumentID, title: String, dueDate: Day?, fileName: String, existing: ExternalItem?, appointment: Appointment? = nil
    ) {
        self.id = id
        self.title = title
        self.dueDate = dueDate
        self.fileName = fileName
        self.existing = existing
        self.appointment = appointment
    }

    public var notes: String { "\(fileName)\n\(DomLink.url(for: id).absoluteString)" }

    /// Only when there is something to do, or an appointment whose start is still ahead.
    public static func reminder(for details: DocumentDetails, fileName: String, now: Date, calendar: Calendar = .current) -> ToDoItem? {
        if let day = details.dueDate, let appointment = details.appointment {
            guard let start = appointment.start.date(on: day, calendar: calendar), start > now else { return nil }
            return ToDoItem(
                id: details.id, title: details.toDo ?? title(details, day: day, appointment: appointment), dueDate: day,
                fileName: fileName, existing: details.reminder, appointment: appointment
            )
        }
        guard let toDo = details.toDo else { return nil }
        return ToDoItem(id: details.id, title: toDo, dueDate: details.dueDate, fileName: fileName, existing: details.reminder)
    }

    /// Only when there is a due date; an appointment's only while its end is still ahead.
    public static func event(for details: DocumentDetails, fileName: String, now: Date, calendar: Calendar = .current) -> ToDoItem? {
        guard let dueDate = details.dueDate else { return nil }
        let title = details.toDo ?? "Due: \(details.type ?? "Document") from \(details.sender ?? "Unknown")"
        let item = ToDoItem(
            id: details.id, title: title, dueDate: dueDate, fileName: fileName, existing: details.calendarEvent,
            appointment: details.appointment
        )
        if let times = item.eventTimes(calendar: calendar), times.end <= now { return nil }
        return item
    }

    /// "Chimney sweep visit Wed 8:00–12:00": what it is, then the weekday (never "tomorrow", so it stays true when read late).
    private static func title(_ details: DocumentDetails, day: Day, appointment: Appointment) -> String {
        let weekdays = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        let gregorian = Calendar(identifier: .gregorian)
        let weekday = gregorian.component(.weekday, from: gregorian.date(from: day.dateComponents)!)
        return "\(details.subject ?? details.type ?? "Appointment") \(weekdays[weekday - 1]) \(appointment.text)"
    }

    /// The appointment's start and end on the due date, read in `calendar` (the device's): with the event in floating
    /// time, 8:00 on the letter is 8:00 wherever the owner is.
    public func eventTimes(calendar: Calendar = .current) -> (start: Date, end: Date)? {
        guard let dueDate, let appointment,
              let start = appointment.start.date(on: dueDate, calendar: calendar),
              let end = appointment.end.date(on: dueDate, calendar: calendar)
        else { return nil }
        return (start, end)
    }

    /// 19:00 the evening before the day, from its date parts, so a clock change that night doesn't move it.
    public static func eveningBefore(_ day: Day) -> DateComponents {
        let evening = day.adding(days: -1)
        return DateComponents(year: evening.year, month: evening.month, day: evening.day, hour: 19, minute: 0)
    }

    /// The evening before while it is ahead; after that an hour before the start, or now; none once the start has passed.
    public static func appointmentAlarm(on day: Day, _ appointment: Appointment, now: Date, calendar: Calendar = .current) -> Date? {
        guard let start = appointment.start.date(on: day, calendar: calendar), start > now else { return nil }
        if let evening = calendar.date(from: eveningBefore(day)), evening > now { return evening }
        if let hourBefore = calendar.date(byAdding: .hour, value: -1, to: start), hourBefore > now { return hourBefore }
        return now
    }

    /// 09:00 a week before a time to object, 3 days before a payment, else the day before, only while that is still
    /// ahead. When an objection's or a payment's alert day has passed, the next 09:00 up to the due day.
    public static func alarmDate(title: String, dueDate: Day, now: Date, calendar: Calendar = .current) -> Date? {
        let daysBefore = title == LetterObjection.toDo ? 7 : title.lowercased().hasPrefix("pay ") ? 3 : 1
        let nineAM = DateComponents(year: dueDate.year, month: dueDate.month, day: dueDate.day, hour: 9)
        guard let dueMorning = calendar.date(from: nineAM),
              let alarm = calendar.date(byAdding: .day, value: -daysBefore, to: dueMorning)
        else { return nil }
        if alarm > now { return alarm }
        guard daysBefore > 1, let todayNine = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: now),
              let next = todayNine > now ? todayNine : calendar.date(byAdding: .day, value: 1, to: todayNine),
              next <= dueMorning
        else { return nil }
        return next
    }

    /// The saved item if its external ID still resolves, else one whose notes `match` (a letter's to-do passes
    /// `DomLink.notes(_:contain:)`, a deadline reminder `DomLink.notes(_:containLink:)`).
    public static func find<Item>(
        existing: ExternalItem?,
        byExternalID: (String) -> Item?,
        candidates: () async throws -> [Item],
        notes: (Item) -> String?,
        matching match: (String) -> Bool
    ) async rethrows -> Item? {
        if let externalID = existing?.externalID, let found = byExternalID(externalID) { return found }
        return try await candidates().first { match(notes($0) ?? "") }
    }
}

/// One deadline reminder: an old letter's (`dom://deadline/<id>`) or a card section's (`dom://card/<id>/<slot>`), due
/// 4 weeks before the deadline, alert at 09:00 that day. Found and owned by its link.
public struct DeadlineItem: Equatable, Sendable {
    public var link: URL
    /// "Last day to cancel Kestrel car insurance: 30 Nov 2027".
    public var title: String
    public var dueDay: Day
    /// The letter's file name or the card's title, shown in the notes above the link.
    public var label: String
    public var existing: ExternalItem?

    public init(link: URL, title: String, dueDay: Day, label: String, existing: ExternalItem?) {
        self.link = link
        self.title = title
        self.dueDay = dueDay
        self.label = label
        self.existing = existing
    }

    public var notes: String { "\(label)\n\(link.absoluteString)" }

    /// 09:00 on the due day, only while that is still ahead.
    public static func alarmDate(dueDay: Day, now: Date, calendar: Calendar = .current) -> Date? {
        let nineAM = DateComponents(year: dueDay.year, month: dueDay.month, day: dueDay.day, hour: 9)
        guard let alarm = calendar.date(from: nineAM), alarm > now else { return nil }
        return alarm
    }
}

/// What the Document screen needs after an edit: change or remove the reminder and event Dom made.
public protocol ToDoSyncing: Sendable {
    /// Finds Dom's reminder (else creates it) and sets its title, due date and notes.
    func updateReminder(_ item: ToDoItem, now: Date) async throws -> ExternalItem?
    /// Finds Dom's event (else creates it) and sets its title, day or times, and notes.
    func updateEvent(_ item: ToDoItem) async throws -> ExternalItem?
    /// Removes Dom's own reminder if there is one. `false` when access is off: nothing was removed.
    func removeReminder(_ item: ToDoItem) async throws -> Bool
    /// Removes Dom's own event if there is one. `false` when access is off: nothing was removed.
    func removeEvent(_ item: ToDoItem) async throws -> Bool
}

extension ToDoWriter: ToDoSyncing {}

/// Writes into its own reminder list and calendar (both called `name`) only; never edits or deletes anything else.
public final class ToDoWriter: Sendable {
    public let name: String

    // EventKit serialises calls on the store; each EventKit object is used by one task at a time.
    nonisolated(unsafe) private let store = EKEventStore()

    public init(name: String) {
        self.name = name
    }

    /// The first item with exactly this title.
    public static func named<Item>(_ name: String, in items: [Item], title: (Item) -> String) -> Item? {
        items.first { title($0) == name }
    }

    public var access: ToDoAccess {
        ToDoAccess(
            reminders: EventKitAccess.isFull(.reminder),
            calendar: EventKitAccess.isFull(.event)
        )
    }

    /// Shows the system prompts for Reminders and Calendar when not yet asked.
    public func requestAccess() async -> ToDoAccess {
        await EventKitAccess.request(.reminder, in: store)
        await EventKitAccess.request(.event, in: store)
        return access
    }

    /// Shows the system prompt for Reminders or Calendar when not yet asked. `true` when full access is on.
    @discardableResult
    public func requestAccess(_ type: EKEntityType) async -> Bool {
        await EventKitAccess.request(type, in: store)
    }

    /// Finds or creates the reminder. `nil` when Reminders access is off: try again once it is on.
    public func saveReminder(_ item: ToDoItem, now: Date = .now) async throws -> ExternalItem? {
        guard access.reminders else { return nil }
        let list = try domCalendar(for: .reminder)
        if let found = await findReminder(item, in: list) {
            return ExternalItem(externalID: found.calendarItemExternalIdentifier)
        }
        return try createReminder(item, in: list, now: now)
    }

    public func updateReminder(_ item: ToDoItem, now: Date = .now) async throws -> ExternalItem? {
        guard access.reminders else { return nil }
        let list = try domCalendar(for: .reminder)
        guard let found = await findReminder(item, in: list) else { return try createReminder(item, in: list, now: now) }
        guard Self.isOwn(found.notes, id: item.id) else { return nil }
        found.title = item.title
        found.notes = item.notes
        for alarm in found.alarms ?? [] {
            found.removeAlarm(alarm)
        }
        Self.setDue(item, on: found, now: now)
        try store.save(found, commit: true)
        return found.calendarItemExternalIdentifier.map(ExternalItem.init)
    }

    public func removeReminder(_ item: ToDoItem) async throws -> Bool {
        guard access.reminders else { return false }
        let list = try domCalendar(for: .reminder)
        if let found = await findReminder(item, in: list), Self.isOwn(found.notes, id: item.id) {
            try store.remove(found, commit: true)
        }
        return true
    }

    /// Finds the open deadline reminder with this link and title (made already, say before a crash), else creates it.
    /// `nil` when Reminders access is off: try again once it is on.
    public func saveDeadlineReminder(_ item: DeadlineItem, now: Date = .now) async throws -> ExternalItem? {
        guard access.reminders else { return nil }
        let list = try domCalendar(for: .reminder)
        let made = await reminders(in: list).first {
            !$0.isCompleted && $0.title == item.title && DomLink.notes($0.notes ?? "", containLink: item.link)
        }
        if let made { return made.calendarItemExternalIdentifier.map(ExternalItem.init) }
        return try createDeadlineReminder(item, in: list, now: now)
    }

    /// Sets the title and due day of the deadline reminder (by ID, else the open one with its link); made again
    /// when it is gone. `nil` when Reminders access is off, or the item found isn't Dom's deadline reminder.
    public func updateDeadlineReminder(_ item: DeadlineItem, now: Date = .now) async throws -> ExternalItem? {
        guard access.reminders else { return nil }
        let list = try domCalendar(for: .reminder)
        guard let found = await findDeadlineReminder(item, in: list) else { return try createDeadlineReminder(item, in: list, now: now) }
        guard DomLink.ownsDeadline(notes: found.notes, link: item.link) else { return nil }
        found.title = item.title
        found.notes = item.notes
        for alarm in found.alarms ?? [] {
            found.removeAlarm(alarm)
        }
        Self.setDue(item.dueDay, on: found, now: now)
        try store.save(found, commit: true)
        return found.calendarItemExternalIdentifier.map(ExternalItem.init)
    }

    /// Ticks Dom's deadline reminder done; never deletes it. A reminder already done or gone counts as done.
    /// `false` when Reminders access is off: nothing changed.
    public func completeDeadlineReminder(_ item: DeadlineItem) async throws -> Bool {
        guard access.reminders else { return false }
        let list = try domCalendar(for: .reminder)
        if let found = await findDeadlineReminder(item, in: list), DomLink.ownsDeadline(notes: found.notes, link: item.link), !found.isCompleted {
            found.isCompleted = true
            try store.save(found, commit: true)
        }
        return true
    }

    /// Finds or creates the event on the due date: all-day, or the appointment's times. `nil` when Calendar access is off.
    public func saveEvent(_ item: ToDoItem) async throws -> ExternalItem? {
        guard access.calendar, let dueDate = item.dueDate else { return nil }
        let calendar = try domCalendar(for: .event)
        let day = Self.date(of: dueDate)
        let found = await ToDoItem.find(
            existing: item.existing,
            byExternalID: { self.item(withExternalID: $0, in: calendar) as EKEvent? },
            candidates: { self.events(around: day, in: calendar) },
            notes: \.notes,
            matching: { DomLink.notes($0, contain: item.id) }
        )
        if let found { return ExternalItem(externalID: found.calendarItemExternalIdentifier) }
        return try createEvent(item, in: calendar)
    }

    public func updateEvent(_ item: ToDoItem) async throws -> ExternalItem? {
        guard access.calendar, item.dueDate != nil else { return nil }
        let calendar = try domCalendar(for: .event)
        guard let found = await findEvent(item, in: calendar) else { return try createEvent(item, in: calendar) }
        guard Self.isOwn(found.notes, id: item.id) else { return nil }
        found.title = item.title
        found.notes = item.notes
        Self.setTimes(of: item, on: found)
        try store.save(found, span: .thisEvent, commit: true)
        return found.calendarItemExternalIdentifier.map(ExternalItem.init)
    }

    public func removeEvent(_ item: ToDoItem) async throws -> Bool {
        guard access.calendar else { return false }
        let calendar = try domCalendar(for: .event)
        if let found = await findEvent(item, in: calendar), Self.isOwn(found.notes, id: item.id) {
            try store.remove(found, span: .thisEvent, commit: true)
        }
        return true
    }

    /// Only an item whose notes carry this document's link was made by Dom.
    static func isOwn(_ notes: String?, id: DocumentID) -> Bool {
        DomLink.notes(notes ?? "", contain: id)
    }

    private static func date(of day: Day) -> Date {
        Calendar.current.date(from: DateComponents(year: day.year, month: day.month, day: day.day))!
    }

    /// An appointment's reminder is due at 19:00 the evening before, in floating time like its event.
    private static func setDue(_ item: ToDoItem, on reminder: EKReminder, now: Date) {
        guard let dueDate = item.dueDate else {
            reminder.dueDateComponents = nil
            return
        }
        let alarm: Date?
        if let appointment = item.appointment {
            reminder.dueDateComponents = ToDoItem.eveningBefore(dueDate)
            alarm = ToDoItem.appointmentAlarm(on: dueDate, appointment, now: now)
        } else {
            reminder.dueDateComponents = DateComponents(year: dueDate.year, month: dueDate.month, day: dueDate.day)
            alarm = ToDoItem.alarmDate(title: item.title, dueDate: dueDate, now: now)
        }
        if let alarm {
            reminder.addAlarm(EKAlarm(absoluteDate: alarm))
        }
    }

    private func findReminder(_ item: ToDoItem, in list: EKCalendar) async -> EKReminder? {
        await ToDoItem.find(
            existing: item.existing,
            byExternalID: { self.item(withExternalID: $0, in: list) as EKReminder? },
            candidates: { await self.reminders(in: list) },
            notes: \.notes,
            matching: { DomLink.notes($0, contain: item.id) }
        )
    }

    /// By its recorded ID, else the open reminder with its link.
    private func findDeadlineReminder(_ item: DeadlineItem, in list: EKCalendar) async -> EKReminder? {
        await ToDoItem.find(
            existing: item.existing,
            byExternalID: { self.item(withExternalID: $0, in: list) as EKReminder? },
            candidates: { await self.reminders(in: list).filter { !$0.isCompleted } },
            notes: \.notes,
            matching: { DomLink.notes($0, containLink: item.link) }
        )
    }

    /// Looks through the whole Dom calendar, not one day: the due date may be the one that just changed.
    private func findEvent(_ item: ToDoItem, in calendar: EKCalendar) async -> EKEvent? {
        await ToDoItem.find(
            existing: item.existing,
            byExternalID: { self.item(withExternalID: $0, in: calendar) as EKEvent? },
            candidates: {
                let now = Date.now
                let start = Calendar.current.date(byAdding: .year, value: -1, to: now)!
                let end = Calendar.current.date(byAdding: .year, value: 2, to: now)!
                return self.store.events(matching: self.store.predicateForEvents(withStart: start, end: end, calendars: [calendar]))
            },
            notes: \.notes,
            matching: { DomLink.notes($0, contain: item.id) }
        )
    }

    private func createReminder(_ item: ToDoItem, in list: EKCalendar, now: Date) throws -> ExternalItem? {
        let reminder = EKReminder(eventStore: store)
        reminder.calendar = list
        reminder.title = item.title
        reminder.notes = item.notes
        reminder.url = DomLink.url(for: item.id)
        Self.setDue(item, on: reminder, now: now)
        try store.save(reminder, commit: true)
        return reminder.calendarItemExternalIdentifier.map(ExternalItem.init)
    }

    private func createDeadlineReminder(_ item: DeadlineItem, in list: EKCalendar, now: Date) throws -> ExternalItem? {
        let reminder = EKReminder(eventStore: store)
        reminder.calendar = list
        reminder.title = item.title
        reminder.notes = item.notes
        reminder.url = item.link
        Self.setDue(item.dueDay, on: reminder, now: now)
        try store.save(reminder, commit: true)
        return reminder.calendarItemExternalIdentifier.map(ExternalItem.init)
    }

    /// Due on the day, alert at 09:00 that same day while ahead.
    private static func setDue(_ dueDay: Day, on reminder: EKReminder, now: Date) {
        reminder.dueDateComponents = DateComponents(year: dueDay.year, month: dueDay.month, day: dueDay.day)
        if let alarm = DeadlineItem.alarmDate(dueDay: dueDay, now: now) {
            reminder.addAlarm(EKAlarm(absoluteDate: alarm))
        }
    }

    private func createEvent(_ item: ToDoItem, in calendar: EKCalendar) throws -> ExternalItem? {
        let event = EKEvent(eventStore: store)
        event.calendar = calendar
        event.title = item.title
        event.notes = item.notes
        event.url = DomLink.url(for: item.id)
        Self.setTimes(of: item, on: event)
        try store.save(event, span: .thisEvent, commit: true)
        return event.calendarItemExternalIdentifier.map(ExternalItem.init)
    }

    /// An appointment from its start to its end in floating time (no time zone); else all day on the due date.
    private static func setTimes(of item: ToDoItem, on event: EKEvent) {
        if let times = item.eventTimes() {
            event.isAllDay = false
            event.startDate = times.start
            event.endDate = times.end
            event.timeZone = nil
        } else if let dueDate = item.dueDate {
            let day = date(of: dueDate)
            event.isAllDay = true
            event.startDate = day
            event.endDate = day
        }
    }

    private func item<Item: EKCalendarItem>(withExternalID externalID: String, in calendar: EKCalendar) -> Item? {
        store.calendarItems(withExternalIdentifier: externalID)
            .first { $0.calendar.calendarIdentifier == calendar.calendarIdentifier } as? Item
    }

    private func reminders(in list: EKCalendar) async -> [EKReminder] {
        await withCheckedContinuation { continuation in
            store.fetchReminders(matching: store.predicateForReminders(in: [list])) { reminders in
                // EventKit hands these over once; only this call's task uses them after.
                nonisolated(unsafe) let found = reminders ?? []
                continuation.resume(returning: found)
            }
        }
    }

    private func events(around day: Date, in calendar: EKCalendar) -> [EKEvent] {
        let start = Calendar.current.date(byAdding: .day, value: -1, to: day)!
        let end = Calendar.current.date(byAdding: .day, value: 2, to: day)!
        return store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: [calendar]))
    }

    /// The list or calendar called `name`; made, when there is none, in an account that takes that kind.
    private func domCalendar(for type: EKEntityType) throws -> EKCalendar {
        if let existing = Self.named(name, in: store.calendars(for: type), title: \.title) { return existing }
        let fallback = type == .reminder ? store.defaultCalendarForNewReminders()?.source : store.defaultCalendarForNewEvents?.source
        let source = Self.source(
            in: store.sources, default: fallback,
            isICloud: { $0.sourceType == .calDAV && $0.title == "iCloud" },
            takes: { !$0.calendars(for: type).isEmpty }
        )
        guard let source else { throw type == .reminder ? ToDoWriterError.noReminderAccount : .noCalendarAccount }
        let calendar = EKCalendar(for: type, eventStore: store)
        calendar.title = name
        calendar.source = source
        try store.saveCalendar(calendar, commit: true)
        return calendar
    }

    /// iCloud when it already holds lists (or calendars) of this kind, so it syncs to the iPhone; else the account of
    /// the default list or calendar; else the first account holding that kind. An account that holds none may not
    /// take it at all (saving there fails with EKError 24, "source does not allow reminders").
    static func source<Source>(
        in sources: [Source], default fallback: Source?, isICloud: (Source) -> Bool, takes: (Source) -> Bool
    ) -> Source? {
        sources.first { isICloud($0) && takes($0) } ?? fallback ?? sources.first(where: takes)
    }
}
