@testable import DomCore
import Foundation
import Testing

struct ReadAgainStatusTests {
    let id = DocumentID(hex: String(repeating: "1f", count: 32))!
    let other = DocumentID(hex: String(repeating: "2e", count: 32))!
    let now = Date(timeIntervalSince1970: 1_793_481_243)

    func letter(
        readAgain: Date? = nil, failed: ReadAgainFailure? = nil, rereadAt: Date? = nil, state: DocumentState = .filed, addedAt: Date? = nil
    ) -> DocumentDetails {
        var details = DocumentDetails(
            id: id, state: state, folder: state == .reading ? "Inbox" : "Work", fileName: "Made-up letter.pdf", fileSize: 1,
            originalFileName: "Scan.pdf", addedAt: addedAt ?? now
        )
        details.readAgain = readAgain
        details.readAgainFailed = failed
        details.rereadAt = rereadAt
        return details
    }

    func heartbeat(minutesAgo: Double, reading: DocumentID? = nil, queue: [DocumentID]? = nil) -> ReaderHeartbeat {
        var heartbeat = ReaderHeartbeat(hostName: "Made-up Mac", heartbeat: now.addingTimeInterval(-minutesAgo * 60), lastReadAt: nil)
        heartbeat.reading = reading
        heartbeat.queue = queue
        return heartbeat
    }

    func text(_ details: DocumentDetails, _ heartbeat: ReaderHeartbeat?) -> String? {
        ReadAgainStatus(details, heartbeat: heartbeat, now: now)?.text(appName: "Dom", now: now)
    }

