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
}
