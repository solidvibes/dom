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
        #expect(DomLink.notes(notes, containLink: DomLink.deadlineURL(for: id)))
        #expect(DomLink.isDeadline(notes: notes))
        #expect(!DomLink.notes("Policy.pdf\n\(DomLink.url(for: id).absoluteString)", containLink: DomLink.deadlineURL(for: id)))
        #expect(!DomLink.isDeadline(notes: "Policy.pdf\n\(DomLink.url(for: id).absoluteString)"))
        #expect(DomLink.id(from: DomLink.deadlineURL(for: id)) == nil)
    }

    @Test func aCardLinkRoundTripsItsSlot() {
        let card = CardID(hex: "5f2c9e1a7b3d4e60")!
        let url = DomLink.cardURL(for: card, slot: "own·parking")
        #expect(url.absoluteString == "dom://card/5f2c9e1a7b3d4e60/own%C2%B7parking")
        #expect(DomLink.card(from: url)?.id == card)
        #expect(DomLink.card(from: url)?.slot == "own·parking")
        #expect(DomLink.card(from: URL(string: "dom://card/5f2c9e1a7b3d4e60")!)?.slot == nil)
        #expect(DomLink.card(from: URL(string: "dom://card/xyz/bank")!) == nil)
        #expect(DomLink.card(from: DomLink.url(for: id)) == nil)
        #expect(DomLink.isDeadline(notes: "VW Golf\n\(url.absoluteString)"))
        #expect(DomLink.card(inNotes: "VW Golf · K-AB 1234\n\(url.absoluteString)")?.slot == "own·parking")
        #expect(DomLink.card(inNotes: "Policy.pdf\n\(DomLink.url(for: id).absoluteString)") == nil)
    }

    @Test func aCardDeadlineIsOwnedByItsCardOnly() {
        let card = CardID(hex: "5f2c9e1a7b3d4e60")!
        let other = CardID(hex: "0123456789abcdef")!
        let bank = DomLink.cardURL(for: card, slot: "bank")
        let notes = "VW Golf\n\(DomLink.cardURL(for: card, slot: "bank·de89").absoluteString)"
        #expect(!DomLink.notes(notes, containLink: bank))
        #expect(DomLink.notes("VW Golf\n\(bank.absoluteString)", containLink: bank))
        #expect(DomLink.ownsDeadline(notes: notes, link: bank))
        #expect(!DomLink.ownsDeadline(notes: notes, link: DomLink.cardURL(for: other, slot: "bank")))
        #expect(!DomLink.ownsDeadline(notes: "Policy.pdf\n\(DomLink.deadlineURL(for: id).absoluteString)", link: bank))
        #expect(!DomLink.ownsDeadline(notes: nil, link: bank))
    }
}
