@testable import DomCore
import Foundation
import Testing

struct SearchIndexTests {
    private func writeText(_ text: String, for id: DocumentID, in f: DomFixture) throws {
        try FileManager.default.createDirectory(at: f.folder.textFolder, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: f.folder.textURL(for: id))
    }

    private func index(_ f: DomFixture) throws -> SearchIndex {
        var index = SearchIndex()
        index.update(try f.library())
        return index
    }

    @Test func findsByNameDetailsAndText() throws {
        let f = try DomFixture()
        let bill = try f.document("Apartment", DomFixture.billName, state: .filed)
        try writeText("Kundennummer 4711\nPlease pay the amount by 15 November to IBAN DE00 0000.", for: bill.id, in: f)
        try f.file("Car", "My own notes.pdf", "The owner's own made-up notes")
        let index = try index(f)

        #expect(index.search("october").map(\.match) == [.name])
        #expect(index.search("electricity").first?.match == .name)
        #expect(index.search("lichtwerke").first?.match == .name)
        #expect(index.search("Kundennummer").map(\.match) == [.text("Kundennummer 4711 Please pay the amount by 15 Novemb…")])
        #expect(index.search("own notes").map(\.item.fileName) == ["My own notes.pdf"])
        #expect(index.search("nothing like this").isEmpty)
        #expect(index.search("   ").isEmpty)
    }

    @Test func reportsTheDetailWhereTheFirstWordIs() throws {
        let f = try DomFixture()
        var details = try f.document("Inbox", "Scan 1.pdf")
        details.senderFull = "Lichtwerke Europe Sales GmbH"
        details.paperCopy = PaperCopy(status: .kept, place: "Blue binder")
        try f.store.write(details)
        let index = try index(f)

        #expect(index.search("europe").map(\.match) == [.detail(.senderFull, "Lichtwerke Europe Sales GmbH")])
        #expect(index.search("binder").map(\.match) == [.detail(.paperCopyPlace, "Blue binder")])
        #expect(index.search("Electricity October").map(\.match) == [.detail(.type, "Electricity bill")])
    }

    @Test func findsWordsInTheSummary() throws {
        let f = try DomFixture()
        var details = try f.document("Inbox", "Scan 1.pdf")
        details.summary = "Annual register fee for the company's accounts."
        try f.store.write(details)

        #expect(try index(f).search("register").map(\.match) == [.detail(.summary, "Annual register fee for the company's accounts.")])
    }

    @Test func findsByLabel() throws {
        let f = try DomFixture()
        var details = try f.document("Work", "Scan 1.pdf", state: .filed)
        details.labels = ["Payroll", "Norvik GmbH"]
        try f.store.write(details)
        let index = try index(f)

        #expect(index.search("payroll").map(\.match) == [.detail(.label, "Payroll")])
        #expect(index.search("norvik").map(\.match) == [.detail(.label, "Norvik GmbH")])
    }

    @Test func everyWordMustMatchAndCaseAndAccentsDontMatter() throws {
        let f = try DomFixture()
        var details = try f.document("Health", "2026-09-01 · Praxis · Invoice.pdf", state: .filed, text: "Made-up invoice")
        details.sender = "Zahnärztin Müller"
        try f.store.write(details)
        let index = try index(f)

        #expect(index.search("MULLER zahnarztin").count == 1)
        #expect(index.search("muller dentist").isEmpty)
    }

