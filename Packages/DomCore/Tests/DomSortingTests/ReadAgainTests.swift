import DomCore
@testable import DomSorting
import Foundation
import Synchronization
import Testing

struct ReadAgainTests {
    static let statement = "2026-10-01 · Musterbank · Payslip · October.pdf"
    static let asked = Date(timeIntervalSince1970: 1_793_000_000)

    /// A letter Dom read earlier (wrongly, as a payslip), in `folderName`, with a request to read it again.
    @discardableResult
    func letter(
        _ h: Harness, in folderName: String, state: DocumentState = .filed, text: String = "Made-up electricity bill, €84.20 due 15.11.2026",
        placeholder: Bool = false
    ) throws -> DocumentDetails {
        let directory = h.folder.root.appending(path: folderName, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appending(path: Self.statement, directoryHint: .notDirectory)
        try Data(text.utf8).write(to: url)
        var details = DocumentDetails(
            id: try DocumentID.of(fileAt: url), state: state, folder: folderName, fileName: Self.statement,
            fileSize: Int64(text.utf8.count), originalFileName: "Scan.pdf", addedAt: Harness.today.addingTimeInterval(-86_400)
        )
        details.done = state == .needsLook || state == .reading ? Done() : Done(renamed: true, tagged: true, reminder: true, event: true)
        details.needsLookReason = state == .needsLook ? .modelTimeout : nil
        details.sender = "Musterbank"
        details.type = "Payslip"
        details.suggestedFolder = "Work"
        details.readAgain = Self.asked
        try DetailsStore(folder: h.folder).write(details)
        if placeholder {
            try FileManager.default.moveItem(at: url, to: CloudPlaceholder.placeholderURL(for: url))
        }
        return details
    }

    func names(_ h: Harness, in folderName: String) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: h.folder.root.appending(path: folderName).path(percentEncoded: false))
            .filter { !$0.hasPrefix(".") }.sorted()
    }

    @Test func filedLetterGetsNewFieldsAndStaysWhereItIs() async throws {
        let h = try Harness()
        let before = try letter(h, in: "Work")
        let sorter = h.sorter()
        await sorter.sortInbox()

        let details = try #require(try DetailsStore(folder: h.folder).read(before.id))
        #expect(details.sender == "Lichtwerke")
        #expect(details.type == "Electricity bill")
        #expect(details.dueDate == Day(year: 2026, month: 11, day: 15))
        #expect(details.toDo == "Pay Lichtwerke €84.20")
        #expect(details.suggestedFolder == "Apartment")
        #expect(details.labels == ["Lichtwerke"])
        #expect(details.readAgain == nil)
        #expect(details.rereadAt == Harness.today)
        #expect(details.state == .filed)
        #expect(details.folder == "Work")
        #expect(details.fileName == Self.statement)
        #expect(details.reminder == nil)
        #expect(details.calendarEvent == nil)
        #expect(try names(h, in: "Work") == [Self.statement])
        #expect(try names(h, in: "Apartment").isEmpty)
        #expect(h.toDo.reminders.isEmpty)
        #expect(h.toDo.events.isEmpty)
        #expect(h.model.calls.count == 2, "The read, then the card question")
        #expect(h.model.pickCalls.count == 1)
        #expect(FileManager.default.fileExists(atPath: h.folder.textURL(for: before.id).path(percentEncoded: false)))
        #expect(await sorter.status.activity == .allSorted)

        await sorter.sortInbox()
        #expect(h.model.calls.count == 2, "The request was cleared, so it is read once")
    }

    @Test func keptTextIsReadInsteadOfThePDF() async throws {
        let h = try Harness()
        let before = try letter(h, in: "Work")
        try DetailsStore(folder: h.folder).writeText("Made-up payslip", for: before.id)
        await h.sorter().sortInbox()

        #expect(try DetailsStore(folder: h.folder).read(before.id)?.sender == "Musterfirma")
    }

    @Test func keptTextIsCheckedWithItsSavedSecondReading() async throws {
        let h = try Harness()
        let before = try letter(h, in: "Work")
        let store = DetailsStore(folder: h.folder)
        try store.writeText("Made-up electricity bill, due 15.11.2026", for: before.id)
        try store.addSecondText(SecondReading(vision: "Rechnung 84,20 €"), for: before.id)
        await h.sorter().sortInbox()

        #expect(try store.read(before.id)?.amount == Amount(minor: 8_420, currency: "EUR"))
    }

    @Test func aTextReadAgainFromThePDFSavesItsSecondReading() async throws {
        let h = try Harness()
        let before = try letter(h, in: "Work")
        let second = SecondReading(vision: "Made-up electricity bill")
        await h.sorter(textReader: FakeTextReader(second: second)).sortInbox()

        #expect(DetailsStore(folder: h.folder).savedSecondText(for: before.id) == .reading(second))
    }

    /// A made-up decision (`FakeModel.company`, dated 28 Oct 2026) whose file was made on 29 Oct, first seen on 30 Oct.
    @Test func readAgainCountsTheTimeToObjectFromTheFilesCreationDay() async throws {
        let h = try Harness()
        let before = try letter(h, in: "Work", text: """
            Finanzamt Köln, 28.10.2026. Bescheid für 2025 über Umsatzsteuer, company Example Ventures GmbH.
            Rechtsbehelfsbelehrung: Gegen diesen Bescheid kann innerhalb eines Monats nach Bekanntgabe Einspruch eingelegt werden.
            """)
        var url = h.folder.root.appending(path: "Work/\(Self.statement)")
        var values = URLResourceValues()
        values.creationDate = Calendar.current.date(from: DateComponents(year: 2026, month: 10, day: 29, hour: 9))
        try url.setResourceValues(values)
        await h.sorter().sortInbox()

        let details = try #require(try DetailsStore(folder: h.folder).read(before.id))
        #expect(details.dueDate == Day(year: 2026, month: 11, day: 29))
        #expect(details.toDo == LetterObjection.toDo)
    }

    @Test func placeholderWaitsUntilDownloaded() async throws {
        let h = try Harness()
        let before = try letter(h, in: "Work", placeholder: true)
        await h.sorter().sortInbox()

        #expect(h.model.calls.isEmpty)
        let details = try #require(try DetailsStore(folder: h.folder).read(before.id))
        #expect(details.readAgain == Self.asked)
        #expect(details.sender == "Musterbank")
    }

    @Test func letterThatNeededALookInInboxFinishesLikeAFirstRead() async throws {
        let h = try Harness()
        let before = try letter(h, in: "Inbox", state: .needsLook)
        let sorter = h.sorter()
        await sorter.sortInbox()
        await sorter.sortInbox()

        let details = try #require(try DetailsStore(folder: h.folder).read(before.id))
        #expect(details.state == .ready)
        #expect(details.needsLookReason == nil)
        #expect(details.done == Done(renamed: true, tagged: true, reminder: true, event: true))
        #expect(details.fileName == Harness.sortedName)
        #expect(try h.inboxNames() == [Harness.sortedName])
        #expect(try h.tags(Harness.sortedName) == ["Apartment", "Lichtwerke"])
        #expect(details.reminder == ExternalItem(externalID: "reminder-1"))
        #expect(details.calendarEvent == ExternalItem(externalID: "event-1"))
        #expect(h.toDo.reminders.count == 1)
        #expect(h.toDo.events.count == 1)
        #expect(h.model.calls.count == 1)
    }

    @Test func letterNotReadYetMovedOutOfInboxIsReadWhereItIs() async throws {
        let h = try Harness()
        let before = try letter(h, in: "Work", state: .reading)
        await h.sorter().sortInbox()

        let details = try #require(try DetailsStore(folder: h.folder).read(before.id))
        #expect(details.sender == "Lichtwerke")
        #expect(details.readAgain == nil)
        #expect(details.state == .ready)
        #expect(details.folder == "Work")
        #expect(details.fileName == Self.statement)
        #expect(details.done == Done(renamed: true, tagged: true, reminder: true, event: true))
        #expect(try names(h, in: "Work") == [Self.statement])
        #expect(h.toDo.reminders.isEmpty)
        #expect(h.toDo.events.isEmpty)
    }

    @Test func letterNotReadYetInInboxIsReadOnceAndNamedOnce() async throws {
        let h = try Harness()
        let before = try letter(h, in: "Inbox", state: .reading)
        let sorter = h.sorter()
        await sorter.sortInbox()
        await sorter.sortInbox()

        let details = try #require(try DetailsStore(folder: h.folder).read(before.id))
        #expect(details.state == .ready)
        #expect(details.readAgain == nil)
        #expect(details.fileName == Harness.sortedName)
        #expect(try h.inboxNames() == [Harness.sortedName])
        #expect(h.toDo.reminders.count == 1)
        #expect(h.model.calls.count == 1, "The first read answers the request")
    }

    @Test func letterNotReadYetWhoseFileChangedIsReadOnceAsANewLetter() async throws {
        let h = try Harness()
        let before = try letter(h, in: "Inbox", state: .reading)
        try Data("Made-up electricity bill, €84.20 due 15.11.2026, marked up".utf8)
            .write(to: h.folder.inbox.appending(path: Self.statement))
        await h.sorter().sortInbox()

        #expect(h.model.calls.count == 1, "Only the new bytes are read")
        #expect(try h.inboxNames() == [Harness.sortedName])
        let old = try #require(try DetailsStore(folder: h.folder).read(before.id))
        #expect(old.state == .reading)
        #expect(old.readAgain == Self.asked)
    }

    @Test func letterThatNeededALookPastItsDueDateGetsNoToDo() async throws {
        let h = try Harness()
        let before = try letter(h, in: "Inbox", state: .needsLook)
        let afterDue = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 12))!
        await h.sorter(now: afterDue).sortInbox()

        let details = try #require(try DetailsStore(folder: h.folder).read(before.id))
        #expect(details.fileName == Harness.sortedName)
        #expect(details.done == Done(renamed: true, tagged: true, reminder: true, event: true))
        #expect(h.toDo.reminders.isEmpty)
        #expect(h.toDo.events.isEmpty)
    }

    @Test func readyLetterInInboxKeepsItsNameAndGetsNoToDo() async throws {
        let h = try Harness()
        let before = try letter(h, in: "Inbox", state: .ready)
        await h.sorter().sortInbox()

        let details = try #require(try DetailsStore(folder: h.folder).read(before.id))
        #expect(details.sender == "Lichtwerke")
        #expect(details.fileName == Self.statement)
        #expect(try h.inboxNames() == [Self.statement])
        #expect(try h.tags(Self.statement) == ["Apartment", "Lichtwerke"])
        #expect(h.toDo.reminders.isEmpty)
        #expect(h.toDo.events.isEmpty)
    }

    @Test func noAnswerClearsTheRequestAndKeepsTheFields() async throws {
        let h = try Harness()
        let before = try letter(h, in: "Work", text: "Made-up nonsense")
        await h.sorter().sortInbox()

        let details = try #require(try DetailsStore(folder: h.folder).read(before.id))
        #expect(h.model.calls.count == 2, "An invalid answer is sent back once")
        #expect(details.readAgain == nil)
        #expect(details.sender == "Musterbank")
        #expect(details.state == .filed)
        #expect(details.folder == "Work")
    }

    @Test func theOwnersMarkAndItsToDoStay() async throws {
        let h = try Harness()
        var before = try letter(h, in: "Work")
        before.payment = .paid
        before.paymentByOwner = true
        before.toDo = nil
        try DetailsStore(folder: h.folder).write(before)
        await h.sorter().sortInbox()

        let details = try #require(try DetailsStore(folder: h.folder).read(before.id))
        #expect(details.sender == "Lichtwerke")
        #expect(details.payment == .paid)
        #expect(details.toDo == nil)
    }

    @Test func withoutAnOwnerMarkTheNewMarkIsWritten() async throws {
        let h = try Harness()
        var before = try letter(h, in: "Work")
        before.payment = .paid
        try DetailsStore(folder: h.folder).write(before)
        await h.sorter().sortInbox()

        let details = try #require(try DetailsStore(folder: h.folder).read(before.id))
        #expect(details.payment == .toPay)
        #expect(details.toDo == "Pay Lichtwerke €84.20")
    }

    @Test func readAgainKeepsTheAnswerAndAHeldLetterIsNotReadForCards() async throws {
        let h = try Harness()
        try NotForYouSorterTests.me(h)
        try SorterCardTests.car(h)
        var before = try letter(h, in: "Car", text: "Made-up car insurance policy")
        before.forYou = .no
        try DetailsStore(folder: h.folder).write(before)
        await h.sorter().sortInbox()

        let details = try #require(try DetailsStore(folder: h.folder).read(before.id))
        #expect(details.readAgain == nil)
        #expect(details.forYou == .no)
        #expect(details.readCardsAgain == nil && details.cardsRead == nil)
        #expect(h.model.pickCalls.isEmpty)
    }

    @Test func aLetterThatNeededALookAsksOnItsFirstRealRead() async throws {
        let h = try Harness()
        try NotForYouSorterTests.me(h)
        let before = try letter(h, in: "Inbox", state: .needsLook)
        await h.sorter().sortInbox()

        let details = try #require(try DetailsStore(folder: h.folder).read(before.id))
        #expect(details.forYou == .asking)
        #expect(details.reminder == nil && h.toDo.reminders.isEmpty)
    }

    @Test func aFullReadAgainOfAFiledLetterReadsItForCardsAgain() async throws {
        let h = try Harness()
        let made = try SorterCardTests.car(h)
        var before = try letter(h, in: "Car", text: "Made-up car insurance policy")
        before.cardsRead = Self.asked
        try DetailsStore(folder: h.folder).write(before)
        await h.sorter().sortInbox()

        let details = try #require(try DetailsStore(folder: h.folder).read(before.id))
        #expect(details.readAgain == nil)
        #expect(details.readCardsAgain == nil)
        #expect(details.cardsRead == Harness.today)
        #expect(h.model.pickCalls.count == 1)
        #expect(try SorterCardTests.card(h, made.id).slot("insurance")?.field("insurer")?.text == "Kestrel")
        #expect(details.folder == "Car")
    }

    @Test func aReadAgainThatCantReachOllamaForCardsKeepsAskingOnALaterPass() async throws {
        let h = try Harness()
        try SorterCardTests.car(h)
        let before = try letter(h, in: "Car", text: "Made-up car insurance policy")
        h.model.fieldsAnswer = "away"
        await h.sorter().sortInbox()
        let waiting = try #require(try DetailsStore(folder: h.folder).read(before.id))
        #expect(waiting.readAgain == nil)
        #expect(waiting.readCardsAgain == Harness.today)
        #expect(waiting.cardsRead == nil)

        h.model.fieldsAnswer = FakeModel.policyFields
        await h.sorter().sortInbox()
        let details = try #require(try DetailsStore(folder: h.folder).read(before.id))
        #expect(details.readCardsAgain == nil)
        #expect(details.cardsRead == Harness.today)
    }
}

