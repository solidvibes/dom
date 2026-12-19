import DomCore
@testable import DomSorting
import Foundation
import Testing

/// The owner's corrections (`.dom/corrections/<id>.json`) win over every read.
struct CorrectionsReadTests {
    static let text = "Made-up electricity bill, €84.20 due 15.11.2026"
    static let iban = "DE02120300000000202051"
    static let payBy = Day(year: 2026, month: 12, day: 18)!
    static let corrected = Amount(minor: 4915, currency: "EUR")

    func correct(_ h: Harness, _ id: DocumentID) throws {
        let store = CorrectionStore(folder: h.folder)
        try store.set(.amount, to: Corrections.json(Self.corrected), for: id, at: Harness.today)
        try store.set(.dueDate, to: Corrections.json(Self.payBy), for: id, at: Harness.today)
        try store.set(.iban, to: .string(Self.iban), for: id, at: Harness.today)
    }

    @Test func readAgainKeepsACorrectedAmountPayByAndIBAN() async throws {
        let h = try Harness()
        let again = ReadAgainTests()
        let before = try again.letter(h, in: "Work", text: Self.text)
        try correct(h, before.id)
        await h.sorter().sortInbox()

        let details = try #require(try DetailsStore(folder: h.folder).read(before.id))
        #expect(details.amount == Self.corrected)
        #expect(details.dueDate == Self.payBy)
        #expect(details.toDo == "Pay Lichtwerke €49.15")
        #expect(details.paymentDetails?.iban == Self.iban)
        #expect(details.sender == "Lichtwerke", "A field with no correction is read again")
        #expect(details.readAgain == nil)
    }

    @Test func aCorrectionMadeBeforeAFirstReadLandsInItsReminder() async throws {
        let h = try Harness()
        let url = try h.inboxFile("Scan.pdf", Self.text)
        try correct(h, try DocumentID.of(fileAt: url))
        await h.sorter().sortInbox()

        let details = try #require(try h.details().first)
        #expect(details.amount == Self.corrected)
        #expect(details.dueDate == Self.payBy)
        #expect(h.toDo.reminders.map(\.title) == ["Pay Lichtwerke €49.15"])
        #expect(h.toDo.reminders.map(\.dueDate) == [Self.payBy])
        #expect(h.toDo.events.map(\.dueDate) == [Self.payBy])
    }

    @Test func aCorrectionWrittenWhileTheModelAnswersStillWins() async throws {
        let h = try Harness()
        let url = try h.inboxFile("Scan.pdf", Self.text)
        let id = try DocumentID.of(fileAt: url)
        let folder = h.folder
        h.model.whileAnswering = {
            try CorrectionStore(folder: folder).set(.amount, to: Corrections.json(Self.corrected), for: id, at: Harness.today)
        }
        await h.sorter().sortInbox()

        let details = try #require(try h.details().first)
        #expect(details.amount == Self.corrected)
        #expect(h.toDo.reminders.map(\.title) == ["Pay Lichtwerke €49.15"])
    }

    @Test func aCorrectionStillComingFromICloudLeavesTheLetterForALaterPass() async throws {
        let h = try Harness()
        let url = try h.inboxFile("Scan.pdf", Self.text)
        let id = try DocumentID.of(fileAt: url)
        try FileManager.default.createDirectory(at: h.folder.correctionsFolder, withIntermediateDirectories: true)
        try Data().write(to: CloudPlaceholder.placeholderURL(for: h.folder.correctionsURL(for: id)))
        let sorter = h.sorter()
        await sorter.sortInbox()

        #expect(try h.inboxNames() == ["Scan.pdf"], "Not renamed before its corrections arrive")
        #expect(h.toDo.reminders.isEmpty)
    }

    @Test func aBrokenCorrectionsFileIsReadWithoutItAndNeverRewritten() async throws {
        let h = try Harness()
        let url = try h.inboxFile("Scan.pdf", Self.text)
        let id = try DocumentID.of(fileAt: url)
        try FileManager.default.createDirectory(at: h.folder.correctionsFolder, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: h.folder.correctionsURL(for: id))
        await h.sorter().sortInbox()

        #expect(try h.details().first?.amount == Amount(minor: 8420, currency: "EUR"))
        #expect(try String(contentsOf: h.folder.correctionsURL(for: id), encoding: .utf8) == "not json")
    }
}
