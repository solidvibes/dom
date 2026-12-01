import DomCore
@testable import DomSorting
import Foundation
import Testing

struct DeadlineRemindersTests {
    static let today = Day(year: 2026, month: 11, day: 29)!
    static let now = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 11, day: 29, hour: 12))!

    static func id(_ n: Int) -> DocumentID {
        DocumentID(hex: String(repeating: String(format: "%02x", n), count: 32))!
    }

    static func policy(end: Day = Day(year: 2027, month: 12, day: 31)!, covers: String = "car") -> Facts {
        var facts = Facts(kind: .insurance, thing: "VW Golf · K-AB 1234")
        facts["insurer"] = .text("Kestrel")
        facts["covers"] = .text(covers)
        facts["end"] = .day(end)
        facts["noticePeriod"] = .period(FactPeriod(count: 1, unit: .month))
        return facts
    }

    static func letter(_ n: Int, folder: String = "Car/Insurance", date: Day, facts: Facts?) -> DocumentDetails {
        var details = DocumentDetails(
            id: id(n), state: folder == DomFolder.inboxName ? .ready : .filed, folder: folder, fileName: "Policy \(n).pdf",
            fileSize: 1, originalFileName: "Scan.pdf", addedAt: now
        )
        details.documentDate = date
        details.facts = facts
        return details
    }

    let temp: TempFolder
    let store: DetailsStore
    let toDo = FakeToDo()

    init() throws {
        temp = try TempFolder()
        store = DetailsStore(folder: DomFolder(root: temp.url))
    }

    /// Writes the letters, runs one reconcile, and returns every letter as stored afterwards.
    @discardableResult
    func run(_ letters: [DocumentDetails], today: Day = DeadlineRemindersTests.today) async throws -> [DocumentDetails] {
        for letter in letters where try store.read(letter.id) == nil { try store.write(letter) }
        let library = try letters.map { try #require(try store.read($0.id)) }
        _ = await DeadlineReminders(store: store, writer: toDo).run(library: library, today: today, now: Self.now)
        return try letters.map { try #require(try store.read($0.id)) }
    }

    @Test func oneReminderAndASecondRunMakesNone() async throws {
        let letter = Self.letter(1, date: Day(year: 2026, month: 11, day: 12)!, facts: Self.policy())
        let stored = try await run([letter])
        #expect(toDo.deadlineCalls == [.save(DeadlineItem(
            id: letter.id, title: "Last day to cancel Kestrel car insurance: 30 Nov 2027",
            dueDay: Day(year: 2027, month: 11, day: 2)!, fileName: "Policy 1.pdf", existing: nil
        ))])
        #expect(stored[0].deadlineReminder == DeadlineReminder(deadline: Day(year: 2027, month: 11, day: 30)!, externalID: "deadline-1"))
        try await run([letter])
        #expect(toDo.deadlineCalls.count == 1)
    }

    @Test func aRestartMakesNone() async throws {
        let h = try Harness()
        let url = h.folder.root.appending(path: "Car/Policy.pdf")
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("Made-up policy".utf8).write(to: url)
        var details = DocumentDetails(
            id: try DocumentID.of(fileAt: url), state: .filed, folder: "Car", fileName: "Policy.pdf", fileSize: 14,
            originalFileName: "Scan.pdf", addedAt: Harness.today
        )
        details.facts = Self.policy()
        try DetailsStore(folder: h.folder).write(details)
        await h.sorter().sortInbox()
        await h.sorter().sortInbox()
        #expect(h.toDo.deadlineCalls.count == 1)
        #expect(try DetailsStore(folder: h.folder).read(details.id)?.deadlineReminder?.externalID == "deadline-1")
    }

    @Test func aPastDeadlineGetsNone() async throws {
        var facts = Facts(kind: .checkDue)
        facts["what"] = .text("TÜV")
        facts["nextDue"] = .day(Day(year: 2026, month: 11, day: 1)!)
        try await run([Self.letter(1, folder: "Car", date: Day(year: 2024, month: 11, day: 1)!, facts: facts)])
        #expect(toDo.deadlineCalls.isEmpty)
    }

    @Test func aRolledForwardDeadlineGetsANewOne() async throws {
        var letter = Self.letter(1, date: Day(year: 2025, month: 11, day: 1)!, facts: Self.policy(end: Day(year: 2025, month: 12, day: 31)!))
        letter.deadlineReminder = DeadlineReminder(deadline: Day(year: 2025, month: 11, day: 30)!, externalID: "old")
        let stored = try await run([letter])
        #expect(toDo.deadlineCalls == [.save(DeadlineItem(
            id: letter.id, title: "Last day to cancel Kestrel car insurance: 30 Nov 2026",
            dueDay: Self.today, fileName: "Policy 1.pdf", existing: nil
        ))])
        #expect(stored[0].deadlineReminder == DeadlineReminder(deadline: Day(year: 2026, month: 11, day: 30)!, externalID: "deadline-1"))
    }

    @Test func pastTheTwoYearCapTheOpenOneIsCompleted() async throws {
        var letter = Self.letter(1, date: Day(year: 2023, month: 11, day: 1)!, facts: Self.policy(end: Day(year: 2023, month: 12, day: 31)!))
        letter.deadlineReminder = DeadlineReminder(deadline: Day(year: 2025, month: 11, day: 30)!, externalID: "open")
        let stored = try await run([letter])
        #expect(toDo.deadlineCalls.map(\.kindName) == ["complete"])
        #expect(stored[0].deadlineReminder == DeadlineReminder(deadline: Day(year: 2025, month: 11, day: 30)!, externalID: "open", completed: true))
        try await run([letter])
        #expect(toDo.deadlineCalls.count == 1)
    }

    @Test func anEditedDeadlineIsUpdated() async throws {
        var letter = Self.letter(1, date: Day(year: 2026, month: 11, day: 12)!, facts: Self.policy(end: Day(year: 2028, month: 12, day: 31)!))
        letter.deadlineReminder = DeadlineReminder(deadline: Day(year: 2027, month: 11, day: 30)!, externalID: "open")
        let stored = try await run([letter])
        #expect(toDo.deadlineCalls == [.update(DeadlineItem(
            id: letter.id, title: "Last day to cancel Kestrel car insurance: 30 Nov 2028",
            dueDay: Day(year: 2028, month: 11, day: 2)!, fileName: "Policy 1.pdf", existing: ExternalItem(externalID: "open")
        ))])
        #expect(stored[0].deadlineReminder == DeadlineReminder(deadline: Day(year: 2028, month: 11, day: 30)!, externalID: "open"))
    }

    @Test func aDeadlineRemovedInEditIsCompleted() async throws {
        var facts = Self.policy()
        facts["end"] = nil
        var letter = Self.letter(1, date: Day(year: 2026, month: 11, day: 12)!, facts: facts)
        letter.factsEdited = true
        letter.deadlineReminder = DeadlineReminder(deadline: Day(year: 2027, month: 11, day: 30)!, externalID: "open")
        let stored = try await run([letter])
        #expect(toDo.deadlineCalls.map(\.kindName) == ["complete"])
        #expect(stored[0].deadlineReminder?.completed == true)
    }

    @Test func replacedOnceTheNewLetterIsFiledIsCompletedOnce() async throws {
        var old = Self.letter(1, date: Day(year: 2025, month: 11, day: 10)!, facts: Self.policy())
        old.deadlineReminder = DeadlineReminder(deadline: Day(year: 2027, month: 11, day: 30)!, externalID: "old")
        var new = Self.letter(2, folder: DomFolder.inboxName, date: Day(year: 2026, month: 11, day: 12)!, facts: Self.policy(end: Day(year: 2028, month: 12, day: 31)!))
        new.replaces = old.id

        try await run([old, new])
        #expect(!toDo.deadlineCalls.contains { $0.kindName == "complete" }, "Nothing yet while the new letter is in Inbox")
        #expect(toDo.deadlineCalls.map(\.kindName) == ["save"])

        var filed = try #require(try store.read(new.id))
        filed.folder = "Car/Insurance"
        filed.state = .filed
        try store.write(filed)
        let stored = try await run([old, new])
        #expect(toDo.deadlineCalls.map(\.kindName) == ["save", "complete"])
        #expect(stored[0].deadlineReminder?.completed == true)

        try await run([old, new])
        #expect(toDo.deadlineCalls.count == 2)
    }

    @Test func theOlderSideOfAnOpenSuggestionGetsNone() async throws {
        let old = Self.letter(1, date: Day(year: 2025, month: 11, day: 10)!, facts: Self.policy(end: Day(year: 2027, month: 12, day: 31)!))
        let new = Self.letter(2, date: Day(year: 2026, month: 11, day: 12)!, facts: Self.policy(end: Day(year: 2028, month: 12, day: 31)!))
        let stored = try await run([old, new])
        #expect(toDo.deadlineCalls.map(\.kindName) == ["save"])
        #expect(stored[0].deadlineReminder == nil)
        #expect(stored[1].deadlineReminder?.deadline == Day(year: 2028, month: 11, day: 30))
    }

    @Test func noNewOneWhileItsTopFolderIsReadAgain() async throws {
        let letter = Self.letter(1, date: Day(year: 2026, month: 11, day: 12)!, facts: Self.policy())
        var asked = Self.letter(2, folder: "Car", date: Day(year: 2026, month: 1, day: 1)!, facts: nil)
        asked.readFactsAgain = Self.now
        let elsewhere = Self.letter(3, folder: "Apartment", date: Day(year: 2026, month: 11, day: 12)!, facts: Self.policy())
        try await run([letter, asked, elsewhere])
        #expect(toDo.deadlineCalls.count == 1)
        #expect(try store.read(letter.id)?.deadlineReminder == nil)
        #expect(try store.read(elsewhere.id)?.deadlineReminder != nil)
    }

    @Test func accessOffRecordsNothingAndTheNextRunMakesIt() async throws {
        let letter = Self.letter(1, date: Day(year: 2026, month: 11, day: 12)!, facts: Self.policy())
        toDo.access = ToDoAccess(reminders: false, calendar: true)
        let stored = try await run([letter])
        #expect(stored[0].deadlineReminder == nil)
        #expect(toDo.deadlineCalls.isEmpty)
        toDo.access = ToDoAccess(reminders: true, calendar: true)
        #expect(try await run([letter])[0].deadlineReminder?.externalID == "deadline-1")
    }

    @Test func aCompletedOneIsNeverTouchedAgain() async throws {
        var letter = Self.letter(1, date: Day(year: 2026, month: 11, day: 12)!, facts: Self.policy(end: Day(year: 2028, month: 12, day: 31)!))
        letter.deadlineReminder = DeadlineReminder(deadline: Day(year: 2027, month: 11, day: 30)!, externalID: "done", completed: true)
        try await run([letter])
        #expect(toDo.deadlineCalls.isEmpty)
    }
}

extension FakeToDo.DeadlineCall {
    var kindName: String {
        switch self {
        case .save: "save"
        case .update: "update"
        case .complete: "complete"
        }
    }
}
