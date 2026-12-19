import DomCore
@testable import DomSorting
import Foundation
import Synchronization
import Testing

/// An online reader that runs `hook` before each answer, to move the clock or stop the run mid-letter.
final class HookedReader: DocumentReading {
    let inner: RecordingOnlineReader
    private let current = Mutex<(@Sendable () async -> Void)?>(nil)

    init(_ inner: RecordingOnlineReader) {
        self.inner = inner
    }

    var hook: (@Sendable () async -> Void)? {
        get { current.withLock { $0 } }
        set { current.withLock { $0 = newValue } }
    }

    func installedModels() async throws -> [String] {
        try await inner.installedModels()
    }

    func answer(model: String, messages: [ChatMessage], format: JSONValue, timeout: TimeInterval) async throws -> String {
        await hook?()
        return try await inner.answer(model: model, messages: messages, format: format, timeout: timeout)
    }
}

/// "Sort this folder" (`SorterScope.sortRun`): filed letters read again in this process, nothing renamed or moved.
struct SorterSortRunTests {
    static let bill = "Made-up electricity bill, €84.20 due 15.11.2026"

    func sorter(_ s: ChoiceSetup, ids: [DocumentID], apple: DocumentReading? = nil, online: DocumentReading? = nil) -> Sorter {
        let full = ModelRouter(locals: [], apple: apple, mistral: online ?? s.online, claude: s.online, ollama: s.h.model)
        let localOnly = ModelRouter.localOnly(
            locals: [], apple: s.place == .iPhone ? s.local : nil, ollama: s.place == .mac ? s.local : s.h.model
        )
        let clock = s.clock
        return Sorter(
            settings: s.h.settings, documentReader: full, localReader: localOnly, toDoWriter: s.h.toDo, textReader: FakeTextReader(),
            readiness: FileReadiness(stabilityInterval: .zero), now: { clock.now }, scope: .sortRun(ids: ids)
        )
    }

    func read(_ s: ChoiceSetup, _ id: DocumentID) throws -> DocumentDetails {
        try #require(try DetailsStore(folder: s.h.folder).read(id))
    }

