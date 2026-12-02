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
        _ h: Harness, in folderName: String, state: DocumentState = .filed, text: String = "Made-up electricity bill",
        placeholder: Bool = false
    ) throws -> DocumentDetails {
        let directory = h.folder.root.appending(path: folderName, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appending(path: Self.statement, directoryHint: .notDirectory)
        try Data(text.utf8).write(to: url)
        var details = DocumentDetails(
            id: try DocumentID.of(fileAt: url), state: state, folder: folderName, fileName: Self.statement,
            fileSize: Int64(text.utf8.count), originalFileName: "Scan.pdf", addedAt: Harness.today
        )
        details.done = state == .needsLook ? Done() : Done(renamed: true, tagged: true, reminder: true, event: true)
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
        #expect(details.labels == ["Lichtwerke", "Electricity"])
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
        #expect(h.model.calls.count == 1)
        #expect(FileManager.default.fileExists(atPath: h.folder.textURL(for: before.id).path(percentEncoded: false)))
        #expect(await sorter.status.activity == .allSorted)

        await sorter.sortInbox()
        #expect(h.model.calls.count == 1, "The request was cleared, so it is read once")
    }

    @Test func keptTextIsReadInsteadOfThePDF() async throws {
        let h = try Harness()
        let before = try letter(h, in: "Work")
        try DetailsStore(folder: h.folder).writeText("Made-up payslip", for: before.id)
        await h.sorter().sortInbox()

        #expect(try DetailsStore(folder: h.folder).read(before.id)?.sender == "Musterfirma")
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
        #expect(try h.tags(Harness.sortedName) == ["Apartment", "Lichtwerke", "Electricity"])
        #expect(details.reminder == ExternalItem(externalID: "reminder-1"))
        #expect(details.calendarEvent == ExternalItem(externalID: "event-1"))
        #expect(h.toDo.reminders.count == 1)
        #expect(h.toDo.events.count == 1)
        #expect(h.model.calls.count == 1)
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
        #expect(try h.tags(Self.statement) == ["Apartment", "Lichtwerke", "Electricity"])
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

    @Test func aFullReadAgainClearsReadFactsAgainAndAsksTheFacts() async throws {
        let h = try Harness()
        var before = try letter(h, in: "Car", text: "Made-up car insurance policy")
        before.readFactsAgain = Self.asked
        try DetailsStore(folder: h.folder).write(before)
        await h.sorter().sortInbox()

        let details = try #require(try DetailsStore(folder: h.folder).read(before.id))
        #expect(details.readAgain == nil)
        #expect(details.readFactsAgain == nil)
        #expect(details.factsPending == nil)
        #expect(details.facts?.text("insurer") == "Kestrel")
        #expect(h.model.factsCalls.count == 1)
        #expect(details.folder == "Car")
    }

    @Test func theOwnersFactsStayOnAFullReadAgain() async throws {
        let h = try Harness()
        var before = try letter(h, in: "Car", text: "Made-up car insurance policy")
        let mine = Facts(kind: .insurance, thing: "Fiat 500")
        before.facts = mine
        before.factsEdited = true
        try DetailsStore(folder: h.folder).write(before)
        await h.sorter().sortInbox()

        let details = try #require(try DetailsStore(folder: h.folder).read(before.id))
        #expect(details.type == "Insurance policy")
        #expect(details.facts == mine)
        #expect(details.factsPending == nil)
        #expect(h.model.factsCalls.isEmpty)
    }

    @Test func aReadAgainWithoutAKindKeepsTheFacts() async throws {
        let h = try Harness()
        var before = try letter(h, in: "Car")
        let earlier = Facts(kind: .insurance, thing: "VW Golf")
        before.facts = earlier
        try DetailsStore(folder: h.folder).write(before)
        await h.sorter().sortInbox()

        let details = try #require(try DetailsStore(folder: h.folder).read(before.id))
        #expect(details.facts == earlier)
        #expect(details.factsPending == nil)
    }
}

struct ReadFactsAgainTests {
    static let asked = Date(timeIntervalSince1970: 1_793_000_000)

    /// A filed letter in `folderName` Dom read before facts existed, with a Read folder again request and its text kept.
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
            fileSize: Int64(text.utf8.count), originalFileName: "Scan.pdf", addedAt: Harness.today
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
        details.readFactsAgain = Self.asked
        let store = DetailsStore(folder: h.folder)
        try store.write(details)
        if keepText { try store.writeText(text, for: details.id) }
        return details
    }

    func names(_ h: Harness, in folderName: String) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: h.folder.root.appending(path: folderName).path(percentEncoded: false))
            .filter { !$0.hasPrefix(".") }.sorted()
    }

    @Test func onlyTheFactsChange() async throws {
        let h = try Harness()
        let before = try letter(h)
        let url = h.folder.root.appending(path: "Car/\(before.fileName)")
        await h.sorter().sortInbox()

        let details = try #require(try DetailsStore(folder: h.folder).read(before.id))
        #expect(details.facts?.text("insurer") == "Kestrel")
        #expect(details.readFactsAgain == nil)
        var unchanged = details
        unchanged.facts = nil
        unchanged.readFactsAgain = Self.asked
        unchanged.deadlineReminder = nil
        #expect(unchanged == before, "Name, folder, labels, to-do, reminder and event IDs, rereadAt and readAgainFailed stay")
        #expect(details.rereadAt == nil)
        #expect(details.readAgainFailed == nil)
        #expect(try names(h, in: "Car") == [before.fileName])
        #expect(try url.resourceValues(forKeys: [.tagNamesKey]).tagNames == ["Car", "Kestrel"])
        #expect(!FileManager.default.fileExists(atPath: h.folder.thumbnailURL(for: before.id).path(percentEncoded: false)))
        #expect(h.toDo.reminders.isEmpty)
        #expect(h.toDo.events.isEmpty)
        #expect(h.model.kindCalls.count == 1)
        #expect(h.model.factsCalls.count == 1)
        #expect(h.model.calls.count == 2)
    }

    @Test func aDeadlineItFindsGetsAReminder() async throws {
        let h = try Harness()
        let before = try letter(h)
        await h.sorter().sortInbox()
        let details = try #require(try DetailsStore(folder: h.folder).read(before.id))
        #expect(details.deadlineReminder?.deadline == Day(year: 2027, month: 11, day: 30))
        #expect(h.toDo.deadlineCalls.count == 1)
    }

    @Test func aLetterWithoutAKindKeepsItsFacts() async throws {
        let h = try Harness()
        var before = try letter(h, text: "Made-up electricity bill")
        let earlier = Facts(kind: .contract, thing: "Lindenstr. 12")
        before.facts = earlier
        try DetailsStore(folder: h.folder).write(before)
        await h.sorter().sortInbox()

        let details = try #require(try DetailsStore(folder: h.folder).read(before.id))
        #expect(details.facts == earlier)
        #expect(details.readFactsAgain == nil)
        #expect(h.model.kindCalls.count == 1)
        #expect(h.model.factsCalls.isEmpty)
    }

    @Test func theOwnersFactsAreSkipped() async throws {
        let h = try Harness()
        var before = try letter(h)
        let mine = Facts(kind: .insurance, thing: "Fiat 500")
        before.facts = mine
        before.factsEdited = true
        try DetailsStore(folder: h.folder).write(before)
        await h.sorter().sortInbox()

        let details = try #require(try DetailsStore(folder: h.folder).read(before.id))
        #expect(details.facts == mine)
        #expect(details.readFactsAgain == nil)
        #expect(h.model.calls.isEmpty)
    }

    @Test func aFailureOnlyClearsTheRequest() async throws {
        let h = try Harness()
        let before = try letter(h, text: "Made-up nonsense")
        await h.sorter().sortInbox()

        let details = try #require(try DetailsStore(folder: h.folder).read(before.id))
        #expect(h.model.kindCalls.count == 2, "An invalid answer is sent back once")
        #expect(h.model.kindCalls[1].last?.content.contains("the field keepTrack is missing") == true)
        var cleared = before
        cleared.readFactsAgain = nil
        #expect(details == cleared)
    }

    @Test func aPDFWithoutKeptTextIsRead() async throws {
        let h = try Harness()
        let before = try letter(h, keepText: false)
        await h.sorter().sortInbox()
        #expect(try DetailsStore(folder: h.folder).read(before.id)?.facts?.text("insurer") == "Kestrel")
    }

    @Test func ollamaAwayKeepsTheRequest() async throws {
        let h = try Harness()
        let before = try letter(h)
        h.model.factsAnswer = "away"
        let sorter = h.sorter()
        await sorter.sortInbox()

        let details = try #require(try DetailsStore(folder: h.folder).read(before.id))
        #expect(details.readFactsAgain == Self.asked)
        #expect(details.facts == nil)
        #expect(await sorter.status.activity == .waitingForOllama)
    }

    @Test func threePerPassOldestDocumentFirst() async throws {
        let h = try Harness()
        let letters = try [5, 1, 4, 2, 3].map { month in
            try letter(h, text: "Made-up car insurance policy \(month)", date: Day(year: 2026, month: month, day: 1)!)
        }
        let sorter = h.sorter()
        await sorter.sortInbox()

        let store = DetailsStore(folder: h.folder)
        let asked = try letters.filter { try store.read($0.id)?.readFactsAgain != nil }.compactMap(\.documentDate?.month)
        #expect(asked.sorted() == [4, 5])
        #expect(h.model.kindCalls.map { $0[1].content.contains("policy 1") } == [true, false, false])
        #expect(h.model.kindCalls[1][1].content.contains("policy 2"))
        #expect(h.model.kindCalls[2][1].content.contains("policy 3"))

        await sorter.sortInbox()
        #expect(try letters.allSatisfy { try store.read($0.id)?.readFactsAgain == nil })
        #expect(h.model.kindCalls.count == 5)
    }

    @Test func afterInboxFullReadAgainAndPendingFacts() async throws {
        let h = try Harness()
        try h.inboxFile("Scan.pdf", "Made-up electricity bill for October")
        var full = try letter(h, in: "Apartment", text: "Made-up electricity bill")
        full.readFactsAgain = nil
        full.readAgain = Self.asked
        try DetailsStore(folder: h.folder).write(full)
        var pending = try letter(h, in: "Car/Insurance", text: "Made-up car insurance policy pending")
        pending.readFactsAgain = nil
        pending.factsPending = .insurance
        try DetailsStore(folder: h.folder).write(pending)
        for month in 1...4 {
            try letter(h, text: "Made-up car insurance policy \(month)", date: Day(year: 2026, month: month, day: 1)!)
        }
        await h.sorter().sortInbox()

        let kinds = h.model.calls.map { call -> String in
            if call[0].content.contains("say what the owner keeps track of") { return "kind" }
            if call[0].content.contains("write down the facts") { return call[1].content.contains("pending") ? "pending" : "facts" }
            return "read"
        }
        #expect(kinds == ["read", "read", "pending", "kind", "facts", "kind", "facts", "kind", "facts"])
    }

    @Test func lettersCardsAndTheQueueSayNothing() async throws {
        let h = try Harness()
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
