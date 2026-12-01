import DomCore
import Foundation
import Testing

struct DomLinkTests {
    let id = DocumentID(hex: String(repeating: "ab", count: 32))!

    @Test func roundTrip() {
        let url = DomLink.url(for: id)
        #expect(url.absoluteString == "dom://document/\(id.hex)")
        #expect(DomLink.id(from: url) == id)
    }

    @Test func rejectsOtherLinks() {
        #expect(DomLink.id(from: URL(string: "https://document/\(id.hex)")!) == nil)
        #expect(DomLink.id(from: URL(string: "dom://folder/\(id.hex)")!) == nil)
        #expect(DomLink.id(from: URL(string: "dom://document/123")!) == nil)
    }

    @Test func findsInNotes() {
        #expect(DomLink.notes("2026-10-28 · Lichtwerke · Bill.pdf\ndom://document/\(id.hex)", contain: id))
        #expect(!DomLink.notes("Pay the bill", contain: id))
    }

    @Test func aDeadlineNoteNeverMatchesTheLettersLink() {
        let notes = "Policy.pdf\n\(DomLink.deadlineURL(for: id).absoluteString)"
        #expect(DomLink.deadlineURL(for: id).absoluteString == "dom://deadline/\(id.hex)")
        #expect(!DomLink.notes(notes, contain: id))
        #expect(DomLink.deadlineNotes(notes, contain: id))
        #expect(DomLink.isDeadline(notes: notes))
        #expect(!DomLink.deadlineNotes("Policy.pdf\n\(DomLink.url(for: id).absoluteString)", contain: id))
        #expect(!DomLink.isDeadline(notes: "Policy.pdf\n\(DomLink.url(for: id).absoluteString)"))
        #expect(DomLink.id(from: DomLink.deadlineURL(for: id)) == nil)
    }
}
