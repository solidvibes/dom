import DomCore
@testable import DomSorting
import Foundation
import Synchronization
import Testing

/// Stands in for `Task.sleep`: records each delay the sorter asks for and stays asleep until the test wakes it or the
/// wait is cancelled. Never returns at once, which would make follow-up passes loop.
final class FakeSleep: Sendable {
    private struct State {
        var sleeper: CheckedContinuation<Void, Never>?
        var cancelled = 0
    }

    let delays: AsyncStream<Duration>
    private let asked: AsyncStream<Duration>.Continuation
    private let state = Mutex(State())

    init() {
        (delays, asked) = AsyncStream.makeStream()
    }

    /// Waits ended by a cancel.
    var cancelled: Int { state.withLock { $0.cancelled } }

    func sleep(_ delay: Duration) async {
        await withTaskCancellationHandler {
            await withCheckedContinuation { sleeper in
                state.withLock { $0.sleeper = sleeper }
                asked.yield(delay)
                if Task.isCancelled { endByCancel() }
            }
        } onCancel: {
            endByCancel()
        }
    }

    func wake() {
        state.withLock { $0.sleeper.take() }?.resume()
    }

    private func endByCancel() {
        let sleeper = state.withLock { state in
            let sleeper = state.sleeper.take()
            if sleeper != nil { state.cancelled += 1 }
            return sleeper
        }
        sleeper?.resume()
    }
}

struct FollowUpTests {
    let h: Harness
    let sleep = FakeSleep()

    init() throws {
        h = try Harness()
    }

    func sorter() -> Sorter {
        let sleep = sleep
        return Sorter(
            settings: h.settings, documentReader: h.model, localReader: h.model, toDoWriter: h.toDo, textReader: FakeTextReader(),
            readiness: FileReadiness(stabilityInterval: .zero), now: { Harness.today }, sleep: { await sleep.sleep($0) }
        )
    }

    /// The next `count` delays asked for, waking the sorter after each but the last.
    func delays(_ count: Int) async -> [Duration] {
        var delays: [Duration] = []
        for await delay in sleep.delays {
            delays.append(delay)
            if delays.count == count { break }
            sleep.wake()
        }
        return delays
    }

    @Test(.timeLimit(.minutes(1))) func ollamaAwayWaitsLongerEachTimeUpToAMinute() async throws {
        try h.inboxFile("Scan.pdf", "Made-up electricity bill")
        h.model.reachable = false
        let sorter = sorter()
        await sorter.rescan()
        #expect(await delays(6) == [5, 10, 20, 40, 60, 60].map(Duration.seconds))
        #expect(await sorter.status.activity == .waitingForOllama)
        await sorter.pause(.paused)
    }

    @Test func theChosenAIWaitsLikeOllama() {
        for wait in [AIWait.keyLocked, .unreachable, .appleNotReady] {
            #expect(SorterActivity.waitingForAI(wait).isWaiting)
        }
        #expect(!SorterActivity.needsKey.isWaiting)
        #expect(!SorterActivity.noLocalReader.isWaiting)
    }

    @Test(.timeLimit(.minutes(1))) func filesStillArrivingAreLookedAtAgainAfterFiveSeconds() async throws {
        try h.inboxFile(".Scan.pdf.icloud", "Not downloaded yet")
        let sorter = sorter()
        await sorter.rescan()
        #expect(await delays(3) == [5, 5, 5].map(Duration.seconds))
        await sorter.pause(.paused)
    }

    @Test(.timeLimit(.minutes(1))) func pauseEndsTheWait() async throws {
        try h.inboxFile("Scan.pdf", "Made-up electricity bill")
        h.model.reachable = false
        let sorter = sorter()
        await sorter.rescan()
        #expect(await delays(1) == [.seconds(5)])
        await sorter.pause(.paused)
        #expect(sleep.cancelled == 1)
        #expect(await sorter.status.activity == .paused)
    }
}
