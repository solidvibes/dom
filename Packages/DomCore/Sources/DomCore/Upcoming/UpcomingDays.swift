import Foundation

/// A mark under a day number in Week and Month.
public enum DayMark: Hashable, Sendable {
    /// Dom blue: a to-do in Dom's own list.
    case domToDo
    /// An event or a reminder from another list: a plain dot.
    case other
    case birthday
}

/// What each day in a range holds, for Day, Week and Month. Read live; nothing is kept.
public struct UpcomingDays: Equatable, Sendable {
    public var byDay: [Day: [UpcomingItem]]
    /// Open reminders due before today, shown first on today's Day.
    public var overdue: [UpcomingItem]

    public init(byDay: [Day: [UpcomingItem]] = [:], overdue: [UpcomingItem] = []) {
        self.byDay = byDay
        self.overdue = overdue
    }

    public func items(on day: Day) -> [UpcomingItem] { byDay[day] ?? [] }

    /// What the Mac calendar draws on a day: overdue reminders sit on today, not on their old day.
    public func calendarItems(on day: Day, today: Day) -> [UpcomingItem] {
        if day == today { return overdue + items(on: day) }
        guard day < today else { return items(on: day) }
        return items(on: day).filter { if case .reminder = $0.kind { false } else { true } }
    }

    /// Reads the range from Calendar, Reminders and Contacts, off the main actor.
    @concurrent
    public static func load(
        range: ClosedRange<Day>, source: any CalendarReading, birthdays: any BirthdayReading, showsBirthdays: Bool,
        now: Date = .now, calendar: Calendar
    ) async -> UpcomingDays {
        let start = range.lowerBound.start(in: calendar)
        let end = range.upperBound.adding(days: 1).start(in: calendar)
        async let events = source.events(from: start, to: end)
        async let reminders = source.reminders(dueBefore: end)
        let found = showsBirthdays ? (try? await birthdays.birthdays()) ?? [] : []
        return build(
            events: await events, reminders: await reminders, birthdays: found, range: range,
            today: Day(date: now, calendar: calendar), calendar: calendar
        )
    }

    public static func build(
        events: [CalendarEvent], reminders: [ReminderItem], birthdays: [Birthday], range: ClosedRange<Day>, today: Day,
        calendar: Calendar
    ) -> UpcomingDays {
        let section = UpcomingFeed.sections(today: today, calendar: calendar)
        var byDay: [Day: [UpcomingItem]] = [:]
        var overdue: [UpcomingItem] = []
        func add(_ item: UpcomingItem, on day: Day) { byDay[day, default: []].append(item) }

        var shownDocuments = Set<DocumentID>()
        for reminder in reminders {
            guard let day = reminder.dueDay else { continue }
            if let id = reminder.documentID, !reminder.isDeadline { shownDocuments.insert(id) }
            let item = UpcomingItem(
                id: "reminder/\(reminder.id)", kind: .reminder(reminder), day: day, time: reminder.dueTime, section: section(day)
            )
            if day < today { overdue.append(item) }
            if range.contains(day) { add(item, on: day) }
        }

        for event in events {
            // A letter's all-day event repeats its reminder; an appointment's timed event doesn't (its reminder is the evening before).
            if event.isAllDay, let id = event.documentID, shownDocuments.contains(id) { continue }
            let covered = coveredDays(of: event, calendar: calendar)
            let first = covered.lowerBound
            var day = max(first, range.lowerBound)
            let last = min(covered.upperBound, range.upperBound)
            while day <= last {
                defer { day = day.adding(days: 1) }
                let time = event.isAllDay || day != first ? nil : event.start
                add(UpcomingItem(
                    id: "event/\(event.externalID)/\(event.start.timeIntervalSince1970)/\(day)", kind: .event(event), day: day,
                    time: time, section: section(day)
                ), on: day)
            }
        }

        for birthday in birthdays {
            for day in birthday.occurrences(in: range) {
                add(UpcomingItem(
                    id: "birthday/\(birthday.contactID)/\(day)", kind: .birthday(birthday, turns: birthday.turns(on: day)),
                    day: day, time: nil, section: section(day)
                ), on: day)
            }
        }

        return UpcomingDays(
            byDay: byDay.mapValues { $0.sorted(by: UpcomingFeed.order) }, overdue: overdue.sorted(by: UpcomingFeed.order)
        )
    }

    /// The days an event covers: its first day to the last day it still has time on. An all-day end comes back from
    /// EventKit as the next midnight or as 23:59:59; both give the same last day. An event with no length is its first day.
    public static func coveredDays(of event: CalendarEvent, calendar: Calendar) -> ClosedRange<Day> {
        let first = Day(date: event.start, calendar: calendar)
        guard event.end > event.start else { return first...first }
        var last = Day(date: event.end, calendar: calendar)
        if last.start(in: calendar) >= event.end { last = last.adding(days: -1) }
        return first...max(first, last)
    }

    /// At most three: Dom to-dos first, then events and reminders in their order, then birthdays.
    public static func marks(for items: [UpcomingItem]) -> [DayMark] {
        var domToDos: [DayMark] = []
        var others: [DayMark] = []
        var birthdays: [DayMark] = []
        for item in items {
            switch item.kind {
            case .reminder(let reminder) where reminder.isInDomList: domToDos.append(.domToDo)
            case .reminder, .event: others.append(.other)
            case .birthday: birthdays.append(.birthday)
            }
        }
        return Array((domToDos + others + birthdays).prefix(3))
    }

    /// What VoiceOver reads for a day: "Today, Tuesday 15 December. 1 overdue: Renew passport. 2 things: Pay Lichtwerke, Team lunch."
    /// Overdue reminders on today come first; on any other day a reminder is just a thing.
    public static func spokenLabel(day: Day, items: [UpcomingItem], today: Day, calendar: Calendar, locale: Locale) -> String {
        let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).weekday(.wide).day().month(.wide)
        let date = day.start(in: calendar).formatted(style)
        let title = day == today ? "Today, \(date)." : "\(date)."
        guard !items.isEmpty else { return "\(title) Nothing on this day." }

        let isOverdue = { (item: UpcomingItem) in day == today && item.isOverdue(today: today) }
        let overdue = items.filter(isOverdue)
        let rest = items.filter { !isOverdue($0) }
        var sentences = [title]
        if !overdue.isEmpty { sentences.append("\(overdue.count) overdue: \(spoken(overdue)).") }
        if !rest.isEmpty { sentences.append("\(rest.count) \(rest.count == 1 ? "thing" : "things"): \(spoken(rest)).") }
        return sentences.joined(separator: " ")
    }

    private static func spoken(_ items: [UpcomingItem]) -> String {
        let titles = items.prefix(3).map { $0.title.isEmpty ? "No title" : $0.title }
        let more = items.count - titles.count
        return titles.joined(separator: ", ") + (more > 0 ? ", and \(more) more" : "")
    }
}
