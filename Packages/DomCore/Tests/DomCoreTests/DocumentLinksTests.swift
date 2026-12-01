@testable import DomCore
import Foundation
import Testing

struct DocumentLinksTests {
    @Test func linkAndUnlinkAnEvent() throws {
        let f = try DomFixture()
        let details = try f.document("Apartment", DomFixture.billName, state: .filed)
        let links = DocumentLinks(folder: f.folder)

        try links.link(details.id, toEvent: "evt-1")
        try links.link(details.id, toEvent: "evt-1")
        try links.link(details.id, toEvent: "evt-2")
        #expect(try f.store.read(details.id)?.linkedEvents == ["evt-1", "evt-2"])

        try links.unlink(details.id, fromEvent: "evt-1")
        #expect(try f.store.read(details.id)?.linkedEvents == ["evt-2"])
        try links.unlink(details.id, fromEvent: "evt-2")
        #expect(try f.store.read(details.id)?.linkedEvents == nil)
        #expect(try f.names(in: "Apartment") == [DomFixture.billName])
    }

    @Test func linkingKeepsOtherFields() throws {
        let f = try DomFixture()
        let details = try f.document("Apartment", DomFixture.billName, state: .filed)
        try DocumentLinks(folder: f.folder).link(details.id, toEvent: "evt-1")
        var expected = details
        expected.linkedEvents = ["evt-1"]
        #expect(try f.store.read(details.id) == expected)
    }

    @Test func documentsForAnEvent() throws {
        let f = try DomFixture()
        let linked = try f.document("Apartment", DomFixture.billName, state: .filed)
        let madeFor = try f.document("Car", "2026-10-01 · ADAC · Invoice.pdf", state: .filed, text: "Made-up invoice")
        try f.document("Car", "2026-10-02 · Other · Letter.pdf", state: .filed, text: "Made-up other letter")
        try DocumentLinks(folder: f.folder).link(linked.id, toEvent: "evt-1")
        var made = try #require(try f.store.read(madeFor.id))
        made.calendarEvent = ExternalItem(externalID: "evt-1")
        try f.store.write(made)

        let found = DocumentLinks.documents(forEvent: "evt-1", in: try f.library().items)
        #expect(Set(found.compactMap { $0.details?.id }) == [linked.id, madeFor.id])
        #expect(DocumentLinks.documents(forEvent: "evt-9", in: try f.library().items).isEmpty)
    }

    @Test func documentFromNotesOrURL() {
        let id = DocumentID(hex: String(repeating: "ab", count: 32))!
        let link = DomLink.url(for: id)
        #expect(DocumentLinks.documentID(notes: "Bill.pdf\n\(link.absoluteString)") == id)
        #expect(DocumentLinks.documentID(notes: nil, url: link) == id)
        #expect(DocumentLinks.documentID(notes: "dom://document/not-an-id") == nil)
        #expect(DocumentLinks.documentID(notes: "Buy milk") == nil)
    }

    @Test func onlyNotesWithTheLinkAreDoms() {
        let id = DocumentID(hex: String(repeating: "ab", count: 32))!
        let other = DocumentID(hex: String(repeating: "cd", count: 32))!
        #expect(ToDoWriter.isOwn("Bill.pdf\n\(DomLink.url(for: id).absoluteString)", id: id))
        #expect(!ToDoWriter.isOwn(DomLink.url(for: other).absoluteString, id: id))
        #expect(!ToDoWriter.isOwn(nil, id: id))
    }
}
