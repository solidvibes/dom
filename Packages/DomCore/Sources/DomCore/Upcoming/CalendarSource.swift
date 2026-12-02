import CoreGraphics
import EventKit
import Foundation
import Synchronization

/// An event from any calendar, read live.
public struct CalendarEvent: Hashable, Sendable {
    /// `calendarItemExternalIdentifier`: the same for every occurrence of a repeating event.
    public var externalID: String
    public var title: String
    public var start: Date
    public var end: Date
    public var isAllDay: Bool
    public var calendarTitle: String
    public var location: String?
    public var notes: String?
    /// `eventIdentifier`: with `start`, finds this occurrence to change or delete.
    public var eventID: String
    /// `calendarIdentifier`.
    public var calendarID: String
    public var isRepeating: Bool
    /// `nil` when Dom may change it.
    public var readOnly: EventReadOnly?

    public init(
        externalID: String, title: String, start: Date, end: Date, isAllDay: Bool, calendarTitle: String,
        location: String? = nil, notes: String? = nil, eventID: String = "", calendarID: String = "",
        isRepeating: Bool = false, readOnly: EventReadOnly? = nil
    ) {
        self.externalID = externalID
        self.title = title
        self.start = start
        self.end = end
        self.isAllDay = isAllDay
        self.calendarTitle = calendarTitle
        self.location = location
        self.notes = notes
        self.eventID = eventID
        self.calendarID = calendarID
        self.isRepeating = isRepeating
        self.readOnly = readOnly
    }

    public var flight: Flight? { FlightParser.parse(title: title, location: location, notes: notes) }
    public var documentID: DocumentID? { DocumentLinks.documentID(notes: notes) }
}

/// An open reminder from any list, read live.
public struct ReminderItem: Equatable, Sendable {
    /// `calendarItemIdentifier`: used to tick it.
    public var id: String
    public var title: String
    public var dueDay: Day?
    /// `nil` when the reminder is due on a day without a time.
    public var dueTime: Date?
    public var listTitle: String
    public var isInDomList: Bool
    public var notes: String?
    public var url: URL?

    public init(
        id: String, title: String, dueDay: Day?, dueTime: Date? = nil, listTitle: String, isInDomList: Bool = false,
        notes: String? = nil, url: URL? = nil
    ) {
        self.id = id
        self.title = title
        self.dueDay = dueDay
        self.dueTime = dueTime
        self.listTitle = listTitle
        self.isInDomList = isInDomList
        self.notes = notes
        self.url = url
    }

    public var documentID: DocumentID? { DocumentLinks.documentID(notes: notes, url: url) }

    /// The card and section of a card deadline reminder, from its `dom://card/<id>/<slot>` link.
    public var card: (id: CardID, slot: String?)? { DomLink.card(inNotes: notes) }

    /// A deadline reminder Dom Sorter made: a Dom to-do that doesn't stand in for the letter's due-date event.
    public var isDeadline: Bool { isInDomList && DomLink.isDeadline(notes: notes) }
}

public protocol CalendarReading: Sendable {
    var access: ToDoAccess { get }
    func events(from start: Date, to end: Date) async -> [CalendarEvent]
    /// Open reminders due up to `end` (overdue included) from the lists shown, plus undated ones from the Dom list.
    func reminders(dueBefore end: Date) async -> [ReminderItem]
}

/// Reads the calendars and reminder lists the owner chose. It changes things only on the owner's tap: ticks a reminder
/// done, and adds, changes or deletes an event in a calendar Dom may write to.
public final class CalendarSource: CalendarReading, Sendable {
    public let domListName: String
    /// The other flavor's list and calendar ("Dom Test" in Dom, "Dom" in Dom Test): never shown, so never ticked.
    public let hiddenName: String
    /// The only calendar events may be written to ("Dom Test" in Dom Test); `nil` in Dom.
    public let writesOnlyTo: String?
    public var choices: UpcomingChoices {
        get { chosen.withLock { $0 } }
        set { chosen.withLock { $0 = newValue } }
    }

    private let chosen: Mutex<UpcomingChoices>
    // EventKit serialises calls on the store; each EventKit object is used by one task at a time.
    nonisolated(unsafe) private let store = EKEventStore()