    @Test func nameMatchesComeFirstThenNewest() throws {
        let f = try DomFixture()
        var old = try f.document("Bank & Tax", "2025-03-01 · Finanzamt · Notice.pdf", state: .filed, text: "Made-up notice 2025")
        old.documentDate = Day(year: 2025, month: 3, day: 1)
        try f.store.write(old)
        var new = try f.document("Bank & Tax", "2026-03-01 · Finanzamt · Notice.pdf", state: .filed, text: "Made-up notice 2026")
        new.documentDate = Day(year: 2026, month: 3, day: 1)
        try f.store.write(new)
        var inText = try f.document("Other", "2026-05-01 · Bank · Letter.pdf", state: .filed, text: "Made-up bank letter")
        inText.sender = "Bank"
        inText.type = "Letter"
        try f.store.write(inText)
        try writeText("A copy goes to the Finanzamt.", for: inText.id, in: f)
        let index = try index(f)

        #expect(index.search("finanzamt").map(\.item.fileName) == [
            "2026-03-01 · Finanzamt · Notice.pdf", "2025-03-01 · Finanzamt · Notice.pdf", "2026-05-01 · Bank · Letter.pdf",
        ])
    }

    @Test func updateReadsChangedTextOnly() throws {
        let f = try DomFixture()
        let bill = try f.document("Apartment", DomFixture.billName, state: .filed)
        var index = SearchIndex()
        index.update(try f.library())
        #expect(index.search("Kundennummer").isEmpty)

        try writeText("Kundennummer 4711", for: bill.id, in: f)
        index.update(try f.library())
        #expect(index.search("Kundennummer").count == 1)
    }

    @Test func snippetCutsLongTextOnOneLine() {
        let text = String(repeating: "a ", count: 50) + "needle\n\nin  the " + String(repeating: "b ", count: 50)
        let range = text.range(of: "needle")!
        let snippet = SearchIndex.snippet(text, around: range)
        #expect(snippet.hasPrefix("…"))
        #expect(snippet.hasSuffix("…"))
        #expect(snippet.contains("needle in the"))
    }

    private func letter(_ folder: String, _ name: String, sender: String, _ day: Int, in f: DomFixture) throws {
        try f.makeFolder(folder)
        var details = try f.document(folder, name, state: .filed, text: "Made-up letter \(name)")
        details.sender = sender
        details.documentDate = Day(year: 2026, month: 11, day: day)
        try f.store.write(details)
    }

    @Test func aTopicTokenFindsItInEveryAreaAtTopicDepthOnly() throws {
        let f = try DomFixture()
        try letter("Car/Insurance", "A.pdf", sender: "Kestrel", 2, in: f)
        try letter("Car/Insurance/Old", "B.pdf", sender: "Kestrel", 1, in: f)
        try letter("Apartment/Insurance", "C.pdf", sender: "Heimschutz", 3, in: f)
        try letter("Car/Kestrel/Insurance", "D.pdf", sender: "Kestrel", 4, in: f)
        try letter("Work/Insurance", "E.pdf", sender: "Kestrel", 5, in: f)
        try letter("Work/Norvik GmbH/Payroll", "F.pdf", sender: "Norvik", 6, in: f)
        try letter("Work/Payroll", "G.pdf", sender: "Norvik", 7, in: f)
        let index = try index(f)

        let insurance = index.search("", token: .topic("insurance"))
        #expect(insurance.map(\.item.fileName) == ["C.pdf", "A.pdf", "B.pdf"])
        #expect(insurance.allSatisfy { $0.match == .scope })
        #expect(index.search("", token: .topic("Payroll")).map(\.item.fileName) == ["F.pdf"])
    }

    @Test func aSenderTokenIgnoresCaseAndWordsNarrowInsideAToken() throws {
        let f = try DomFixture()
        try letter("Car/Insurance", "Policy one.pdf", sender: "Kestrel", 2, in: f)
        try letter("Apartment/Insurance", "Policy two.pdf", sender: "kestrel", 3, in: f)
        try letter("Apartment/Insurance", "Other.pdf", sender: "Heimschutz", 4, in: f)
        let index = try index(f)

        #expect(index.search("", token: .sender("KESTREL")).map(\.item.fileName) == ["Policy two.pdf", "Policy one.pdf"])
        #expect(index.search("two", token: .sender("Kestrel")).map(\.item.fileName) == ["Policy two.pdf"])
        #expect(index.search("other", token: .topic("Insurance"), topics: .starter).map(\.item.fileName) == ["Other.pdf"])
        #expect(index.search("other", token: .sender("Kestrel")).isEmpty)
        #expect(index.search("").isEmpty)
    }

    @Test func aMeTokenFindsTheLettersBehindItsEntries() throws {
        let f = try DomFixture()
        try f.makeFolder("Other")
        let details = try f.document("Other", "Registration.pdf", state: .filed, text: "Made-up registration")
        _ = try f.document("Other", "Unrelated.pdf", state: .filed, text: "Made-up other")
        let typed = ProfileTests.other.file.text.replacingOccurrences(of: "Number: L01X00T47\n", with: "Number:\n")
        var card = CardSample.card(typed, path: ProfileTests.other.path)
        let letter = CardLetter(id: details.id, day: Day(year: 2026, month: 11, day: 9)!, added: CardSample.now)
        card = CardFiller.fill(card, with: CardReading(letter: letter, slot: "idCard", values: ["number": "L01X00T00"]), now: CardSample.now)
        let profile = Profile(cards: [card], today: ProfileTests.today)
        let index = try index(f)

        #expect(index.search("", token: .me(.idPaper), profile: profile).map(\.item.fileName) == ["Registration.pdf"])
        #expect(index.search("", token: .me(.car), profile: profile).isEmpty)
        #expect(index.search("registration", token: .me(.idPaper), profile: profile).count == 1)
        #expect(index.search("unrelated", token: .me(.idPaper), profile: profile).isEmpty)
    }
}
