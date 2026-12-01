import Foundation

/// How an event repeats. `.custom` is a rule Dom can't show (every 2 weeks, an end date, chosen weekdays); it is kept
/// unchanged unless the owner picks another.
public enum EventRepeat: Hashable, Sendable {
    case never, daily, weekly, monthly, yearly, custom

    public enum Frequency: Sendable { case daily, weekly, monthly, yearly }

    /// Only every 1, with no end and no day lists, is a plain choice.
    public static func from(frequency: Frequency, interval: Int, hasEnd: Bool, hasDays: Bool) -> EventRepeat {
        guard interval == 1, !hasEnd, !hasDays else { return .custom }
        switch frequency {
        case .daily: return .daily
        case .weekly: return .weekly
        case .monthly: return .monthly
        case .yearly: return .yearly
        }
    }
}

/// One alert, in seconds relative to the start (as `EKAlarm.relativeOffset`). `.custom` is an offset Dom doesn't list:
/// shown as "Custom" and kept.
public enum EventAlert: Hashable, Sendable {
    case none
    case offset(TimeInterval)
    case custom(TimeInterval)

    /// Timed: at the time, 5, 15, 30 minutes, 1 hour, 1 day before. All-day (from midnight): on the day at 09:00,
    /// 1 day and 1 week before at 09:00.
    public static func choices(isAllDay: Bool) -> [EventAlert] {
        let allDay: [TimeInterval] = [32_400, -54_000, -572_400]
        let timed: [TimeInterval] = [0, -300, -900, -1_800, -3_600, -86_400]
        return [.none] + (isAllDay ? allDay : timed).map(EventAlert.offset)
    }

    /// The first alarm is shown; `keepsOthers` when there are more, which stay unless the alert is changed.
    public static func from(offsets: [TimeInterval], isAllDay: Bool) -> (alert: EventAlert, keepsOthers: Bool) {
        guard let first = offsets.first else { return (.none, false) }
        let alert: EventAlert = choices(isAllDay: isAllDay).contains(.offset(first)) ? .offset(first) : .custom(first)
        return (alert, offsets.count > 1)
    }

    /// The nearest choice of the other kind, so a timed offset never sits on an all-day event: "1 day before" stays
    /// a day before, anything else becomes on the day (all-day) or at the time (timed). A custom alert becomes none.
    public func remapped(toAllDay: Bool) -> EventAlert {
        guard case .offset(let seconds) = self else { return .none }
        if toAllDay { return .offset(seconds <= -86_400 ? -54_000 : 32_400) }
        return .offset(seconds >= 0 ? 0 : -86_400)
    }

    public var seconds: TimeInterval? {
        switch self {
        case .none: nil
        case .offset(let seconds), .custom(let seconds): seconds
        }
    }
}

public enum EventDraftProblem: Equatable, Sendable {
    case noTitle
    case endsBeforeStart
}

/// An event being added or edited. An all-day draft keeps EventKit's form: `start` is the first day's midnight and
/// `end` the midnight after the last day (or 23:59:59 of it); `lastDay` reads both the same.
public struct EventDraft: Hashable, Sendable {
    public var title: String
    public var isAllDay: Bool
    public var start: Date
    public var end: Date
    public var calendarID: String
    public var location: String
    public var notes: String
    public var alert: EventAlert
    public var repeatRule: EventRepeat

    public init(
        title: String = "", isAllDay: Bool, start: Date, end: Date, calendarID: String, location: String = "",
        notes: String = "", alert: EventAlert = .none, repeatRule: EventRepeat = .never
    ) {
        self.title = title
        self.isAllDay = isAllDay
        self.start = start
        self.end = end
        self.calendarID = calendarID
        self.location = location
        self.notes = notes
        self.alert = alert
        self.repeatRule = repeatRule
    }

    /// One hour on `day`: at `hour` when given; else today the next full hour (from 23:00 on, 23:00–00:00, so it stays
    /// on that day) and any other day 09:00.
    public static func new(on day: Day, hour: Int?, now: Date, calendar: Calendar, calendarID: String) -> EventDraft {
        let startHour = hour ?? (day == Day(date: now, calendar: calendar)
            ? min(calendar.component(.hour, from: now) + 1, 23)
            : 9)
        let start = day.date(hour: startHour, calendar: calendar)
        return EventDraft(
            isAllDay: false, start: start, end: calendar.date(byAdding: .hour, value: 1, to: start)!, calendarID: calendarID
        )
    }

