@testable import DomCore
import Foundation
import Testing

/// A letter's appointment: a timed event in floating time and a reminder at 19:00 the evening before.
struct ToDoItemTests {
    static let berlin: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return calendar
    }()

    /// Wednesday 9 December 2026, 8:00–12:00.
    static let day = Day(year: 2026, month: 12, day: 9)!
    static let window = Appointment(start: TimeOfDay(hour: 8, minute: 0)!, end: TimeOfDay(hour: 12, minute: 0)!)!

    static func details(toDo: String? = nil, subject: String? = "Chimney sweep visit", day: Day = day, appointment: Appointment? = window) -> DocumentDetails {
        var details = ToDoWriterTests.details(toDo: toDo, dueDate: day)
        details.type = "Notice"
        details.subject = subject
        details.appointment = appointment
        return details
    }

    static func at(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        berlin.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    static func utc(_ iso: String) -> Date { try! Date(iso, strategy: .iso8601) }

    static let early = at(2026, 12, 1, 10)

    // MARK: Reminder

    @Test func theReminderIsDueAt19TheEveningBeforeWithItsAlert() throws {
        let item = try #require(ToDoItem.reminder(for: Self.details(), fileName: "a.pdf", now: Self.early, calendar: Self.berlin))
        #expect(item.appointment == Self.window)
        #expect(ToDoItem.eveningBefore(Self.day) == DateComponents(year: 2026, month: 12, day: 8, hour: 19, minute: 0))
        #expect(ToDoItem.appointmentAlarm(on: Self.day, Self.window, now: Self.early, calendar: Self.berlin) == Self.at(2026, 12, 8, 19))
    }

    @Test(arguments: [
        // Monday after the March change: Sunday 19:00 summer time.
        (Day(year: 2026, month: 3, day: 30)!, "2026-03-29T17:00:00Z"),
        // On the change day itself: Saturday 19:00 winter time, though the night before is an hour short.
        (Day(year: 2026, month: 3, day: 29)!, "2026-03-28T18:00:00Z"),
        // On the October change day: Saturday 19:00 summer time, though the night before is an hour long.
        (Day(year: 2026, month: 10, day: 25)!, "2026-10-24T17:00:00Z"),
        (Day(year: 2026, month: 10, day: 26)!, "2026-10-25T18:00:00Z"),
    ])
    func theEveningBeforeIsBuiltFromDatePartsAcrossAClockChange(day: Day, expected: String) {
        let alarm = ToDoItem.appointmentAlarm(on: day, Self.window, now: Self.at(2026, 1, 1, 0), calendar: Self.berlin)
        #expect(alarm == Self.utc(expected))
        #expect(alarm.map { Self.berlin.component(.hour, from: $0) } == 19)
    }

    @Test func aPassedEveningAlertsAnHourBeforeTheStartOrNow() {
        let afterEvening = Self.at(2026, 12, 8, 22)
        #expect(ToDoItem.appointmentAlarm(on: Self.day, Self.window, now: afterEvening, calendar: Self.berlin) == Self.at(2026, 12, 9, 7))
        let withinTheHour = Self.at(2026, 12, 9, 7, 30)
        #expect(ToDoItem.appointmentAlarm(on: Self.day, Self.window, now: withinTheHour, calendar: Self.berlin) == withinTheHour)
        #expect(ToDoItem.reminder(for: Self.details(), fileName: "a.pdf", now: withinTheHour, calendar: Self.berlin) != nil)
    }

    @Test func aPassedStartMakesNoReminder() {
        let started = Self.at(2026, 12, 9, 8)
        #expect(ToDoItem.appointmentAlarm(on: Self.day, Self.window, now: started, calendar: Self.berlin) == nil)
        #expect(ToDoItem.reminder(for: Self.details(), fileName: "a.pdf", now: started, calendar: Self.berlin) == nil)
        #expect(ToDoItem.reminder(for: Self.details(toDo: "Let the chimney sweep in"), fileName: "a.pdf", now: started, calendar: Self.berlin) == nil)
    }

    @Test func theTitleIsTheToDoElseWhatItIsWithTheWeekdayAndTimes() {
        func title(_ details: DocumentDetails) -> String? {
            ToDoItem.reminder(for: details, fileName: "a.pdf", now: Self.early, calendar: Self.berlin)?.title
        }
        #expect(title(Self.details(toDo: "Let the chimney sweep in")) == "Let the chimney sweep in")
        #expect(title(Self.details()) == "Chimney sweep visit Wed 8:00–12:00")
        #expect(title(Self.details(subject: nil)) == "Notice Wed 8:00–12:00")
        let afternoon = Appointment(start: TimeOfDay(hour: 14, minute: 30)!, end: TimeOfDay(hour: 16, minute: 0)!)!
        #expect(title(Self.details(day: Day(year: 2026, month: 12, day: 13)!, appointment: afternoon)) == "Chimney sweep visit Sun 14:30–16:00")
    }

    @Test func withoutAnAppointmentTheReminderIsAsBefore() {
        #expect(ToDoItem.reminder(for: Self.details(appointment: nil), fileName: "a.pdf", now: Self.early, calendar: Self.berlin) == nil)
        let item = ToDoItem.reminder(for: Self.details(toDo: "Pay", appointment: nil), fileName: "a.pdf", now: Self.early, calendar: Self.berlin)
        #expect(item?.title == "Pay")
        #expect(item?.appointment == nil)
    }

    @Test func anAppointmentWithoutADueDateCountsNot() {
        var details = Self.details()
        details.dueDate = nil
        #expect(ToDoItem.reminder(for: details, fileName: "a.pdf", now: Self.early, calendar: Self.berlin) == nil)
        #expect(ToDoItem.event(for: details, fileName: "a.pdf", now: Self.early, calendar: Self.berlin) == nil)
    }

    // MARK: Event

    @Test func theEventRunsFromStartToEndInFloatingTime() throws {
        let item = try #require(ToDoItem.event(for: Self.details(), fileName: "a.pdf", now: Self.early, calendar: Self.berlin))
        #expect(item.title == "Due: Notice from Lichtwerke")
        let berlin = try #require(item.eventTimes(calendar: Self.berlin))
        #expect(berlin.start == Self.at(2026, 12, 9, 8))
        #expect(berlin.end == Self.at(2026, 12, 9, 12))
        var tokyo = Calendar(identifier: .gregorian)
        tokyo.timeZone = try #require(TimeZone(identifier: "Asia/Tokyo"))
        let there = try #require(item.eventTimes(calendar: tokyo))
        #expect(tokyo.dateComponents([.day, .hour, .minute], from: there.start) == DateComponents(day: 9, hour: 8, minute: 0),
                "8:00 on the letter is 8:00 wherever the owner is")
    }

    @Test func aPassedEndMakesNoEventButAStartedOneStays() {
        #expect(ToDoItem.event(for: Self.details(), fileName: "a.pdf", now: Self.at(2026, 12, 9, 12), calendar: Self.berlin) == nil)
        #expect(ToDoItem.event(for: Self.details(), fileName: "a.pdf", now: Self.at(2026, 12, 9, 11), calendar: Self.berlin) != nil)
    }

    @Test func withoutAnAppointmentTheEventIsAllDay() throws {
        let item = try #require(ToDoItem.event(for: Self.details(appointment: nil), fileName: "a.pdf", now: Self.early, calendar: Self.berlin))
        #expect(item.appointment == nil)
        #expect(item.eventTimes(calendar: Self.berlin) == nil)
    }

    // MARK: Stored value

    @Test func theDetailsKeyIsStartAndEnd() throws {
        var details = Self.details()
        let json = String(decoding: try JSONEncoder().encode(details), as: UTF8.self)
        #expect(json.contains(#""appointment":{"end":"12:00","start":"08:00"}"#) || json.contains(#""appointment":{"start":"08:00","end":"12:00"}"#))
        details = try JSONDecoder().decode(DocumentDetails.self, from: Data(json.utf8))
        #expect(details.appointment == Self.window)
    }

    @Test(arguments: [
        #"{"start":"12:00","end":"08:00"}"#, #"{"start":"8 Uhr","end":"12:00"}"#, #"{"start":"08:00"}"#, #""08:00""#,
    ])
    func anOddValueReadsAsNone(value: String) throws {
        var fields = try JSONDecoder().decode([String: JSONValue].self, from: JSONEncoder().encode(Self.details(appointment: nil)))
        fields["appointment"] = try JSONDecoder().decode(JSONValue.self, from: Data(value.utf8))
        let details = try JSONDecoder().decode(DocumentDetails.self, from: JSONEncoder().encode(fields))
        #expect(details.appointment == nil)
    }
}
