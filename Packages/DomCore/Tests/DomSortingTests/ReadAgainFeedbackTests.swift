import DomCore
@testable import DomSorting
import Foundation
import Synchronization
import Testing

struct NoTextReader: TextReading {
    func read(pdfAt url: URL) async throws -> ReadText {
        throw TextReadingError.unreadable
    }

    func layout(pdfAt url: URL) throws -> (pageCount: Int, needsOCR: Bool) {
        throw TextReadingError.unreadable
    }
}

final class TestClock: Sendable {
    private let current = Mutex(Harness.today)

    var now: Date {
        get { current.withLock { $0 } }
        set { current.withLock { $0 = newValue } }
    }
}

/// What the apps learn about a read again: why it failed, and from the heartbeat what Dom Sorter is doing.
struct ReadAgainFeedbackTests {
    let readAgainTests = ReadAgainTests()

    func details(_ h: Harness, _ id: DocumentID) throws -> DocumentDetails {
        try #require(try DetailsStore(folder: h.folder).read(id))
    }

    @Test func noAnswerIsRecorded() async throws {
        let h = try Harness()
        let before = try readAgainTests.letter(h, in: "Work", text: "Made-up nonsense")
        await h.sorter().sortInbox()

        let after = try details(h, before.id)
        #expect(after.readAgain == nil)
        #expect(after.readAgainFailed == .noAnswer)
        #expect(after.sender == "Musterbank")
    }

    @Test func tooSlowIsRecorded() async throws {
        let h = try Harness()
        let before = try readAgainTests.letter(h, in: "Work", text: "Made-up slow letter")
        await h.sorter().sortInbox()

        #expect(try details(h, before.id).readAgainFailed == .tooSlow)
    }

    @Test func noTextIsRecorded() async throws {
        let h = try Harness()
        let before = try readAgainTests.letter(h, in: "Work")
        await h.sorter(textReader: NoTextReader()).sortInbox()

        #expect(try details(h, before.id).readAgainFailed == .noText)
        #expect(h.model.calls.isEmpty)
    }

    func sorter(_ h: Harness, clock: TestClock) -> Sorter {
        Sorter(
            settings: h.settings, documentReader: h.model, localReader: h.model, toDoWriter: h.toDo, textReader: FakeTextReader(),
            readiness: FileReadiness(stabilityInterval: .zero), now: { clock.now }
        )
    }

    @Test func missingFileGivesUpAfter15Minutes() async throws {
        let h = try Harness()
        let before = try readAgainTests.letter(h, in: "Bank & Tax")
        try FileManager.default.removeItem(at: h.folder.root.appending(path: "Bank & Tax/\(ReadAgainTests.statement)"))
        let clock = TestClock()
        let sorter = sorter(h, clock: clock)
        for minutes in [0, 4, 8, 12, 14] {
            clock.now = Harness.today.addingTimeInterval(Double(minutes) * 60)
            await sorter.sortInbox()
        }
        #expect(try details(h, before.id).readAgain == ReadAgainTests.asked)

        clock.now = Harness.today.addingTimeInterval(15 * 60)
        await sorter.sortInbox()
        let after = try details(h, before.id)
        #expect(after.readAgain == nil)
        #expect(after.readAgainFailed == .notFound)
        #expect(after.sender == "Musterbank")
        #expect(h.model.calls.isEmpty)
    }

    @Test func fileThatNeverDownloadsGivesUpAfter15Minutes() async throws {
        let h = try Harness()
        let before = try readAgainTests.letter(h, in: "Bank & Tax", placeholder: true)
        let clock = TestClock()
        let sorter = sorter(h, clock: clock)
        for minutes in [0, 5, 10, 15] {
            clock.now = Harness.today.addingTimeInterval(Double(minutes) * 60)
            await sorter.sortInbox()
        }

        let after = try details(h, before.id)
        #expect(after.readAgain == nil)
        #expect(after.readAgainFailed == .notDownloaded)
    }

    @Test func aLetterNotReadYetWhoseFileNeverDownloadsGivesUpAfter15Minutes() async throws {
        let h = try Harness()
        let before = try readAgainTests.letter(h, in: "Inbox", state: .reading, placeholder: true)
        let clock = TestClock()
        let sorter = sorter(h, clock: clock)
        for minutes in [0, 5, 10, 15] {
            clock.now = Harness.today.addingTimeInterval(Double(minutes) * 60)
            await sorter.sortInbox()
        }

        let after = try details(h, before.id)
        #expect(after.readAgain == nil)
        #expect(after.readAgainFailed == .notDownloaded)
        #expect(after.state == .reading)
        #expect(h.model.calls.isEmpty)
    }