struct ReadCardsAgainTests {
    static let asked = Date(timeIntervalSince1970: 1_793_000_000)

    /// A filed letter in `folderName` Dom read before cards existed, with a Read folder again request and its text kept.
    @discardableResult
    func letter(
        _ h: Harness, in folderName: String = "Car", text: String = "Made-up car insurance policy",
        date: Day = Day(year: 2026, month: 10, day: 28)!, keepText: Bool = true
    ) throws -> DocumentDetails {
        let directory = h.folder.root.appending(path: folderName, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let name = "\(date) · Kestrel · Insurance policy · \(text.count).pdf"
        let url = directory.appending(path: name, directoryHint: .notDirectory)
        try Data(text.utf8).write(to: url)
        try (url as NSURL).setResourceValue(["Car", "Kestrel"], forKey: .tagNamesKey)
        var details = DocumentDetails(
            id: try DocumentID.of(fileAt: url), state: .filed, folder: folderName, fileName: name,
            fileSize: Int64(text.utf8.count), originalFileName: "Scan.pdf", addedAt: Harness.today.addingTimeInterval(-86_400)
        )
        details.done = Done(renamed: true, tagged: true, reminder: true, event: true)
        details.sender = "Kestrel"
        details.type = "Insurance policy"
        details.documentDate = date
        details.toDo = "Check the new premium"
        details.dueDate = Day(year: 2026, month: 12, day: 1)
        details.reminder = ExternalItem(externalID: "own-reminder")
        details.calendarEvent = ExternalItem(externalID: "own-event")
        details.suggestedFolder = "Car/Insurance"
        details.labels = ["Kestrel"]
        details.labelTags = ["Kestrel"]
        details.readCardsAgain = Self.asked
        let store = DetailsStore(folder: h.folder)
        try store.write(details)
        if keepText { try store.writeText(text, for: details.id) }
        return details
    }

    func names(_ h: Harness, in folderName: String) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: h.folder.root.appending(path: folderName).path(percentEncoded: false))
            .filter { !$0.hasPrefix(".") }.sorted()
    }

    @Test func onlyTheCardChanges() async throws {
        let h = try Harness()
        let made = try SorterCardTests.car(h)
        let before = try letter(h)
        let url = h.folder.root.appending(path: "Car/\(before.fileName)")
        await h.sorter().sortInbox()

        let details = try #require(try DetailsStore(folder: h.folder).read(before.id))
        #expect(try SorterCardTests.card(h, made.id).slot("insurance")?.field("insurer")?.text == "Kestrel")
        #expect(details.readCardsAgain == nil)
        #expect(details.cardsRead == Harness.today)
        var unchanged = details
        unchanged.cardsRead = nil
        unchanged.readCardsAgain = Self.asked
        unchanged.labels = before.labels
        #expect(details.labels == ["Insurance", "VW Golf", "Kestrel"], "The card fill gives the fixed labels")
        #expect(unchanged == before, "Name, folder, to-do, reminder and event IDs, rereadAt and readAgainFailed stay")
        #expect(try names(h, in: "Car") == [before.fileName, "VW Golf · K-AB 1234.md"])
        #expect(try url.resourceValues(forKeys: [.tagNamesKey]).tagNames == ["Car", "Kestrel"])
        #expect(!FileManager.default.fileExists(atPath: h.folder.thumbnailURL(for: before.id).path(percentEncoded: false)))
        #expect(h.toDo.reminders.isEmpty)
        #expect(h.toDo.events.isEmpty)
        #expect(h.model.pickCalls.count == 1)
        #expect(h.model.fieldsCalls.count == 1)
        #expect(h.model.calls.count == 2)
    }

    @Test func aFailureOnlyClearsTheRequest() async throws {
        let h = try Harness()
        try SorterCardTests.car(h)
        let before = try letter(h, text: "Made-up nonsense")
        await h.sorter().sortInbox()

        let details = try #require(try DetailsStore(folder: h.folder).read(before.id))
        #expect(h.model.pickCalls.count == 2, "An invalid answer is sent back once")
        #expect(h.model.pickCalls[1].last?.content.contains("the answer is not a JSON object") == true)
        var cleared = before
        cleared.readCardsAgain = nil
        cleared.cardsRead = Harness.today
        #expect(details == cleared)
    }

    @Test func aPDFWithoutKeptTextIsRead() async throws {
        let h = try Harness()
        let made = try SorterCardTests.car(h)
        try letter(h, keepText: false)
        await h.sorter().sortInbox()
        #expect(try SorterCardTests.card(h, made.id).slot("insurance")?.field("insurer")?.text == "Kestrel")
    }

    @Test func ollamaAwayKeepsTheRequest() async throws {
        let h = try Harness()
        try SorterCardTests.car(h)
        let before = try letter(h)
        h.model.pickAnswer = "away"
        let sorter = h.sorter()
        await sorter.sortInbox()

        let details = try #require(try DetailsStore(folder: h.folder).read(before.id))
        #expect(details.readCardsAgain == Self.asked)
        #expect(details.cardsRead == nil)
        #expect(await sorter.status.activity == .waitingForOllama)
    }

    @Test func threePerPassOldestLetterFirst() async throws {
        let h = try Harness()
        try SorterCardTests.car(h)
        let letters = try [5, 1, 4, 2, 3].map { month in
            try letter(h, text: "Made-up car insurance policy \(month)", date: Day(year: 2026, month: month, day: 1)!)
        }
        let sorter = h.sorter()
        await sorter.sortInbox()

        let store = DetailsStore(folder: h.folder)
        let asked = try letters.filter { try store.read($0.id)?.readCardsAgain != nil }.compactMap(\.documentDate?.month)
        #expect(asked.sorted() == [4, 5])
        #expect(h.model.pickCalls.map { $0[1].content.contains("policy 1") } == [true, false, false])
        #expect(h.model.pickCalls[1][1].content.contains("policy 2"))
        #expect(h.model.pickCalls[2][1].content.contains("policy 3"))

        await sorter.sortInbox()
        #expect(try letters.allSatisfy { try store.read($0.id)?.readCardsAgain == nil })
        #expect(h.model.pickCalls.count == 5)
    }

    @Test func afterInboxFullReadAgainAndNewFiledLetters() async throws {
        let h = try Harness()
        try SorterCardTests.car(h)
        try h.inboxFile("Scan.pdf", "Made-up electricity bill for October")
        var full = try letter(h, in: "Apartment", text: "Made-up electricity bill, due 15.11.2026")
        full.readCardsAgain = nil
        full.readAgain = Self.asked
        try DetailsStore(folder: h.folder).write(full)
        try SorterCardTests.filedLetter(h, text: "Made-up car insurance policy new", addedAt: Harness.today.addingTimeInterval(3600))
        for month in 1...4 {
            try letter(h, text: "Made-up car insurance policy \(month)", date: Day(year: 2026, month: month, day: 1)!)
        }
        await h.sorter().sortInbox()

        let kinds = h.model.calls.map { call -> String in
            if call[0].content.contains("Pick the card the letter is about") { return call[1].content.contains("new") ? "new" : "again" }
            if call[0].content.contains("write down what it says for the section") { return "fields" }
            return "read"
        }
        #expect(kinds == ["read", "read", "again", "new", "fields", "again", "fields", "again", "fields", "again", "fields"])
    }

    @Test func lettersCardsAndTheQueueSayNothing() async throws {
        let h = try Harness()
        try SorterCardTests.car(h)
        let before = try letter(h)
        let saw = Mutex<ReaderHeartbeat?>(nil)
        h.model.whileAnswering = { saw.withLock { $0 = ReaderHeartbeat.read(in: h.folder) } }
        await h.sorter().sortInbox()
        let seen = saw.withLock { $0 }

        let heartbeat = try #require(seen)
        #expect(heartbeat.reading == nil)
        #expect(heartbeat.queue?.contains(before.id) != true)
        #expect(ReadAgainStatus(before, heartbeat: heartbeat, now: Harness.today) == nil)
    }
}
