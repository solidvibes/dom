@testable import DomCore
import Foundation
import Testing

struct CardEditorTests {
    let now = CardSample.now
    let today = Day(year: 2026, month: 12, day: 2)!
    let renewal = CardSample.letter(2, 2026)

    func filled() -> Card {
        CardFiller.fill(CardSample.card(), with: CardReading(
            letter: renewal, slot: "insurance", values: ["insurer": "Kestrel", "costPerYear": "1212.00 EUR", "noticePeriod": "1 month"]
        ), now: now)
    }

    func text(_ f: DomFixture, _ path: String) throws -> String {
        try String(contentsOf: f.folder.url(of: path), encoding: .utf8)
    }

    @Test func theOwnersTextIsCheckedByFactRules() {
        #expect(CardEditor.check(" 1.212,00 € ", type: .amount, today: today) == .value("1212.00 EUR"))
        #expect(CardEditor.check("2027-12-31", type: .day, today: today) == .value("2027-12-31"))
        #expect(CardEditor.check("3 months", type: .period, today: today) == .value("3 months"))
        #expect(CardEditor.check("two months", type: .period, today: today) == .notValid)
        #expect(CardEditor.check("1900-01-01", type: .day, today: today) == .notValid)
        #expect(CardEditor.check("  ", type: .amount, today: today) == .empty)
        #expect(CardEditor.check(" Space\n14 ", type: nil, today: today) == .value("Space 14"))
        #expect(CardEditor.check(String(repeating: "a", count: 60), type: .text, today: today) == .value(String(repeating: "a", count: 60)))
        #expect(CardEditor.check(String(repeating: "a", count: 61), type: nil, today: today) == .notValid, "Refused, never cut")
    }

    @Test func aTypedValueIsTheOwnersAndDomsGoesToHistory() throws {
        let edited = try CardEditor.setting(["costPerYear": "1250 EUR", "covers": "liability"], slot: "insurance", on: filled(), today: today, now: now)
        let slot = try #require(edited.slot("insurance"))
        #expect(slot.field("costPerYear")?.text == "1250.00 EUR")
        #expect(slot.field("costPerYear")?.origin == .owner)
        #expect(slot.field("covers")?.origin == .owner)
        #expect(slot.field("insurer")?.origin == .letter(renewal), "Untouched values stay Dom's")
        #expect(edited.sources.slots["insurance"]?.history == [.init(letter: renewal, fields: ["costPerYear": "1212.00 EUR"])])

        let later = CardFiller.fill(edited, with: CardReading(letter: CardSample.letter(3, 2027), slot: "insurance", values: ["costPerYear": "1300.00 EUR"]), now: now)
        #expect(later.slot("insurance")?.field("costPerYear")?.text == "1250.00 EUR", "A letter never writes over the owner's value")
        #expect(later.sources.slots["insurance"]?.letterSays["costPerYear"]?.value == "1300.00 EUR")
    }

    @Test func typingAValueDomOnceWroteStillMakesItTheOwners() throws {
        var card = filled()
        card = CardFiller.fill(card, with: CardReading(letter: CardSample.letter(3, 2027), slot: "insurance", values: ["costPerYear": "1300.00 EUR"]), now: now)
        let edited = try CardEditor.setting(["costPerYear": "1212.00 EUR"], slot: "insurance", on: card, today: today, now: now)
        #expect(edited.slot("insurance")?.field("costPerYear")?.origin == .owner)
    }

