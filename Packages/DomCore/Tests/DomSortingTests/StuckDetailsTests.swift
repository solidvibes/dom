import DomCore
@testable import DomSorting
import Foundation
import Testing

/// Letters Dom Sorter logged as "details can't be read; left alone" on every pass.
struct StuckDetailsTests {
    let readAgainTests = ReadAgainTests()

    func fields(_ h: Harness, _ id: DocumentID) throws -> [String: JSONValue] {
        try JSONDecoder().decode([String: JSONValue].self, from: Data(contentsOf: h.folder.detailsURL(for: id)))
    }

    func write(_ fields: [String: JSONValue], _ h: Harness, _ id: DocumentID) throws {
        try JSONEncoder().encode(fields).write(to: h.folder.detailsURL(for: id))
    }

    /// The way both apps write it when Read again is tapped: the moment of the tap, with fractions of a second.
    @Test func readAgainAsTheAppsWriteItIsReadBySorter() async throws {
        let h = try Harness()
        var before = try readAgainTests.letter(h, in: "Work")
        before.readAgain = nil
        try DetailsStore(folder: h.folder).write(before)
        let tapped = Date(timeIntervalSince1970: 1_793_000_000.734)
        try DetailsEditor(folder: h.folder).requestReadAgain(for: before.id, now: tapped)

        let stored = try #require(try DetailsStore(folder: h.folder).read(before.id))
        #expect(stored.readAgain == Date(timeIntervalSince1970: 1_793_000_000))
        await h.sorter().sortInbox()

        let details = try #require(try DetailsStore(folder: h.folder).read(before.id))
        #expect(details.sender == "Lichtwerke")
        #expect(details.readAgain == nil)
    }

    @Test func oddOptionalFieldsReadAsNotSet() throws {
        let h = try Harness()
        let before = try readAgainTests.letter(h, in: "Work")
        var fields = try fields(h, before.id)
        fields["readAgain"] = .string("yesterday")
        fields["amount"] = .string("84,20 €")
        fields["dueDate"] = .string("15.11.2026")
        fields["labels"] = .string("Electricity")
        try write(fields, h, before.id)

        let details = try #require(try DetailsStore(folder: h.folder).read(before.id))
        #expect(details.readAgain == nil)
        #expect(details.amount == nil)
        #expect(details.dueDate == nil)
        #expect(details.labels == nil)
        #expect(details.sender == "Musterbank")
    }

    /// A newer app's value an older Dom Sorter can't read survives its next write.
    @Test func oddOptionalFieldsAreKeptWhenWritten() throws {
        let h = try Harness()
        let before = try readAgainTests.letter(h, in: "Work")
        var fields = try fields(h, before.id)
        fields["paperCopy"] = .object(["status": .string("scanned")])
        fields["amount"] = .string("84,20 €")
        try write(fields, h, before.id)

        let store = DetailsStore(folder: h.folder)
        var details = try #require(try store.read(before.id))
        details.sender = "Lichtwerke"
        details.amount = Amount(minor: 8420, currency: "EUR")
        try store.write(details)

        let written = try self.fields(h, before.id)
        #expect(written["paperCopy"] == .object(["status": .string("scanned")]))
        #expect(written["amount"] == .object(["minor": .integer(8420), "currency": .string("EUR")]))
        #expect(written["sender"] == .string("Lichtwerke"))
    }

    /// Read as "nothing done", a letter would be renamed or get its reminder a second time.
    @Test func unreadableDoneLeavesTheLetterAlone() throws {
        let h = try Harness()
        let before = try readAgainTests.letter(h, in: "Work")
        var fields = try fields(h, before.id)
        fields["done"] = .integer(1)
        try write(fields, h, before.id)

        #expect(throws: DecodingError.self) { try DetailsStore(folder: h.folder).read(before.id) }
    }

    @Test func requiredFieldsStayStrict() throws {
        let h = try Harness()
        let before = try readAgainTests.letter(h, in: "Work")
        var fields = try fields(h, before.id)
        fields["state"] = .string("somewhere")
        try write(fields, h, before.id)

        #expect(throws: DecodingError.self) { try DetailsStore(folder: h.folder).read(before.id) }
    }

    @Test func letterWithAnOddOptionalFieldIsSortedNormally() async throws {
        let h = try Harness()
        let url = try h.inboxFile("Scan.pdf", "Made-up electricity bill")
        let id = try DocumentID.of(fileAt: url)
        var details = DocumentDetails(
            id: id, state: .reading, folder: DomFolder.inboxName, fileName: "Scan.pdf", fileSize: 24,
            originalFileName: "Scan.pdf", addedAt: Harness.today
        )
        details.pageCount = 1
        try DetailsStore(folder: h.folder).write(details)
        var fields = try fields(h, id)
        fields["pageCount"] = .string("one")
        try write(fields, h, id)

        await h.sorter().sortInbox()

        #expect(try h.inboxNames() == [Harness.sortedName])
        #expect(ReaderHeartbeat.read(in: h.folder)?.unreadable == nil)
    }

    @Test func unreadableDetailsAreLeftAloneAndToldToTheApps() async throws {
        let h = try Harness()
        let url = try h.inboxFile("Scan.pdf", "Made-up electricity bill")
        let id = try DocumentID.of(fileAt: url)
        let broken = Data(#"{"schema": 1, "id": "\#(id.hex)", "state": "somewhere"}"#.utf8)
        try broken.write(to: h.folder.detailsURL(for: id))

        await h.sorter().sortInbox()

        #expect(try h.inboxNames() == ["Scan.pdf"])
        #expect(try Data(contentsOf: h.folder.detailsURL(for: id)) == broken)
        #expect(h.model.calls.isEmpty)
        #expect(ReaderHeartbeat.read(in: h.folder)?.unreadable == ["Scan.pdf"])
    }

    @Test func decodingErrorsNameTheFieldNeverTheValue() throws {
        let h = try Harness()
        let before = try readAgainTests.letter(h, in: "Work")
        var fields = try fields(h, before.id)
        fields["addedAt"] = .string("Made-up private text")
        try write(fields, h, before.id)

        do {
            _ = try DetailsStore(folder: h.folder).read(before.id)
            Issue.record("Expected a decoding error")
        } catch {
            #expect(Sorter.kind(error) == "bad addedAt")
        }
    }
}
