import DomCore
import Foundation

/// Where Upcoming reads from and writes events to: Calendar and Reminders, or the made-up calendar in UI tests.
protocol UpcomingSource: AnyObject, CalendarReading, EventWriting {
    var choices: UpcomingChoices { get set }
    func calendars() -> [UpcomingCalendar]
    func complete(_ reminder: ReminderItem) throws
    func changes() -> AsyncStream<Void>
}

extension CalendarSource: UpcomingSource {}

extension Calendar {
    /// Gregorian like `Day`, with this device's time zone, first weekday and region. `Calendar.current` can be
    /// Japanese or Buddhist, and its years would not match `Day`'s.
    static var grid: Calendar {
        let current = Calendar.current
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = current.timeZone
        calendar.firstWeekday = current.firstWeekday
        calendar.minimumDaysInFirstWeek = current.minimumDaysInFirstWeek
        calendar.locale = current.locale
        return calendar
    }
}
