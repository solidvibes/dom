import Foundation

/// A calendar Dom may add events to and change events in.
public struct WritableCalendar: Hashable, Sendable, Identifiable {
    /// `calendarIdentifier`.
    public var id: String
    public var title: String
    public var account: String

    public init(id: String, title: String, account: String) {
        self.id = id
        self.title = title
        self.account = account
    }
}

/// Why Dom won't change an event.
public enum EventReadOnly: Hashable, Sendable {
    /// Subscribed, holiday or birthday calendars, ones that can't be modified, and in Dom Test any calendar but its own.
    case calendar
    /// It has attendees: changing it could message other people.
    case invitation
    /// Dom made it for a letter; its due date changes on the letter.
    case letter

    /// The first reason that applies: letter, then calendar, then invitation.
    public static func reason(isLetter: Bool, calendarWritable: Bool, hasAttendees: Bool) -> EventReadOnly? {
        if isLetter { return .letter }
        if !calendarWritable { return .calendar }
        if hasAttendees { return .invitation }
        return nil
    }
}

/// What decides whether Dom may write to a calendar, read from `EKCalendar` by `CalendarSource`.
public struct CalendarTraits: Sendable {
    public var title: String
    public var holdsEvents: Bool
    public var allowsChanges: Bool
    /// A subscription calendar, or one in a subscribed account.
    public var isSubscribed: Bool
    public var isBirthdays: Bool

    public init(title: String, holdsEvents: Bool, allowsChanges: Bool, isSubscribed: Bool, isBirthdays: Bool) {
        self.title = title
        self.holdsEvents = holdsEvents
        self.allowsChanges = allowsChanges
        self.isSubscribed = isSubscribed
        self.isBirthdays = isBirthdays
    }

    /// Event calendars that can be modified, not subscribed or birthdays, not the other flavor's, and when
    /// `writesOnlyTo` is set (Dom Test) only that one.
    public func isWritable(hiding hiddenName: String, writesOnlyTo: String?) -> Bool {
        holdsEvents && allowsChanges && !isSubscribed && !isBirthdays && title != hiddenName
            && writesOnlyTo.map { title == $0 } ?? true
    }
}

public enum EventWriteError: Error {
    case noAccess
    case notFound
    case readOnly
    case calendarNotWritable
    case invalid
    /// "This Event Only" on a repeating event whose repeat or calendar changed: EventKit would split or move the series.
    case spanNotAllowed
}

/// Adds, changes and deletes events in Apple's Calendar, only on the owner's tap. Dom keeps no copy.
public protocol EventWriting {
    /// Sorted by account, then title.
    func writableCalendars() -> [WritableCalendar]
    func defaultCalendarID() -> String?
    /// Read fresh from the store (alarms, repeat); `nil` when the occurrence is gone or read-only.
    func draft(for event: CalendarEvent) -> (draft: EventDraft, keepsOtherAlerts: Bool)?
    /// Adds the draft when `editing` is nil. Throws for a read-only event or a calendar not in `writableCalendars()`.
    func save(_ draft: EventDraft, editing: CalendarEvent?, span: EventSpan) throws
    func delete(_ event: CalendarEvent, span: EventSpan) throws
}
