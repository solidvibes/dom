import Foundation

public enum UpcomingSection: Int, Comparable, Sendable, CaseIterable {
    case today, thisWeek, later, noDate

    public static func < (lhs: UpcomingSection, rhs: UpcomingSection) -> Bool { lhs.rawValue < rhs.rawValue }
}

public struct UpcomingItem: Equatable, Sendable, Identifiable {
    public enum Kind: Equatable, Sendable {
        case event(CalendarEvent)
        case reminder(ReminderItem)
        case birthday(Birthday, turns: Int?)
    }

    public var id: String
    public var kind: Kind
    /// `nil` only for undated Dom reminders.
    public var day: Day?
    /// `nil` for all-day events, birthdays and reminders without a time.
    public var time: Date?
    public var section: UpcomingSection
}

/// Where the List scrolls to for a chosen day.
public enum UpcomingAnchor: Equatable, Sendable {
    case top
    case item(String)
}

public struct UpcomingGroup: Equatable, Sendable {
    public var section: UpcomingSection
    public var items: [UpcomingItem]
}

/// What is coming up in the next 90 days, from the calendars and reminder lists the owner chose, and Contacts birthdays.
public struct UpcomingFeed: Sendable {
    public static let windowDays = 90

    private let calendarSource: any CalendarReading
    private let birthdaySource: any BirthdayReading
    private let showsBirthdays: Bool

    public init(calendar: any CalendarReading, birthdays: any BirthdayReading, showsBirthdays: Bool) {
        calendarSource = calendar
        birthdaySource = birthdays
        self.showsBirthdays = showsBirthdays
    }

    /// Sources without access give nothing; the screen shows its access row for them.
    public func load(now: Date = .now, calendar: Calendar = .current) async -> [UpcomingGroup] {
        let start = calendar.startOfDay(for: now)
        let end = calendar.date(byAdding: .day, value: Self.windowDays + 1, to: start)!
        async let events = calendarSource.events(from: start, to: end)
        async let reminders = calendarSource.reminders(dueBefore: end)
        let birthdays = showsBirthdays ? (try? await birthdaySource.birthdays()) ?? [] : []
        return Self.build(events: await events, reminders: await reminders, birthdays: birthdays, now: now, calendar: calendar)
    }

    public static func build(
        events: [CalendarEvent], reminders: [ReminderItem], birthdays: [Birthday], now: Date, calendar: Calendar = .current
    ) -> [UpcomingGroup] {
        let today = Day(date: now, calendar: calendar)
        let last = today.adding(days: windowDays)
        let section = sections(today: today, calendar: calendar)

        var items: [UpcomingItem] = []

        var shownDocuments = Set<DocumentID>()
        for reminder in reminders {
            if let day = reminder.dueDay {
                guard day <= last else { continue }
            } else if !reminder.isInDomList {
                continue
            }
            if let id = reminder.documentID, !reminder.isDeadline { shownDocuments.insert(id) }
            items.append(UpcomingItem(
                id: "reminder/\(reminder.id)", kind: .reminder(reminder), day: reminder.dueDay, time: reminder.dueTime,
                section: section(reminder.dueDay)
            ))
        }

        for event in events {
            // A letter's all-day event repeats its reminder; an appointment's timed event doesn't (its reminder is the evening before).
            if event.isAllDay, let id = event.documentID, shownDocuments.contains(id) { continue }
            // An event that began earlier and is still going counts as today.
            let day = max(Day(date: event.start, calendar: calendar), today)
            guard day <= last, event.end > calendar.startOfDay(for: now) else { continue }
            items.append(UpcomingItem(
                id: "event/\(event.externalID)/\(event.start.timeIntervalSince1970)", kind: .event(event), day: day,
                time: event.isAllDay ? nil : event.start, section: section(day)
            ))
        }

        for birthday in birthdays {
            guard let day = birthday.nextOccurrence(from: today), day <= last else { continue }
            items.append(UpcomingItem(
                id: "birthday/\(birthday.contactID)", kind: .birthday(birthday, turns: birthday.turns(on: day)), day: day,
                time: nil, section: section(day)
            ))
        }

        return UpcomingSection.allCases.compactMap { section in
            let inSection = items.filter { $0.section == section }.sorted(by: order)
            return inSection.isEmpty ? nil : UpcomingGroup(section: section, items: inSection)
        }
    }

    /// Today or a past day: the top. A later day: its first thing, or the first thing after it, or the last thing when nothing
    /// is that late.
    public static func anchor(for day: Day, in groups: [UpcomingGroup], today: Day) -> UpcomingAnchor {
        guard day > today else { return .top }
        let dated = groups.flatMap(\.items).filter { $0.day != nil }
        guard let last = dated.last else { return .top }
        return .item((dated.first { $0.day! >= day } ?? last).id)
    }

    /// Today (overdue included), This week or Later, relative to `today`.
    static func sections(today: Day, calendar: Calendar) -> (Day?) -> UpcomingSection {
        let weekEnd = CalendarGrid.weekDays(containing: today, calendar: calendar).last!
        return { day in
            guard let day else { return .noDate }
            if day <= today { return .today }
            return day <= weekEnd ? .thisWeek : .later
        }
    }

    /// By day, then all-day things before timed ones, then by time, then by title.
    static func order(_ lhs: UpcomingItem, _ rhs: UpcomingItem) -> Bool {
        switch (lhs.day, rhs.day) {
        case let (l?, r?) where l != r: return l < r
        case (nil, _?): return false
        case (_?, nil): return true
        default: break
        }
        switch (lhs.time, rhs.time) {
        case let (l?, r?) where l != r: return l < r
        case (nil, _?): return true
        case (_?, nil): return false
        default: return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
        }
    }
}

extension UpcomingItem {
    /// An open reminder due before today.
    public func isOverdue(today: Day) -> Bool {
        guard case .reminder = kind, let day else { return false }
        return day < today
    }

    public var title: String {
        switch kind {
        case .event(let event): event.title
        case .reminder(let reminder): reminder.title
        case .birthday(let birthday, _): birthday.name
        }
    }
}
