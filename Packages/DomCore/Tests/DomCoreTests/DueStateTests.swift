import DomCore
import Foundation
import Testing

struct DueStateTests {
    let today = Day(year: 2026, month: 11, day: 29)!

    func details(due: Day?, toDo: String? = "Pay the bill", reminder: Bool = false, reminderOff: Bool? = nil) -> DocumentDetails {
        var details = DocumentDetails(
            id: DocumentID(hex: String(repeating: "2a", count: 32))!, state: .ready, folder: "Inbox", fileName: "x.pdf",
            fileSize: 1, originalFileName: "x.pdf", addedAt: Date(timeIntervalSince1970: 0)
        )
        details.dueDate = due
        details.toDo = toDo
        details.reminder = reminder ? ExternalItem(externalID: "made-up-reminder") : nil
        details.reminderOff = reminderOff
        return details
    }

    @Test func noDueDate() {
        #expect(DueState.of(due: nil, today: today, hasReminder: false) == .none)
        #expect(DueState.of(due: nil, today: today, hasReminder: true) == .none)
    }

    @Test func todayAndLaterAreUpcoming() {
        #expect(DueState.of(due: today, today: today, hasReminder: false) == .upcoming)
        #expect(DueState.of(due: today.adding(days: 1), today: today, hasReminder: false) == .upcoming)
    }

    @Test func pastWithAndWithoutReminder() {
        let yesterday = today.adding(days: -1)
        #expect(DueState.of(due: yesterday, today: today, hasReminder: false) == .past)
        #expect(DueState.of(due: yesterday, today: today, hasReminder: true) == .pastWithReminder)
        #expect(DueState.of(details(due: yesterday, reminder: true), today: today) == .pastWithReminder)
    }

    @Test func pastLineNeedsToDoNoReminderAndNotTurnedOff() {
        let past = today.adding(days: -14)
        #expect(DueState.showsPastLine(details: details(due: past), today: today))
        #expect(!DueState.showsPastLine(details: details(due: past, toDo: nil), today: today))
        #expect(!DueState.showsPastLine(details: details(due: past, reminder: true), today: today))
        #expect(!DueState.showsPastLine(details: details(due: past, reminderOff: true), today: today))
        #expect(!DueState.showsPastLine(details: details(due: today), today: today))
        #expect(!DueState.showsPastLine(details: details(due: nil), today: today))
    }
}