    @Test func aValueThatDoesntReadIsRefusedAndNothingChanges() throws {
        #expect(throws: CardEditor.NotValid(field: "noticePeriod")) {
            try CardEditor.setting(["noticePeriod": "soon"], slot: "insurance", on: filled(), today: today, now: now)
        }
        #expect(try CardEditor.setting(["insurer": "Kestrel"], slot: "insurance", on: filled(), today: today, now: now) == filled())
    }

    @Test func clearingAValueKeepsItInHistory() throws {
        let edited = try CardEditor.setting(["insurer": ""], slot: "insurance", on: filled(), today: today, now: now)
        #expect(edited.slot("insurance")?.field("insurer")?.origin == .empty)
        #expect(edited.sources.slots["insurance"]?.history.first?.fields == ["insurer": "Kestrel"])
    }

    @Test func aRemovedSectionKeepsItsLinesAndComesBackAsItWas() throws {
        var card = filled()
        card.file = CardFile(text: card.file.text.replacingOccurrences(of: "Notice period: 1 month\n", with: "Notice period: 1 month\nAsk about the discount.\n"))
        let removed = CardEditor.removing(slot: "insurance", from: card, now: now)
        #expect(removed.slot("insurance") == nil)
        #expect(!removed.file.text.contains("Kestrel"))
        #expect(removed.file.text.contains("## TÜV"), "Other sections stay")
        #expect(removed.sources.slots["insurance"]?.removed == now)

        let choices = CardEditor.sectionsToAdd(for: removed)
        let insurance = try #require(choices.first)
        #expect(insurance == .init(id: "insurance", name: "Insurance", isRemoved: true, isStarter: false))
        #expect(!choices.contains { $0.id == "tuv" }, "On the card already")
        #expect(choices.contains { $0.id == "carTax" && $0.isStarter })

        let back = CardEditor.adding(insurance, to: removed, now: now)
        let slot = try #require(back.slot("insurance"))
        #expect(slot.field("insurer")?.origin == .letter(renewal))
        #expect(back.file.text.contains("Notice period: 1 month\nAsk about the discount.\n"))
        #expect(back.sources.slots["insurance"]?.removed == nil)
        #expect(back.sources.slots["insurance"]?.removedLines == nil)
    }

    @Test func aLetterWhileTheSectionWasOffIsFilledWhenItComesBack() throws {
        let removed = CardEditor.removing(slot: "insurance", from: filled(), now: now)
        let newer = CardSample.letter(3, 2027)
        let read = CardFiller.fill(removed, with: CardReading(letter: newer, slot: "insurance", values: ["costPerYear": "1300.00 EUR"]), now: now)
        #expect(read.slot("insurance") == nil, "A letter never adds a removed section back")

        let back = CardEditor.adding(CardEditor.sectionsToAdd(for: read)[0], to: read, now: now)
        #expect(back.slot("insurance")?.field("costPerYear")?.text == "1300.00 EUR")
        #expect(back.slot("insurance")?.field("costPerYear")?.origin == .letter(newer))
        #expect(back.sources.slots["insurance"]?.history == [.init(letter: renewal, fields: ["costPerYear": "1212.00 EUR"])])
    }

    @Test func aRemovedRepeatableSectionIsOfferedOnlyAsRemoved() throws {
        var card = CardSample.card()
        card.file.addSection("Bank account", labels: ["Bank", "IBAN"])
        card.file.setValue("Kestrel Bank", atLine: try #require(card.slot("bank")?.field("bank")?.line))
        let removed = CardEditor.removing(slot: "bank", from: card, now: now)
        let choices = CardEditor.sectionsToAdd(for: removed)
        #expect(choices.filter { $0.id == "bank" } == [.init(id: "bank", name: "Bank account", isRemoved: true, isStarter: false)])
        let back = CardEditor.adding(try #require(choices.first { $0.id == "bank" }), to: removed, now: now)
        #expect(back.slot("bank")?.field("bank")?.text == "Kestrel Bank")
        #expect(CardEditor.sectionsToAdd(for: back).contains { $0.id == "bank" && !$0.isRemoved }, "Once back, another one can be added")
    }

    @Test func aCatalogueSectionIsAddedWithEmptyLines() throws {
        let card = CardEditor.adding(.init(id: "carTax", name: "Car tax", isRemoved: false, isStarter: true), to: CardSample.card(), now: now)
        #expect(card.file.text.hasSuffix("Next due:\n\n## Car tax\nPer year:\n"))
        #expect(card.slot("carTax")?.fields.map(\.label) == ["Per year"])
    }

    @Test func editsGoThroughTheStoreAndUndoOnlyWhileNothingChanged() throws {
        let f = try DomFixture()
        let store = CardStore(folder: f.folder)
        let made = try store.create(kind: .car, title: "VW Golf", inTopFolder: "Car")
        try store.write(CardFiller.fill(made, with: CardReading(letter: renewal, slot: "insurance", values: ["insurer": "Kestrel"]), now: now))
        let editor = CardEditor(folder: f.folder)
        let before = try text(f, made.path)

        let edit = try #require(try editor.removeSection("insurance", of: made.id, now: now))
        #expect(!(try text(f, made.path)).contains("## Insurance"))
        #expect(try editor.undo(edit, now: now))
        #expect(try text(f, made.path) == before)

        let again = try #require(try editor.removeSection("insurance", of: made.id, now: now))
        try editor.setValues(["costPerYear": "148 EUR"], slot: "carTax", of: made.id, today: today, now: now)
        #expect(try editor.undo(again, now: now) == false, "Changed since: Undo writes nothing")
        #expect(!(try text(f, made.path)).contains("## Insurance"))
        #expect(try text(f, made.path).contains("Per year: 148.00 EUR"))
        #expect(throws: CardEditor.NotValid(field: "costPerYear")) {
            try editor.setValues(["costPerYear": "a lot"], slot: "carTax", of: made.id, today: today, now: now)
        }
    }

    @Test func renameChangesTheHeadingAndTheNameButNeverReplaces() throws {
        let f = try DomFixture()
        try f.file("Car", "Golf.md", "My own notes")
        let store = CardStore(folder: f.folder)
        let made = try store.create(kind: .car, title: "VW Golf", inTopFolder: "Car")
        let editor = CardEditor(folder: f.folder)

        let renamed = try #require(try editor.rename(made.id, to: "  Golf "))
        #expect(renamed.path == "Car/Golf (2).md")
        #expect(renamed.title == "Golf")
        #expect(renamed.sources.file == renamed.path)
        #expect(try text(f, "Car/Golf.md") == "My own notes")
        #expect(try editor.rename(made.id, to: "   ") == nil)
    }

    @Test func statusMarksACardSoldAndCurrentAgain() throws {
        let f = try DomFixture()
        let made = try CardStore(folder: f.folder).create(kind: .car, title: "VW Golf", inTopFolder: "Car")
        let editor = CardEditor(folder: f.folder)

        let sold = try #require(try editor.setStatus(.past(CardKind.car.pastWord, Day(year: 2026, month: 6, day: 30)), of: made.id))
        #expect(sold.status == .past("sold", Day(year: 2026, month: 6, day: 30)))
        #expect(try text(f, made.path).contains("Status: sold 2026-06-30\n"))
        #expect(try editor.setStatus(.current, of: made.id)?.status == .current)
    }

    @Test func useHistoryAndUseLetterValueAreUndoable() throws {
        let f = try DomFixture()
        let store = CardStore(folder: f.folder)
        let made = try store.create(kind: .car, title: "VW Golf", inTopFolder: "Car")
        var card = CardFiller.fill(made, with: CardReading(letter: CardSample.letter(1, 2025), slot: "insurance", values: ["costPerYear": "1164.00 EUR"]), now: now)
        card = CardFiller.fill(card, with: CardReading(letter: renewal, slot: "insurance", values: ["costPerYear": "1212.00 EUR"]), now: now)
        try store.write(card)
        let editor = CardEditor(folder: f.folder)

        let entry = try #require(card.sources.slots["insurance"]?.history.first)
        let used = try #require(try editor.useHistory(entry, slot: "insurance", of: made.id, now: now + 0.25))
        #expect(try store.read(made.path)?.slot("insurance")?.field("costPerYear")?.text == "1164.00 EUR")
        #expect(try editor.undo(used, now: now))
        #expect(try store.read(made.path)?.slot("insurance")?.field("costPerYear")?.text == "1212.00 EUR")

        try editor.setValues(["costPerYear": "1250 EUR"], slot: "insurance", of: made.id, today: today, now: now)
        try store.update(made.id) {
            CardFiller.fill($0, with: CardReading(letter: CardSample.letter(3, 2027), slot: "insurance", values: ["costPerYear": "1300.00 EUR"]), now: now)
        }
        let useIt = try #require(try editor.useLetterValue(slot: "insurance", field: "costPerYear", of: made.id, now: now))
        #expect(try store.read(made.path)?.slot("insurance")?.field("costPerYear")?.text == "1300.00 EUR")
        #expect(try editor.undo(useIt, now: now))
        #expect(try store.read(made.path)?.slot("insurance")?.field("costPerYear")?.origin == .owner)
    }
}