    public init(domListName: String, hiding hiddenName: String, writesOnlyTo: String?, choices: UpcomingChoices) {
        self.domListName = domListName
        self.hiddenName = hiddenName
        self.writesOnlyTo = writesOnlyTo
        chosen = Mutex(choices)
    }

    /// Every calendar and reminder list the owner can choose from; the other flavor's are left out.
    public func calendars() -> [UpcomingCalendar] {
        var found: [EKCalendar] = []
        if access.calendar { found += store.calendars(for: .event) }
        if access.reminders { found += store.calendars(for: .reminder) }
        return found.map(Self.calendar).filter { $0.title != hiddenName }
    }

    private func shown(_ entity: EKEntityType) -> [EKCalendar] {
        let choices = choices
        return store.calendars(for: entity).filter {
            choices.shows(Self.calendar($0), domName: domListName, otherName: hiddenName)
        }
    }

    private static func calendar(_ calendar: EKCalendar) -> UpcomingCalendar {
        UpcomingCalendar(
            kind: calendar.allowedEntityTypes.contains(.reminder) ? .reminders : .events,
            title: calendar.title, account: calendar.source?.title ?? "Other", color: color(of: calendar),
            isSubscribed: calendar.type == .subscription || calendar.source?.sourceType == .subscribed,
            isBirthdays: calendar.type == .birthday
        )
    }

    private static func color(of calendar: EKCalendar) -> UpcomingCalendar.Color? {
        calendar.cgColor
            .flatMap { $0.converted(to: CGColorSpace(name: CGColorSpace.sRGB)!, intent: .defaultIntent, options: nil) }
            .flatMap(\.components)
            .flatMap { $0.count >= 3 ? UpcomingCalendar.Color(red: $0[0], green: $0[1], blue: $0[2]) : nil }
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

    public func events(from start: Date, to end: Date) async -> [CalendarEvent] {
        let calendars = shown(.event)
        guard access.calendar, !calendars.isEmpty else { return [] }
        return store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: calendars)).map { event in
            CalendarEvent(
                externalID: event.calendarItemExternalIdentifier ?? event.eventIdentifier ?? UUID().uuidString,
                title: event.title ?? "", start: event.startDate, end: event.endDate, isAllDay: event.isAllDay,
                calendarTitle: event.calendar.title, location: event.location, notes: event.notes,
                eventID: event.eventIdentifier ?? "", calendarID: event.calendar.calendarIdentifier,
                isRepeating: event.hasRecurrenceRules, readOnly: readOnly(event)
            )
        }
    }

    public func reminders(dueBefore end: Date) async -> [ReminderItem] {
        let lists = shown(.reminder)
        guard access.reminders, !lists.isEmpty else { return [] }
        let ids = lists.map(\.calendarIdentifier)
        let domIDs = lists.filter { $0.title == domListName }.map(\.calendarIdentifier)
        async let dated = fetch(ids: ids, end: end)
        async let inDomList = domIDs.isEmpty ? [] : fetch(ids: domIDs, end: nil)
        return await dated + inDomList.filter { $0.dueDay == nil }
    }

    /// Ticks the reminder done in Reminders: the same reminder, not a copy.
    public func complete(_ reminder: ReminderItem) throws {
        guard let found = store.calendarItem(withIdentifier: reminder.id) as? EKReminder else { return }
        found.isCompleted = true
        try store.save(found, commit: true)
    }

    /// Fires when anything changes in Calendar or Reminders (here or on another device), so the list can refresh.
    public func changes() -> AsyncStream<Void> {
        AsyncStream { continuation in
            // Only handed back to NotificationCenter.removeObserver, which is thread-safe.
            nonisolated(unsafe) let observer = NotificationCenter.default.addObserver(
                forName: .EKEventStoreChanged, object: store, queue: nil
            ) { _ in continuation.yield() }
            continuation.onTermination = { _ in NotificationCenter.default.removeObserver(observer) }
        }
    }

    /// Open reminders in these lists: due up to `end`, or all of them when `end` is `nil`.
    private func fetch(ids: [String], end: Date?) async -> [ReminderItem] {
        let calendars = ids.compactMap(store.calendar(withIdentifier:))
        guard !calendars.isEmpty else { return [] }
        let predicate = end.map {
            store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: $0, calendars: calendars)
        } ?? store.predicateForReminders(in: calendars)
        let domListName = domListName
        return await withCheckedContinuation { continuation in
            store.fetchReminders(matching: predicate) { reminders in
                let open = (reminders ?? []).filter { !$0.isCompleted }
                continuation.resume(returning: open.map { Self.item($0, domListName: domListName) })
            }
        }
    }

    private static func item(_ reminder: EKReminder, domListName: String) -> ReminderItem {
        let due = reminder.dueDateComponents
        let day = due.flatMap { components -> Day? in
            guard let year = components.year, let month = components.month, let day = components.day else { return nil }
            return Day(year: year, month: month, day: day)
        }
        let time = due?.hour == nil ? nil : due.flatMap { Calendar.current.date(from: $0) }
        return ReminderItem(
            id: reminder.calendarItemIdentifier, title: reminder.title ?? "", dueDay: day, dueTime: time,
            listTitle: reminder.calendar.title, isInDomList: reminder.calendar.title == domListName,
            notes: reminder.notes, url: reminder.url
        )
    }
}

