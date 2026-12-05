@testable import DomCore
import Foundation
import Testing

struct ToDoWriterTests {
    static let id = DocumentID(hex: String(repeating: "ab", count: 32))!
    static let other = DocumentID(hex: String(repeating: "cd", count: 32))!
    /// 31 Oct 2026.
    static let now = Date(timeIntervalSince1970: 1_793_481_243)

    static func details(toDo: String?, dueDate: Day?) -> DocumentDetails {
        var details = DocumentDetails(
            id: id, state: .ready, folder: "Inbox", fileName: "Scan.pdf", fileSize: 1,
            originalFileName: "Scan.pdf", addedAt: .now
        )
        details.sender = "Lichtwerke"
        details.type = "Electricity bill"
        details.toDo = toDo
        details.dueDate = dueDate
        return details
    }

    @Test func alarmIsNineTheDayBeforeWhileAhead() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Berlin"))
        let due = Day(year: 2026, month: 11, day: 15)!
        let early = calendar.date(from: DateComponents(year: 2026, month: 11, day: 1))!
        let alarm = try #require(ToDoItem.alarmDate(title: "Renew passport", dueDate: due, now: early, calendar: calendar))
        #expect(calendar.dateComponents([.year, .month, .day, .hour, .minute], from: alarm)
            == DateComponents(year: 2026, month: 11, day: 14, hour: 9, minute: 0))
        let tooLate = calendar.date(from: DateComponents(year: 2026, month: 11, day: 14, hour: 9, minute: 1))!
        #expect(ToDoItem.alarmDate(title: "Renew passport", dueDate: due, now: tooLate, calendar: calendar) == nil)
    }

    @Test func objectionsAlarmAWeekAheadAndPaymentsThreeDays() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Berlin"))
        let due = Day(year: 2026, month: 11, day: 15)!
        func alarm(_ title: String, now: DateComponents) -> DateComponents? {
            ToDoItem.alarmDate(title: title, dueDate: due, now: calendar.date(from: now)!, calendar: calendar)
                .map { calendar.dateComponents([.year, .month, .day, .hour, .minute], from: $0) }
        }
        let early = DateComponents(year: 2026, month: 11, day: 1)
        #expect(alarm(LetterObjection.toDo, now: early) == DateComponents(year: 2026, month: 11, day: 8, hour: 9, minute: 0))
        #expect(alarm("Pay Lichtwerke €84.20", now: early) == DateComponents(year: 2026, month: 11, day: 12, hour: 9, minute: 0))
        let late = DateComponents(year: 2026, month: 11, day: 13, hour: 8)
        #expect(alarm(LetterObjection.toDo, now: late) == DateComponents(year: 2026, month: 11, day: 13, hour: 9, minute: 0),
                "A passed alert day moves to the next 09:00")
        let evening = DateComponents(year: 2026, month: 11, day: 13, hour: 18)
        #expect(alarm("Pay Lichtwerke €84.20", now: evening) == DateComponents(year: 2026, month: 11, day: 14, hour: 9, minute: 0))
        #expect(alarm("Pay Lichtwerke €84.20", now: DateComponents(year: 2026, month: 11, day: 15, hour: 10)) == nil)
    }

    @Test func reminderOnlyWithAToDo() {
        #expect(ToDoItem.reminder(for: Self.details(toDo: nil, dueDate: nil), fileName: "a.pdf", now: Self.now) == nil)
        let item = ToDoItem.reminder(for: Self.details(toDo: "Pay Lichtwerke €84.20", dueDate: nil), fileName: "a.pdf", now: Self.now)
        #expect(item?.title == "Pay Lichtwerke €84.20")
    }

    @Test func eventOnlyWithADueDateAndTitleFallsBack() {
        let due = Day(year: 2026, month: 11, day: 15)!
        #expect(ToDoItem.event(for: Self.details(toDo: "Pay", dueDate: nil), fileName: "a.pdf", now: Self.now) == nil)
        #expect(ToDoItem.event(for: Self.details(toDo: "Pay", dueDate: due), fileName: "a.pdf", now: Self.now)?.title == "Pay")
        #expect(ToDoItem.event(for: Self.details(toDo: nil, dueDate: due), fileName: "a.pdf", now: Self.now)?.title
            == "Due: Electricity bill from Lichtwerke")
    }

    @Test func notesCarryNameAndLink() {
        let item = ToDoItem.reminder(for: Self.details(toDo: "Pay", dueDate: nil), fileName: "2026-10-28 · Lichtwerke.pdf", now: Self.now)!
        #expect(item.notes == "2026-10-28 · Lichtwerke.pdf\ndom://document/\(Self.id.hex)")
        #expect(DomLink.notes(item.notes, contain: Self.id))
    }

    struct FakeItem: Equatable {
        let externalID: String
        let notes: String?
    }

    @Test func findsByExternalIDThenByLinkInNotes() async {
        let mine = FakeItem(externalID: "x1", notes: "a.pdf\n\(DomLink.url(for: Self.id).absoluteString)")
        let unrelated = FakeItem(externalID: "x2", notes: "Buy milk")
        let otherDocument = FakeItem(externalID: "x3", notes: DomLink.url(for: Self.other).absoluteString)
        let items = [unrelated, otherDocument, mine]
        var item = ToDoItem(id: Self.id, title: "Pay", dueDate: nil, fileName: "a.pdf", existing: ExternalItem(externalID: "x1"))

        func find() async -> FakeItem? {
            await ToDoItem.find(
                existing: item.existing, byExternalID: { id in items.first { $0.externalID == id } }, candidates: { items },
                notes: \.notes, matching: { DomLink.notes($0, contain: item.id) }
            )
        }

        #expect(await find() == mine)
        item.existing = ExternalItem(externalID: "gone")
        #expect(await find() == mine)
        item.existing = nil
        #expect(await find() == mine)
        item.id = DocumentID(hex: String(repeating: "ef", count: 32))!
        #expect(await find() == nil)
    }

    @Test func deadlineFoundByIDThenByItsDeadlineLinkOnly() async {
        let toDo = FakeItem(externalID: "x1", notes: "a.pdf\n\(DomLink.url(for: Self.id).absoluteString)")
        let deadline = FakeItem(externalID: "x2", notes: "a.pdf\n\(DomLink.deadlineURL(for: Self.id).absoluteString)")
        let otherDeadline = FakeItem(externalID: "x3", notes: DomLink.deadlineURL(for: Self.other).absoluteString)
        var item = DeadlineItem(
            link: DomLink.deadlineURL(for: Self.id), title: "Book TÜV: 1 Mar 2036", dueDay: Day(year: 2036, month: 2, day: 2)!,
            label: "a.pdf", existing: ExternalItem(externalID: "x3")
        )
        #expect(item.notes == "a.pdf\ndom://deadline/\(Self.id.hex)")

        func find(_ items: [FakeItem]) async -> FakeItem? {
            await ToDoItem.find(
                existing: item.existing, byExternalID: { id in items.first { $0.externalID == id } }, candidates: { items },
                notes: \.notes, matching: { DomLink.notes($0, containLink: item.link) }
            )
        }

        #expect(await find([toDo, deadline, otherDeadline]) == otherDeadline)
        item.existing = nil
        #expect(await find([toDo, otherDeadline, deadline]) == deadline)
        #expect(await find([toDo, otherDeadline]) == nil)
    }

    @Test func aCardDeadlineIsFoundByItsWholeLink() async {
        let card = CardID(hex: "5f2c9e1a7b3d4e60")!
        let bank = FakeItem(externalID: "x1", notes: "VW Golf\n\(DomLink.cardURL(for: card, slot: "bank").absoluteString)")
        let instance = FakeItem(externalID: "x2", notes: "VW Golf\n\(DomLink.cardURL(for: card, slot: "bank·de89").absoluteString)")
        let item = DeadlineItem(
            link: DomLink.cardURL(for: card, slot: "bank"), title: "Book TÜV", dueDay: Day(year: 2036, month: 2, day: 2)!,
            label: "VW Golf", existing: nil
        )
        let found = await ToDoItem.find(
            existing: nil, byExternalID: { _ in nil as FakeItem? }, candidates: { [instance, bank] },
            notes: \.notes, matching: { DomLink.notes($0, containLink: item.link) }
        )
        #expect(found == bank)
        #expect(item.notes == "VW Golf\ndom://card/5f2c9e1a7b3d4e60/bank")
    }

    @Test func deadlineAlarmIsNineOnTheDueDay() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Berlin"))
        let due = Day(year: 2027, month: 11, day: 2)!
        let early = calendar.date(from: DateComponents(year: 2026, month: 11, day: 29))!
        let alarm = try #require(DeadlineItem.alarmDate(dueDay: due, now: early, calendar: calendar))
        #expect(calendar.dateComponents([.year, .month, .day, .hour, .minute], from: alarm)
            == DateComponents(year: 2027, month: 11, day: 2, hour: 9, minute: 0))
        let tooLate = calendar.date(from: DateComponents(year: 2027, month: 11, day: 2, hour: 9, minute: 1))!
        #expect(DeadlineItem.alarmDate(dueDay: due, now: tooLate, calendar: calendar) == nil)
    }

    @Test func usesItsOwnListAndCalendarName() {
        #expect(ToDoWriter(name: "Dom Test").name == "Dom Test")
        let calendars = ["Home", "Dom", "Dom Test"]
        #expect(ToDoWriter.named("Dom Test", in: calendars, title: { $0 }) == "Dom Test")
        #expect(ToDoWriter.named("Dom", in: calendars, title: { $0 }) == "Dom")
        #expect(ToDoWriter.named("Dom Test", in: ["Home", "Dom"], title: { $0 }) == nil)
    }
}

/// Where Dom's list or calendar is made when there is none: never in an account that doesn't take that kind.
struct ToDoSourceTests {
    struct Source: Equatable {
        let title: String
        var iCloud = false
        var takes = true
    }

    func pick(_ sources: [Source], default fallback: Source? = nil) -> Source? {
        ToDoWriter.source(in: sources, default: fallback, isICloud: \.iCloud, takes: \.takes)
    }

    @Test func iCloudWhenItTakesThisKind() {
        let iCloud = Source(title: "iCloud", iCloud: true)
        #expect(pick([Source(title: "On My Mac"), iCloud], default: Source(title: "On My Mac")) == iCloud)
    }

    @Test func notAnICloudAccountThatDoesntTakeIt() {
        let other = Source(title: "Other iCloud", iCloud: true, takes: false)
        let fallback = Source(title: "Default")
        #expect(pick([other], default: fallback) == fallback)
    }

    @Test func theFirstThatTakesItWithoutADefault() {
        let mac = Source(title: "On My Mac")
        #expect(pick([Source(title: "Subscribed", takes: false), mac]) == mac)
    }

    @Test func noneWhenNothingTakesIt() {
        #expect(pick([Source(title: "Subscribed", takes: false)]) == nil)
    }
}