    func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
    }

    @Test func allowedLettersGoOnlineAndKeptLocalOnesAreReadHereNothingMoves() async throws {
        let s = try ChoiceSetup()
        let apartment = try s.filed(Self.bill, in: "Apartment", number: 1)
        let health = try s.filed("Made-up letter with nothing to give it away", in: "Health/Doctor", number: 2)

        let outcome = await sorter(s, ids: [apartment.id, health.id]).sortRun()
        #expect(outcome == SortRunOutcome(read: [apartment.id, health.id], notRead: [], end: .done))
        #expect(s.online.calls.count == 1, "Only the allowed letter goes online")
        #expect(try read(s, apartment.id).readWith == ReadWith(model: MistralReader.id, ocr: false, place: .mac))
        #expect(try read(s, health.id).readWith == ReadWith(model: "mistral:latest", ocr: false, place: .mac))

        let after = try read(s, apartment.id)
        #expect(after.sender == "Lichtwerke")
        #expect(after.rereadAt == Harness.today)
        #expect(after.state == .filed)
        #expect(after.folder == "Apartment")
        #expect(after.fileName == "Letter 1.pdf")
        #expect(after.readCardsAgain != nil, "The reading Mac reads it for cards later")
        #expect(s.local.calls.isEmpty, "No card step in a sort run")
        #expect(s.h.toDo.reminders.isEmpty)
        #expect(s.h.toDo.events.isEmpty)
        #expect(!exists(s.h.folder.readerStatusURL), "No heartbeat")
        #expect(!exists(s.h.folder.claimURL(for: apartment.id)), "No claims")

        var library = Library(folder: s.h.folder)
        try library.refresh()
        let list = FolderSort.list(library.items(under: "Apartment"), folderPaths: try s.h.folder.folderPaths(), notRead: [])
        let name = FileNamer.name(date: try #require(after.documentDate), sender: "Lichtwerke", type: "Electricity bill", subject: "October")
        #expect(list.proposals.map(\.toName) == [name], "The new name comes from what the read wrote")
    }

    @Test func onTheIPhoneAKeptLocalLetterWithoutALocalReaderIsNotRead() async throws {
        let s = try ChoiceSetup(place: .iPhone)
        let apartment = try s.filed(Self.bill, in: "Apartment", number: 1)
        let health = try s.filed("Made-up letter with nothing to give it away", in: "Health/Doctor", number: 2)

        let outcome = await sorter(s, ids: [apartment.id, health.id]).sortRun()
        #expect(outcome.read == [apartment.id])
        #expect(outcome.notRead == [health.id])
        #expect(outcome.end == .done)
        #expect(s.online.calls.count == 1)
        #expect(try read(s, health.id).rereadAt == nil)
        #expect(try read(s, apartment.id).readWith?.place == .iPhone)
    }

    @Test func onTheIPhoneAppleReadsTheKeptLocalLetter() async throws {
        let s = try ChoiceSetup(place: .iPhone)
        let health = try s.filed("Made-up letter with nothing to give it away", in: "Health/Doctor", number: 1)

        let outcome = await sorter(s, ids: [health.id], apple: s.firstReads).sortRun()
        #expect(outcome.read == [health.id])
        #expect(s.online.calls.isEmpty)
        #expect(try read(s, health.id).readWith?.model == ReaderKind.appleModel)
    }

    @Test func aLetterNotFiledOrWithReadAgainWaitingIsNotRead() async throws {
        let s = try ChoiceSetup()
        var waiting = try s.filed(Self.bill, in: "Apartment", number: 1)
        waiting.readAgain = Harness.today
        try DetailsStore(folder: s.h.folder).write(waiting)
        var reading = try s.filed(Self.bill + " again", in: "Apartment", number: 2)
        reading.state = .reading
        try DetailsStore(folder: s.h.folder).write(reading)

        let outcome = await sorter(s, ids: [waiting.id, reading.id]).sortRun()
        #expect(outcome.read.isEmpty)
        #expect(outcome.notRead == [waiting.id, reading.id])
        #expect(s.online.calls.isEmpty)
        #expect(try read(s, waiting.id).readAgain == Harness.today, "The owner's own request stays for the reader")
    }

    @Test func stopEndsTheRunAfterTheLetterBeingRead() async throws {
        let s = try ChoiceSetup()
        let first = try s.filed(Self.bill, in: "Apartment", number: 1)
        let second = try s.filed(Self.bill + " too", in: "Apartment", number: 2)
        let online = HookedReader(s.online)
        let sorter = sorter(s, ids: [first.id, second.id], online: online)
        online.hook = { await sorter.stopSortRun() }

        let outcome = await sorter.sortRun()
        #expect(outcome == SortRunOutcome(read: [first.id], notRead: [second.id], end: .stopped))
        #expect(try read(s, second.id).rereadAt == nil)
    }

    @Test func theRunEndsAfterTwoMinutesWithoutALetterRead() async throws {
        let s = try ChoiceSetup()
        let first = try s.filed(Self.bill, in: "Apartment", number: 1)
        let second = try s.filed(Self.bill + " too", in: "Apartment", number: 2)
        let online = HookedReader(s.online)
        let clock = s.clock
        online.hook = { clock.now = clock.now.addingTimeInterval(150) }
        s.online.script = [URLError(.badServerResponse)]

        let outcome = await sorter(s, ids: [first.id, second.id], online: online).sortRun()
        #expect(outcome == SortRunOutcome(read: [], notRead: [first.id, second.id], end: .timeLimit))
        #expect(s.online.calls.count == 1, "The first letter's failed answer, none for the second")
    }

    @Test func theRunEndsAfterFifteenMinutesInAll() async throws {
        let s = try ChoiceSetup()
        let letters = try (1...3).map { try s.filed(Self.bill + " \($0)", in: "Apartment", number: $0) }
        let online = HookedReader(s.online)
        let clock = s.clock
        online.hook = { clock.now = clock.now.addingTimeInterval(8 * 60) }

        let outcome = await sorter(s, ids: letters.map(\.id), online: online).sortRun()
        #expect(outcome == SortRunOutcome(read: [letters[0].id, letters[1].id], notRead: [letters[2].id], end: .timeLimit))
    }

    @Test func noKeyEndsTheRunAndNothingIsRead() async throws {
        let s = try ChoiceSetup()
        let first = try s.filed(Self.bill, in: "Apartment", number: 1)
        let second = try s.filed(Self.bill + " too", in: "Apartment", number: 2)
        s.online.script = [OnlineReaderError.keyRejected]

        let outcome = await sorter(s, ids: [first.id, second.id]).sortRun()
        #expect(outcome == SortRunOutcome(read: [], notRead: [first.id, second.id], end: .blocked(.needsKey)))
    }

    @Test func correctionsSurviveSort() async throws {
        let s = try ChoiceSetup()
        let letter = try s.filed(Self.bill, in: "Apartment", number: 1)
        let corrected = Amount(minor: 4_915, currency: "EUR")
        try CorrectionStore(folder: s.h.folder).set(.amount, to: Corrections.json(corrected), for: letter.id, at: Harness.today)

        let outcome = await sorter(s, ids: [letter.id]).sortRun()
        #expect(outcome.read == [letter.id])
        let after = try read(s, letter.id)
        #expect(after.amount == corrected)
        #expect(after.sender == "Lichtwerke")
    }

    @Test func aCorrectionStillComingFromICloudLeavesTheLetterAsItIs() async throws {
        let s = try ChoiceSetup()
        let letter = try s.filed(Self.bill, in: "Apartment", number: 1)
        try FileManager.default.createDirectory(at: s.h.folder.correctionsFolder, withIntermediateDirectories: true)
        try Data().write(to: CloudPlaceholder.placeholderURL(for: s.h.folder.correctionsURL(for: letter.id)))

        let outcome = await sorter(s, ids: [letter.id]).sortRun()
        #expect(outcome.notRead == [letter.id])
        #expect(try read(s, letter.id).sender == "Kestrel")
    }

    @Test func aSortRunScopeNeverRunsAPass() async throws {
        let s = try ChoiceSetup()
        try s.h.inboxFile("Scan.pdf", Self.bill)
        await sorter(s, ids: []).sortInbox()

        #expect(try s.h.inboxNames() == ["Scan.pdf"])
        #expect(s.online.calls.isEmpty)
    }
}
