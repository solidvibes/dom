import DomCore
import Foundation
import Synchronization
import Testing

@testable import DomSorting

private final class Clock: Sendable {
    private let value = Mutex(Harness.today)

    var now: Date { value.withLock { $0 } }

    func advance(minutes: Double) { value.withLock { $0 = Harness.today.addingTimeInterval(minutes * 60) } }
}

struct ReaderStateTests {
    static let kitchen = ReaderIdentity(id: "A1", name: "MacBook Air")
    static let study = ReaderIdentity(id: "B2", name: "Mac Studio")

    private func sorter(
        _ h: Harness, clock: Clock = Clock(), reader: ReaderIdentity? = nil, paused: PauseReason? = nil
    ) -> Sorter {
        Sorter(
            settings: h.settings, documentReader: h.model, localReader: h.model, toDoWriter: h.toDo, textReader: FakeTextReader(),
            readiness: FileReadiness(stabilityInterval: .zero), now: { clock.now }, scope: reader.map { .namedReader($0) } ?? .everyLetter, paused: paused
        )
    }

    private func written(_ h: Harness) -> ReaderHeartbeat? { ReaderHeartbeat.read(in: h.folder) }

    @Test func allSortedAfterReadingIsWrittenInTheSamePass() async throws {
        let h = try Harness()
        try h.inboxFile("Scan.pdf", "Made-up electricity bill")
        await sorter(h).sortInbox()
        #expect(written(h)?.state == .idle)
    }

    @Test func aBlockMetMidPassIsWrittenInTheSamePass() async throws {
        let h = try Harness()
        try h.inboxFile("Scan.pdf", "Made-up electricity bill")
        h.model.reachable = false
        await sorter(h).sortInbox()
        #expect(written(h)?.state == .cannotReachModel)
    }

    @Test func eachBlockIsWrittenAsItsOwnState() async throws {
        let h = try Harness()
        try h.inboxFile("Scan.pdf", "Made-up electricity bill")
        h.settings.model = nil
        await sorter(h).sortInbox()
        #expect(written(h)?.state == .chooseModel)

        h.settings.model = "gone"
        await sorter(h).sortInbox()
        #expect(written(h)?.state == .modelNotInstalled)

        h.settings.model = "llama:cloud"
        await sorter(h).sortInbox()
        #expect(written(h)?.state == .onlineModel)
    }

    @Test func withNothingToReadTheModelIsStillChecked() async throws {
        let h = try Harness()
        let clock = Clock()
        let sorter = sorter(h, clock: clock)
        await sorter.sortInbox()
        #expect(written(h)?.state == .idle)

        h.model.reachable = false
        clock.advance(minutes: 1)
        await sorter.sortInbox()
        #expect(written(h)?.state == .cannotReachModel)
        #expect(await sorter.status.activity == .waitingForOllama)
        #expect(h.model.calls.isEmpty)
    }

    @Test func theSameStateWritesNothing() async throws {
        let h = try Harness()
        let clock = Clock()
        let sorter = sorter(h, clock: clock)
        await sorter.sortInbox()
        let first = try #require(written(h)).heartbeat

        clock.advance(minutes: 1)
        await sorter.sortInbox()
        #expect(written(h)?.heartbeat == first)

        clock.advance(minutes: 11)
        await sorter.sortInbox()
        #expect(written(h)?.heartbeat == Harness.today.addingTimeInterval(11 * 60))
    }

    @Test func pauseAndStopWriteOnceWhenThisMacIsTheReader() async throws {
        let h = try Harness()
        let clock = Clock()
        let sorter = sorter(h, clock: clock, reader: Self.kitchen)
        await sorter.sortInbox()
        #expect(written(h)?.state == .idle)

        clock.advance(minutes: 1)
        await sorter.pause(.paused)
        #expect(written(h)?.state == .paused)
        #expect(written(h)?.heartbeat == Harness.today.addingTimeInterval(60))

        clock.advance(minutes: 2)
        await sorter.pause(.off)
        #expect(written(h)?.state == .off)

        clock.advance(minutes: 3)
        await sorter.sortInbox()
        #expect(written(h)?.heartbeat == Harness.today.addingTimeInterval(120))
    }

    @Test func pauseNeverClaimsTheRole() async throws {
        let h = try Harness()
        let sorter = sorter(h, reader: Self.kitchen)
        await sorter.pause(.paused)
        #expect(written(h) == nil)
        await sorter.pause(.off)
        #expect(written(h) == nil)
    }

    @Test func pauseWritesNothingWhenAnotherMacIsTheReader() async throws {
        let h = try Harness()
        try ReaderRole.claim(in: h.folder, by: Self.study, oldSorterRunning: false, now: Harness.today)
        let before = try #require(written(h))
        let sorter = sorter(h, reader: Self.kitchen)
        await sorter.pause(.off)
        #expect(written(h) == before)
    }

    @Test func aPausedLaunchWritesItsStateOnce() async throws {
        let h = try Harness()
        try ReaderRole.claim(in: h.folder, by: Self.kitchen, oldSorterRunning: false, now: Harness.today)
        let clock = Clock()
        clock.advance(minutes: 1)
        let sorter = sorter(h, clock: clock, reader: Self.kitchen, paused: .off)
        await sorter.sortInbox()
        #expect(written(h)?.state == .off)
        #expect(written(h)?.heartbeat == Harness.today.addingTimeInterval(60))

        clock.advance(minutes: 2)
        await sorter.sortInbox()
        #expect(written(h)?.heartbeat == Harness.today.addingTimeInterval(60))

        clock.advance(minutes: 45)
        await sorter.sortInbox()
        #expect(written(h)?.heartbeat == Harness.today.addingTimeInterval(60), "No sign of life while paused")
    }

    @Test func aPausedLaunchWithAnotherReaderWritesNothing() async throws {
        let h = try Harness()
        try ReaderRole.claim(in: h.folder, by: Self.study, oldSorterRunning: false, now: Harness.today)
        let before = try #require(written(h))
        await sorter(h, reader: Self.kitchen, paused: .paused).sortInbox()
        #expect(written(h) == before)
    }

    @Test func domSorterWritesItsStateWithoutANamedReader() async throws {
        let h = try Harness()
        await sorter(h).sortInbox()
        #expect(written(h)?.state == .idle)
        #expect(written(h)?.readerID == nil)
    }
}