    @Test func inLineWithLettersAhead() {
        let asked = letter(readAgain: now)
        #expect(text(asked, heartbeat(minutesAgo: 1, reading: other, queue: [other, other, id]))
            == "In line to be read again. Dom on your Mac checks about once a minute. 2 letters ahead.")
        #expect(text(asked, heartbeat(minutesAgo: 1, queue: [other, id]))?.hasSuffix(" 1 letter ahead.") == true)
    }

    @Test func inLineBeforeDomSorterHasPickedItUp() {
        #expect(text(letter(readAgain: now), heartbeat(minutesAgo: 9))
            == "In line to be read again. Dom on your Mac checks about once a minute.")
        #expect(text(letter(readAgain: now), heartbeat(minutesAgo: 1, queue: [id]))
            == "In line to be read again. Dom on your Mac checks about once a minute.")
    }

    @Test func beingReadNow() {
        #expect(ReadAgainStatus(letter(readAgain: now), heartbeat: heartbeat(minutesAgo: 0, reading: id, queue: [id]), now: now) == .reading)
        #expect(text(letter(readAgain: now), heartbeat(minutesAgo: 0, reading: id)) == "Being read again now…")
    }

    @Test func readerNotSeen() {
        let away = heartbeat(minutesAgo: 31, reading: id)
        #expect(ReadAgainStatus(letter(readAgain: now), heartbeat: away, now: now) == .sorterAway(since: away.heartbeat))
        let words = text(letter(readAgain: now), away)
        #expect(words?.hasPrefix("Dom on your Mac hasn't been seen since ") == true)
        #expect(words?.hasSuffix(". Open it there to finish this.") == true)
        #expect(text(letter(readAgain: now), nil) == "Dom on your Mac hasn't been seen yet. Open it there to finish this.")
    }

    @Test func failedWithAReason() {
        #expect(text(letter(failed: .noText), nil) == "Couldn't read it again. Dom found no text in it.")
        #expect(text(letter(failed: .noAnswer), nil) == "Couldn't read it again. The AI on your Mac gave no usable answer.")
        #expect(text(letter(failed: .tooSlow), nil) == "Couldn't read it again. The AI on your Mac took too long.")
        #expect(text(letter(failed: .notFound), nil) == "Couldn't read it again. The file wasn't found on your Mac.")
        #expect(text(letter(failed: .notDownloaded), nil) == "Couldn't read it again. The file didn't finish downloading to your Mac.")
    }

    @Test func readAgainJustNowThenNothing() {
        #expect(text(letter(rereadAt: now.addingTimeInterval(-60)), nil) == "Read again just now")
        #expect(text(letter(rereadAt: now.addingTimeInterval(-ReadAgainStatus.doneFor)), nil) == nil)
        #expect(text(letter(), heartbeat(minutesAgo: 1)) == nil)
    }

    var fifteenMinutesAgo: Date { now.addingTimeInterval(-ReadAgainStatus.patience) }

    @Test func aFirstReadSaysNothingAndOffersNoReadAgainForFifteenMinutes() {
        let fresh = letter(state: .reading, addedAt: now.addingTimeInterval(-14 * 60))
        #expect(ReadAgainStatus(fresh, heartbeat: heartbeat(minutesAgo: 1, queue: [id]), now: now) == nil)
        #expect(!ReadAgainStatus.canAsk(fresh, heartbeat: heartbeat(minutesAgo: 1, queue: [id]), now: now))
    }

    @Test func aFirstReadStuckForFifteenMinutesSaysWhyAndOffersReadAgain() {
        let stuck = letter(state: .reading, addedAt: fifteenMinutesAgo)
        #expect(text(stuck, heartbeat(minutesAgo: 1)) == "Not read yet: Dom on your Mac hasn't picked it up in 15 minutes.")
        #expect(text(stuck, heartbeat(minutesAgo: 1, queue: [id]))
            == "Not read yet: it has been in line on your Mac for over 15 minutes.")
        #expect(text(stuck, heartbeat(minutesAgo: 1, reading: other, queue: [other, id])) == nil, "Busy with another letter")
        #expect(text(stuck, nil) == "Not read yet: Dom on your Mac hasn't been seen yet.")
        #expect(text(stuck, heartbeat(minutesAgo: 31))?.hasPrefix("Not read yet: Dom on your Mac hasn't been seen since ") == true)
        #expect(ReadAgainStatus.canAsk(stuck, heartbeat: heartbeat(minutesAgo: 1), now: now))
        #expect(ReadAgainStatus.canAsk(stuck, heartbeat: nil, now: now))
    }

    @Test func aLetterBeingReadNowIsNeverStuck() {
        let long = letter(state: .reading, addedAt: now.addingTimeInterval(-3_600))
        let readingIt = heartbeat(minutesAgo: 0, reading: id, queue: [id])
        #expect(ReadAgainStatus(long, heartbeat: readingIt, now: now) == nil)
        #expect(!ReadAgainStatus.canAsk(long, heartbeat: readingIt, now: now))
    }

    @Test func tryAgainOnAStuckFirstReadWaitsItsOwnFifteenMinutes() {
        let asked = letter(readAgain: now.addingTimeInterval(-60), state: .reading, addedAt: now.addingTimeInterval(-3_600))
        #expect(ReadAgainStatus(asked, heartbeat: heartbeat(minutesAgo: 1, queue: [id]), now: now) == .waiting(ahead: 0))
        #expect(!ReadAgainStatus.canAsk(asked, heartbeat: heartbeat(minutesAgo: 1, queue: [id]), now: now))
        let again = letter(readAgain: fifteenMinutesAgo, state: .reading, addedAt: now.addingTimeInterval(-3_600))
        #expect(ReadAgainStatus(again, heartbeat: heartbeat(minutesAgo: 1), now: now) == .stalled(.notPickedUp, firstRead: true))
        #expect(ReadAgainStatus.canAsk(again, heartbeat: heartbeat(minutesAgo: 1), now: now))
    }

    @Test func aRequestWaitingFifteenMinutesIsOfferedAgain() {
        let waiting = letter(readAgain: fifteenMinutesAgo)
        #expect(text(waiting, heartbeat(minutesAgo: 1, queue: [id]))
            == "Not read again yet: it has been in line on your Mac for over 15 minutes.")
        #expect(ReadAgainStatus.canAsk(waiting, heartbeat: heartbeat(minutesAgo: 1, queue: [id]), now: now))
        #expect(text(waiting, heartbeat(minutesAgo: 1, reading: other, queue: [other, id]))?.hasPrefix("In line to be read again.") == true)
        #expect(!ReadAgainStatus.canAsk(letter(readAgain: now), heartbeat: heartbeat(minutesAgo: 1, queue: [id]), now: now))
    }

    @Test func readAgainIsOfferedOnAReadLetterAndAfterAFailure() {
        #expect(ReadAgainStatus.canAsk(letter(), heartbeat: nil, now: now))
        #expect(ReadAgainStatus.canAsk(letter(rereadAt: now), heartbeat: nil, now: now))
        #expect(ReadAgainStatus.canAsk(letter(failed: .notFound, state: .reading), heartbeat: nil, now: now))
    }
}