    @Test func aMacThatSleptStartsTheWaitAgain() async throws {
        let h = try Harness()
        let before = try readAgainTests.letter(h, in: "Bank & Tax", placeholder: true)
        let clock = TestClock()
        let sorter = sorter(h, clock: clock)
        await sorter.sortInbox()
        clock.now = Harness.today.addingTimeInterval(8 * 60 * 60)
        await sorter.sortInbox()

        #expect(try details(h, before.id).readAgain == ReadAgainTests.asked)
    }

    @Test func aNewRequestStartsTheWaitAgain() async throws {
        let h = try Harness()
        let before = try readAgainTests.letter(h, in: "Bank & Tax", placeholder: true)
        let clock = TestClock()
        let sorter = sorter(h, clock: clock)
        await sorter.sortInbox()
        let again = Harness.today.addingTimeInterval(10 * 60)
        try DetailsEditor(folder: h.folder).requestReadAgain(for: before.id, now: again)
        for minutes in [10, 14, 18, 20] {
            clock.now = Harness.today.addingTimeInterval(Double(minutes) * 60)
            await sorter.sortInbox()
        }

        #expect(try details(h, before.id).readAgain == again)
    }

    @Test func tryAgainClearsTheFailure() async throws {
        let h = try Harness()
        let before = try readAgainTests.letter(h, in: "Work", text: "Made-up nonsense")
        await h.sorter().sortInbox()
        try DetailsEditor(folder: h.folder).requestReadAgain(for: before.id, now: Harness.today)

        let asked = try details(h, before.id)
        #expect(asked.readAgainFailed == nil)
        #expect(asked.readAgain == Harness.today)
    }

    @Test func aReadThatWorksClearsAnEarlierFailure() async throws {
        let h = try Harness()
        var before = try readAgainTests.letter(h, in: "Work")
        before.readAgainFailed = .tooSlow
        try DetailsStore(folder: h.folder).write(before)
        await h.sorter().sortInbox()

        let after = try details(h, before.id)
        #expect(after.readAgainFailed == nil)
        #expect(after.sender == "Lichtwerke")
    }

    @Test func heartbeatSaysWhichLetterIsBeingReadAndWhatWaits() async throws {
        let h = try Harness()
        let first = try readAgainTests.letter(h, in: "Work")
        let saw = Mutex<ReaderHeartbeat?>(nil)
        // The read's own call; the card question after it reads no letter in Inbox.
        h.model.whileAnswering = { saw.withLock { $0 = $0 ?? ReaderHeartbeat.read(in: h.folder) } }
        await h.sorter().sortInbox()
        let seen = saw.withLock { $0 }

        #expect(seen?.reading == first.id)
        #expect(seen?.queue == [first.id])
        let after = try #require(ReaderHeartbeat.read(in: h.folder))
        #expect(after.reading == nil)
        #expect(after.queue == nil)
        #expect(after.lastReadAt == Harness.today)
    }

    @Test func newInboxLettersQueueBeforeReadAgainRequests() async throws {
        let h = try Harness()
        let filed = try readAgainTests.letter(h, in: "Work")
        let url = try h.inboxFile("Scan.pdf", "Made-up water bill")
        let scan = try DocumentID.of(fileAt: url)
        h.model.installed = []
        await h.sorter().sortInbox()

        #expect(ReaderHeartbeat.read(in: h.folder)?.queue == [scan, filed.id])
    }

    @Test func heartbeatIsWrittenOnlyWhenSomethingChanges() throws {
        let h = try Harness()
        let id = DocumentID(hex: String(repeating: "ab", count: 32))!
        var heartbeat = SorterHeartbeat(hostName: "Made-up Mac")
        let start = Harness.today

        #expect(try heartbeat.beat(in: h.folder, now: start))
        #expect(try !heartbeat.beat(in: h.folder, now: start.addingTimeInterval(60)))
        #expect(try heartbeat.beat(in: h.folder, now: start.addingTimeInterval(61), queue: [id]))
        #expect(try heartbeat.beat(in: h.folder, now: start.addingTimeInterval(62), queue: [id], reading: id))
        #expect(try !heartbeat.beat(in: h.folder, now: start.addingTimeInterval(63), queue: [id], reading: id))
        #expect(try heartbeat.beat(in: h.folder, now: start.addingTimeInterval(64), read: true))
        #expect(try !heartbeat.beat(in: h.folder, now: start.addingTimeInterval(500)))
        #expect(try heartbeat.beat(in: h.folder, now: start.addingTimeInterval(64 + SorterHeartbeat.signOfLife)))
        #expect(ReaderHeartbeat.read(in: h.folder)?.heartbeat == start.addingTimeInterval(64 + SorterHeartbeat.signOfLife))
    }
}
