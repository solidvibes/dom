import DomCore
@testable import DomSorting
import Foundation
import Testing

struct ReadAgainWaitTests {
    let id = DocumentID(hex: String(repeating: "ab", count: 32))!
    let asked = Harness.today

    func at(minutes: Double) -> Date {
        asked.addingTimeInterval(minutes * 60)
    }

    @Test func waitsThenGivesUpAfterItsPatience() {
        var wait = ReadAgainWait()
        #expect(wait.note(id, asked: asked, now: at(minutes: 0)) == .started)
        for minute in stride(from: 1.0, through: 14, by: 1) {
            #expect(wait.note(id, asked: asked, now: at(minutes: minute)) == .waiting)
        }
        #expect(wait.note(id, asked: asked, now: at(minutes: 15)) == .givesUp)
    }

    @Test func aNewerRequestStartsAgain() {
        var wait = ReadAgainWait()
        #expect(wait.note(id, asked: asked, now: at(minutes: 0)) == .started)
        #expect(wait.note(id, asked: asked, now: at(minutes: 4)) == .waiting)
        #expect(wait.note(id, asked: asked, now: at(minutes: 8)) == .waiting)
        let newer = at(minutes: 12)
        #expect(wait.note(id, asked: newer, now: at(minutes: 12)) == .started)
        for minute in [16.0, 20, 24] {
            #expect(wait.note(id, asked: newer, now: at(minutes: minute)) == .waiting)
        }
        #expect(wait.note(id, asked: newer, now: at(minutes: 27)) == .givesUp)
    }

    @Test func aGapBetweenPassesStartsAgain() {
        var wait = ReadAgainWait()
        #expect(wait.note(id, asked: asked, now: at(minutes: 0)) == .started)
        #expect(wait.note(id, asked: asked, now: at(minutes: 5)) == .waiting, "A 5-minute gap still counts")
        #expect(wait.note(id, asked: asked, now: at(minutes: 11)) == .started, "Asleep or paused for 6 minutes")
        #expect(wait.note(id, asked: asked, now: at(minutes: 15)) == .waiting)
        #expect(wait.note(id, asked: asked, now: at(minutes: 26)) == .started)
    }

    @Test func anEndedWaitStartsAgain() {
        var wait = ReadAgainWait()
        #expect(wait.note(id, asked: asked, now: at(minutes: 0)) == .started)
        wait.end(id)
        #expect(wait.note(id, asked: asked, now: at(minutes: 1)) == .started)
    }

    // MARK: Update

    func details(_ state: DocumentState, folder: String = DomFolder.inboxName, renamed: Bool = false) -> DocumentDetails {
        var details = DocumentDetails(
            id: id, state: state, folder: folder, fileName: "Scan.pdf", fileSize: 10, originalFileName: "Scan.pdf",
            addedAt: asked
        )
        details.done = Done(renamed: renamed, tagged: true)
        details.readAgain = asked
        details.cardsRead = asked
        details.readAgainFailed = .noAnswer
        details.suggestedFolder = "Apartment"
        return details
    }

    func update(now: Date = Harness.today) -> ReadAgainUpdate {
        let result = ReadResult(
            sender: "Lichtwerke", type: "Electricity bill", documentDate: Day(year: 2026, month: 10, day: 28)!,
            amount: Amount(minor: 8420, currency: "EUR"), toDo: "Pay Lichtwerke €84.20", suggestedFolder: "Apartment/Energy",
            labels: ["Electricity"], payment: .toPay
        )
        return ReadAgainUpdate(result: result, asked: asked, model: "mistral", pageCount: 2, usedOCR: true, now: now)
    }

    @Test func aFiledLetterTakesTheNewAnswerAndClearsTheRequest() {
        let later = at(minutes: 3)
        let (updated, firstRead) = update(now: later).applied(to: details(.filed, folder: "Apartment", renamed: true))
        #expect(!firstRead)
        #expect(updated.state == .filed)
        #expect(updated.suggestedFolder == "Apartment/Energy")
        #expect(updated.payment == .toPay)
        #expect(updated.toDo == "Pay Lichtwerke €84.20")
        #expect(updated.pageCount == 2)
        #expect(updated.readAt == later)
        #expect(updated.rereadAt == later)
        #expect(updated.readWith == ReadWith(model: "mistral", ocr: true, place: .mac))
        #expect(updated.readAgain == nil)
        #expect(updated.cardsRead == nil)
        #expect(updated.readCardsAgain == later, "Read for cards again too")
        #expect(updated.readAgainFailed == nil)
    }

    @Test func theOwnersPaymentMarkAndToDoStay() {
        var owned = details(.filed, folder: "Apartment", renamed: true)
        owned.paymentByOwner = true
        owned.payment = .paid
        owned.toDo = nil
        let (updated, _) = update().applied(to: owned)
        #expect(updated.payment == .paid)
        #expect(updated.toDo == nil)
        #expect(updated.sender == "Lichtwerke")
    }

    @Test func aNewerRequestStays() {
        var current = details(.filed, folder: "Apartment", renamed: true)
        let newer = at(minutes: 2)
        current.readAgain = newer
        let (updated, _) = update().applied(to: current)
        #expect(updated.readAgain == newer)
    }

    @Test func aNeverRenamedInboxLetterThatNeededALookFinishesLikeAFirstRead() {
        var current = details(.needsLook)
        current.needsLookReason = .modelAnswer
        let (updated, firstRead) = update().applied(to: current)
        #expect(firstRead)
        #expect(updated.state == .ready)
        #expect(updated.needsLookReason == nil)
        #expect(updated.done == Done(renamed: false, tagged: true))
    }

    @Test func aRenamedLetterThatNeededALookCountsAsDone() {
        var current = details(.needsLook, renamed: true)
        current.needsLookReason = .modelAnswer
        let (updated, firstRead) = update().applied(to: current)
        #expect(!firstRead)
        #expect(updated.state == .ready)
        #expect(updated.needsLookReason == nil)
        #expect(updated.done == Done(renamed: true, tagged: true, reminder: true, event: true))
    }
}