extension CalendarSource: EventWriting {
    /// Gregorian in this device's time zone, as EventKit's dates are.
    private static var gregorian: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    private func isWritable(_ calendar: EKCalendar) -> Bool {
        CalendarTraits(
            title: calendar.title, holdsEvents: calendar.allowedEntityTypes.contains(.event),
            allowsChanges: calendar.allowsContentModifications,
            isSubscribed: calendar.type == .subscription || calendar.source?.sourceType == .subscribed,
            isBirthdays: calendar.type == .birthday
        )
        .isWritable(hiding: hiddenName, writesOnlyTo: writesOnlyTo)
    }

    /// A letter event carries its link in `url` as well as the notes, so clearing the notes in Calendar doesn't free it.
    private func readOnly(_ event: EKEvent) -> EventReadOnly? {
        EventReadOnly.reason(
            isLetter: DocumentLinks.documentID(notes: event.notes, url: event.url) != nil,
            calendarWritable: isWritable(event.calendar), hasAttendees: event.hasAttendees
        )
    }

    public func writableCalendars() -> [WritableCalendar] {
        guard access.calendar else { return [] }
        return store.calendars(for: .event).filter(isWritable)
            .map { WritableCalendar(id: $0.calendarIdentifier, title: $0.title, account: $0.source?.title ?? "Other") }
            .sorted { ($0.account, $0.title) < ($1.account, $1.title) }
    }

    public func defaultCalendarID() -> String? {
        if let calendar = store.defaultCalendarForNewEvents, access.calendar, isWritable(calendar) {
            return calendar.calendarIdentifier
        }
        return writableCalendars().first?.id
    }

    public func draft(for event: CalendarEvent) -> (draft: EventDraft, keepsOtherAlerts: Bool)? {
        guard let found = occurrence(of: event), readOnly(found) == nil else { return nil }
        let alert = Self.alert(of: found)
        let draft = EventDraft(
            title: found.title ?? "", isAllDay: found.isAllDay, start: found.startDate, end: found.endDate,
            calendarID: found.calendar.calendarIdentifier, location: found.location ?? "", notes: found.notes ?? "",
            alert: alert.alert, repeatRule: Self.repeatRule(of: found)
        )
        return (draft, alert.keepsOthers)
    }

