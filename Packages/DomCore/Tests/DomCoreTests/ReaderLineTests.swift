import Foundation
import Testing

@testable import DomCore

struct ReaderLineTests {
    static let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func file(_ state: ReaderState?, age: TimeInterval = 60, name: String? = "MacBook Air") -> ReaderHeartbeat {
        var heartbeat = ReaderHeartbeat(hostName: "Old Mac", heartbeat: Self.now.addingTimeInterval(-age), lastReadAt: nil)
        heartbeat.readerName = name
        heartbeat.state = state
        return heartbeat
    }

    private func line(
        _ heartbeat: ReaderHeartbeat?, live: ReaderState? = nil, waiting: Int = 2, isReader: Bool = false
    ) -> ReaderLine? {
        ReaderLine.make(heartbeat: heartbeat, live: live, waiting: waiting, isReader: isReader, now: Self.now)
    }

    @Test func readingShowsItsProgressEvenWhenNothingElseWaits() {
        let reading = line(file(.reading(current: 2, total: 5)), waiting: 0)
        #expect(reading?.kind == .reading)
        #expect(reading?.current == 2)
        #expect(reading?.total == 5)
        #expect(reading?.readerName == "MacBook Air")
    }

    @Test(arguments: [
        (ReaderState.cannotReachModel, ReaderLine.Kind.cannotReachModel),
        (.chooseModel, .chooseModel),
        (.modelNotInstalled, .modelNotInstalled),
        (.onlineModel, .onlineModel),
        (.needsKey, .needsKey),
        (.paused, .paused),
        (.off, .off),
    ])
    func eachStuckStateShowsOnlyWhileLettersWait(state: ReaderState, kind: ReaderLine.Kind) {
        #expect(line(file(state))?.kind == kind)
        #expect(line(file(state), waiting: 0) == nil)
    }

    @Test func idleAndFreshShowsNothing() {
        #expect(line(file(.idle)) == nil)
    }

    @Test func aFileWithoutAStateShowsNothingWhileFresh() {
        #expect(line(file(nil)) == nil)
    }

    @Test func aFileOverThirtyMinutesOldShowsQuietWhileLettersWait() {
        let old = file(.idle, age: 31 * 60)
        let quiet = line(old)
        #expect(quiet?.kind == .quiet)
        #expect(quiet?.since == old.heartbeat)
        #expect(line(file(.reading(current: 1, total: 2), age: 31 * 60))?.kind == .quiet)
        #expect(line(old, waiting: 0) == nil)
        #expect(line(file(.idle, age: 30 * 60)) == nil)
    }

    @Test func pausedAndOffStayWhenTheFileGrowsOld() {
        #expect(line(file(.paused, age: 3 * 3600))?.kind == .paused)
        #expect(line(file(.off, age: 3 * 3600))?.kind == .off)
        #expect(line(file(.paused, age: 3 * 3600), waiting: 0) == nil)
    }

    @Test func noFileShowsNeverSeenWhileLettersWait() {
        #expect(line(nil)?.kind == .neverSeen)
        #expect(line(nil, waiting: 0) == nil)
    }

    @Test func thisMacsLiveStateBeatsTheFile() {
        let stale = file(.idle, age: 3 * 3600)
        #expect(line(stale, live: .cannotReachModel, isReader: true)?.kind == .cannotReachModel)
        #expect(line(file(.cannotReachModel), live: .idle, isReader: true) == nil)
        #expect(line(nil, live: .reading(current: 1, total: 3), isReader: true)?.kind == .reading)
    }

    @Test func cannotOpenFolderShowsOnlyFromTheLiveState() {
        let mine = line(file(.idle), live: .cannotOpenFolder, isReader: true)
        #expect(mine?.kind == .cannotOpenFolder)
        #expect(mine?.isThisMac == true)
        #expect(line(file(.cannotOpenFolder)) == nil)
        #expect(line(file(.idle), live: .cannotOpenFolder, waiting: 0, isReader: true) == nil)
    }

    @Test func theNameFallsBackToTheHostAndThisMacIsFlagged() {
        #expect(line(file(.paused, name: nil))?.readerName == "Old Mac")
        #expect(line(file(.paused))?.isThisMac == false)
        #expect(line(file(.paused), isReader: true)?.isThisMac == true)
    }
}

struct ModelAnswersTests {
    private func file(_ state: ReaderState?, age: TimeInterval = 60) -> ReaderHeartbeat {
        var heartbeat = ReaderHeartbeat(
            hostName: "Old Mac", heartbeat: ReaderLineTests.now.addingTimeInterval(-age), lastReadAt: nil
        )
        heartbeat.state = state
        return heartbeat
    }

    private func answers(_ heartbeat: ReaderHeartbeat?) -> ModelAnswers {
        ModelAnswers.make(heartbeat: heartbeat, now: ReaderLineTests.now)
    }

    @Test func idleAndReadingAreYes() {
        #expect(answers(file(.idle)) == .yes)
        #expect(answers(file(.reading(current: 1, total: 2))) == .yes)
    }

    @Test func aStuckModelStateSaysWhy() {
        #expect(answers(file(.cannotReachModel)) == .no(.cannotReachModel))
        #expect(answers(file(.chooseModel)) == .no(.chooseModel))
        #expect(answers(file(.modelNotInstalled)) == .no(.modelNotInstalled))
        #expect(answers(file(.onlineModel)) == .no(.onlineModel))
        #expect(answers(file(.needsKey)) == .no(.needsKey))
    }

    @Test func staleFilesPausedOffAndNoStateAreNotKnown() {
        #expect(answers(file(.idle, age: 31 * 60)) == .notKnown)
        #expect(answers(file(.paused)) == .notKnown)
        #expect(answers(file(.off)) == .notKnown)
        #expect(answers(file(nil)) == .notKnown)
        #expect(answers(nil) == .notKnown)
    }
}