    public static func allDay(on day: Day, calendar: Calendar, calendarID: String) -> EventDraft {
        EventDraft(
            isAllDay: true, start: day.start(in: calendar), end: day.adding(days: 1).start(in: calendar), calendarID: calendarID
        )
    }

    public func firstDay(calendar: Calendar) -> Day { Day(date: start, calendar: calendar) }

    /// The last day with time on it: an end at a midnight belongs to the day before. Can be before `firstDay` when the
    /// end is before the start.
    public func lastDay(calendar: Calendar) -> Day {
        let last = Day(date: end, calendar: calendar)
        return last.start(in: calendar) >= end ? last.adding(days: -1) : last
    }

    /// Sets an all-day draft's last day.
    public func settingLastDay(_ day: Day, calendar: Calendar) -> EventDraft {
        var draft = self
        draft.end = day.adding(days: 1).start(in: calendar)
        return draft
    }

    /// Moves the start and keeps the length: the same number of days for an all-day draft.
    public func movingStart(to date: Date, calendar: Calendar) -> EventDraft {
        var draft = self
        if isAllDay {
            let first = Day(date: date, calendar: calendar)
            let days = Self.days(from: firstDay(calendar: calendar), to: lastDay(calendar: calendar), calendar: calendar)
            draft.start = first.start(in: calendar)
            draft.end = first.adding(days: max(days, 0) + 1).start(in: calendar)
        } else {
            draft.start = date
            draft.end = date.addingTimeInterval(end.timeIntervalSince(start))
        }
        return draft
    }

    /// Keeps the days. Turning all-day off starts at 09:00 on the first day and ends at 10:00 on the last. The alert moves
    /// to the nearest choice of the new kind.
    public func settingAllDay(_ isAllDay: Bool, calendar: Calendar) -> EventDraft {
        guard isAllDay != self.isAllDay else { return self }
        let first = firstDay(calendar: calendar)
        let last = max(first, lastDay(calendar: calendar))
        var draft = self
        draft.isAllDay = isAllDay
        draft.alert = alert.remapped(toAllDay: isAllDay)
        if isAllDay {
            draft.start = first.start(in: calendar)
            draft.end = last.adding(days: 1).start(in: calendar)
        } else {
            draft.start = first.date(hour: 9, calendar: calendar)
            draft.end = last.date(hour: 10, calendar: calendar)
        }
        return draft
    }

    public func problem(calendar: Calendar) -> EventDraftProblem? {
        if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return .noTitle }
        let endsBefore = isAllDay ? lastDay(calendar: calendar) < firstDay(calendar: calendar) : end <= start
        return endsBefore ? .endsBeforeStart : nil
    }

    /// The dates EventKit is given: all-day as the first and last day's midnights (EventKit normalises the end).
    public func ekDates(calendar: Calendar) -> (start: Date, end: Date) {
        guard isAllDay else { return (start, end) }
        return (firstDay(calendar: calendar).start(in: calendar), lastDay(calendar: calendar).start(in: calendar))
    }

    private static func days(from first: Day, to last: Day, calendar: Calendar) -> Int {
        calendar.dateComponents([.day], from: first.start(in: calendar), to: last.start(in: calendar)).day ?? 0
    }
}

/// Which occurrences a save or delete changes. Mapped to `EKSpan` by `CalendarSource`.
public enum EventSpan: Hashable, Sendable {
    case thisEvent
    case futureEvents
}

/// The span choices the owner is asked for.
public enum EventSpanChoice {
    public static func forDelete(isRepeating: Bool) -> [EventSpan] {
        isRepeating ? [.thisEvent, .futureEvents] : [.thisEvent]
    }

    /// None for a single event: it is saved with `.futureEvents`, which keeps a newly added repeat. Only future events
    /// when the repeat or the calendar changed: EventKit can't move one occurrence to another calendar.
    public static func forSave(isRepeating: Bool, repeatChanged: Bool, calendarChanged: Bool) -> [EventSpan] {
        guard isRepeating else { return [] }
        return repeatChanged || calendarChanged ? [.futureEvents] : [.thisEvent, .futureEvents]
    }

    /// Whether the writer may save with `span`: any span for a single event, else only one `forSave` offers.
    public static func saveAllows(_ span: EventSpan, isRepeating: Bool, repeatChanged: Bool, calendarChanged: Bool) -> Bool {
        !isRepeating || forSave(isRepeating: true, repeatChanged: repeatChanged, calendarChanged: calendarChanged).contains(span)
    }
}

extension Day {
    fileprivate func date(hour: Int, calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }
}