    /// Never touches the event's `url`, attendees or time zone. Alarms and the repeat change only when the owner changed them.
    public func save(_ draft: EventDraft, editing: CalendarEvent?, span: EventSpan) throws {
        guard access.calendar else { throw EventWriteError.noAccess }
        let calendar = Self.gregorian
        guard draft.problem(calendar: calendar) == nil else { throw EventWriteError.invalid }
        guard let target = store.calendar(withIdentifier: draft.calendarID), isWritable(target)
        else { throw EventWriteError.calendarNotWritable }

        let event: EKEvent
        if let editing {
            guard let found = occurrence(of: editing) else { throw EventWriteError.notFound }
            guard readOnly(found) == nil else { throw EventWriteError.readOnly }
            event = found
        } else {
            event = EKEvent(eventStore: store)
        }
        let alertChanged = editing == nil || Self.alert(of: event).alert != draft.alert
        let repeatChanged = editing == nil || Self.repeatRule(of: event) != draft.repeatRule
        let calendarChanged = event.calendar?.calendarIdentifier != target.calendarIdentifier
        guard editing == nil || EventSpanChoice.saveAllows(
            span, isRepeating: event.hasRecurrenceRules, repeatChanged: repeatChanged, calendarChanged: calendarChanged
        ) else { throw EventWriteError.spanNotAllowed }

        let dates = draft.ekDates(calendar: calendar)
        event.title = draft.title
        event.isAllDay = draft.isAllDay
        event.startDate = dates.start
        event.endDate = dates.end
        if calendarChanged { event.calendar = target }
        event.location = draft.location.isEmpty ? nil : draft.location
        event.notes = draft.notes.isEmpty ? nil : draft.notes
        if alertChanged {
            event.alarms = draft.alert.seconds.map { [EKAlarm(relativeOffset: $0)] }
        }
        if repeatChanged, draft.repeatRule != .custom {
            event.recurrenceRules = Self.rule(for: draft.repeatRule).map { [$0] }
        }
        try store.save(event, span: Self.ekSpan(span), commit: true)
    }

    public func delete(_ event: CalendarEvent, span: EventSpan) throws {
        guard access.calendar else { throw EventWriteError.noAccess }
        guard let found = occurrence(of: event) else { throw EventWriteError.notFound }
        guard readOnly(found) == nil else { throw EventWriteError.readOnly }
        try store.remove(found, span: Self.ekSpan(span), commit: true)
    }

    /// This occurrence, not the series' first: `event(withIdentifier:)` alone returns the first, which would change the wrong day.
    private func occurrence(of event: CalendarEvent) -> EKEvent? {
        guard access.calendar, !event.eventID.isEmpty, let calendar = store.calendar(withIdentifier: event.calendarID)
        else { return nil }
        let predicate = store.predicateForEvents(
            withStart: event.start.addingTimeInterval(-86400), end: event.end.addingTimeInterval(86400), calendars: [calendar]
        )
        return store.events(matching: predicate).first { $0.eventIdentifier == event.eventID && $0.startDate == event.start }
    }

    private static func alert(of event: EKEvent) -> (alert: EventAlert, keepsOthers: Bool) {
        let offsets = (event.alarms ?? []).map { alarm in
            alarm.absoluteDate.map { $0.timeIntervalSince(event.startDate) } ?? alarm.relativeOffset
        }
        return EventAlert.from(offsets: offsets, isAllDay: event.isAllDay)
    }

    private static func repeatRule(of event: EKEvent) -> EventRepeat {
        let rules = event.recurrenceRules ?? []
        guard let rule = rules.first else { return .never }
        guard rules.count == 1 else { return .custom }
        let frequency: EventRepeat.Frequency
        switch rule.frequency {
        case .daily: frequency = .daily
        case .weekly: frequency = .weekly
        case .monthly: frequency = .monthly
        case .yearly: frequency = .yearly
        @unknown default: return .custom
        }
        let hasDays = [
            rule.daysOfTheWeek?.isEmpty, rule.daysOfTheMonth?.isEmpty, rule.daysOfTheYear?.isEmpty,
            rule.weeksOfTheYear?.isEmpty, rule.monthsOfTheYear?.isEmpty, rule.setPositions?.isEmpty,
        ].contains(false)
        return EventRepeat.from(frequency: frequency, interval: rule.interval, hasEnd: rule.recurrenceEnd != nil, hasDays: hasDays)
    }

    private static func rule(for repeatRule: EventRepeat) -> EKRecurrenceRule? {
        let frequency: EKRecurrenceFrequency
        switch repeatRule {
        case .never, .custom: return nil
        case .daily: frequency = .daily
        case .weekly: frequency = .weekly
        case .monthly: frequency = .monthly
        case .yearly: frequency = .yearly
        }
        return EKRecurrenceRule(recurrenceWith: frequency, interval: 1, end: nil)
    }

    private static func ekSpan(_ span: EventSpan) -> EKSpan {
        switch span {
        case .thisEvent: .thisEvent
        case .futureEvents: .futureEvents
        }
    }
}
