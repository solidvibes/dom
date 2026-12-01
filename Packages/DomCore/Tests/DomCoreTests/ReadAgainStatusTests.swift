@testable import DomCore
import Foundation
import Testing

struct ReadAgainStatusTests {
    let id = DocumentID(hex: String(repeating: "1f", count: 32))!
    let other = DocumentID(hex: String(repeating: "2e", count: 32))!
    let now = Date(timeIntervalSince1970: 1_793_481_243)

    func letter(readAgain: Date? = nil, failed: ReadAgainFailure? = nil, rereadAt: Date? = nil) -> DocumentDetails {
        var details = DocumentDetails(
            id: id, state: .filed, folder: "Work", fileName: "Made-up letter.pdf", fileSize: 1,
            originalFileName: "Scan.pdf", addedAt: now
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
}
