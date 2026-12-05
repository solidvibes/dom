@testable import DomCore
import Foundation
import Testing

struct SearchSuggestionsTests {
    private func letter(_ folder: String, _ name: String, sender: String, in f: DomFixture) throws {
        try f.makeFolder(folder)
        var details = try f.document(folder, name, state: .filed, text: "Made-up letter \(name)")
        details.sender = sender
        try f.store.write(details)
    }

    private func suggest(_ query: String, _ f: DomFixture) throws -> [SearchSuggestion] {
        SearchSuggestions.suggest(query: query, library: try f.library(), topics: .starter)
    }

    private func fixture() throws -> DomFixture {
        let f = try DomFixture()
        try letter("Car/Insurance", "A.pdf", sender: "Kestrel", in: f)
        try letter("Car/Insurance", "B.pdf", sender: "Kestrel", in: f)
        try letter("Apartment/Insurance", "C.pdf", sender: "Heimschutz", in: f)
        try letter("Work/Norvik GmbH", "D.pdf", sender: "Norvik GmbH", in: f)
        return f
    }

    @Test func aTopicWithItsAreasAndCount() throws {
        let f = try fixture()
        let topic = try #require(try suggest("Ins", f).first)
        #expect(topic.kind == .topic)
        #expect(topic.title == "Insurance")
        #expect(topic.areas == ["Apartment", "Car"])
        #expect(topic.count == 3)
        #expect(topic.action == .token(.topic("Insurance")))
    }

    @Test func theLastTypedWordDecides() throws {
        let f = try fixture()
        #expect(try suggest("car ins", f).first?.title == "Insurance")
        #expect(try suggest("insurance car", f).filter { $0.kind == .topic }.isEmpty)
        #expect(try suggest("   ", f).isEmpty)
    }

    @Test func aSynonymLeadsToTheTopic() throws {
        let f = try fixture()
        #expect(try suggest("Versicherung", f).first?.title == "Insurance")
        #expect(try suggest("police", f).first?.title == "Insurance")
        #expect(try suggest("versicherung", f).first?.title == "Insurance")
    }

    @Test func aFolderOpensAndATopicFolderIsNotOne() throws {
        let f = try fixture()
        let folder = try #require(try suggest("Norvik", f).first { $0.kind == .folder })
        #expect(folder.title == "Work/Norvik GmbH")
        #expect(folder.action == .folder("Work/Norvik GmbH"))
        #expect(try suggest("Insurance", f).filter { $0.kind == .folder }.isEmpty)
        #expect(try suggest("Car", f).contains { $0.kind == .folder && $0.title == "Car" })
    }

    @Test func aSenderBecomesATokenWithItsCount() throws {
        let f = try fixture()
        let sender = try #require(try suggest("kest", f).first { $0.kind == .sender })
        #expect(sender.title == "Kestrel")
        #expect(sender.count == 2)
        #expect(sender.action == .token(.sender("Kestrel")))
    }

    @Test func aLabelOpensItsScreen() throws {
        let f = try fixture()
        var details = try f.document("Car/Insurance", "L.pdf", state: .filed, text: "Made-up letter L")
        details.labels = ["Payroll", "Payroll"]
        try f.store.write(details)
        let label = try #require(try suggest("pay", f).first { $0.kind == .label })
        #expect(label.title == "Payroll")
        #expect(label.count == 2)
        #expect(label.action == .label("Payroll"))
    }

    @Test func aTopicWithoutLettersIsHidden() throws {
        let f = try DomFixture()
        try f.makeFolder("Car/Insurance")
        try f.makeFolder("Apartment/Rent")
        try letter("Apartment/Rent", "R.pdf", sender: "Meier", in: f)
        #expect(try suggest("Ins", f).filter { $0.kind == .topic }.isEmpty)
        #expect(try suggest("Rent", f).first?.title == "Rent")
    }

    @Test func noSuggestionsForTypes() throws {
        let f = try fixture()
        #expect(try suggest("Electricity bill", f).filter { $0.title == "Electricity bill" }.isEmpty)
    }

    @Test func atMostThreePerKindAndEightInOrder() throws {
        let f = try DomFixture()
        for (index, name) in ["Alpha", "Alder", "Alto", "Alma"].enumerated() {
            try letter("Car/Insurance", "S\(index).pdf", sender: name, in: f)
            try f.makeFolder("Health/\(name) Clinic")
            try letter("Health/\(name) Clinic", "H\(index).pdf", sender: name, in: f)
        }
        let all = try suggest("al", f)
        #expect(all.count == 6)
        #expect(all.map(\.kind) == [.folder, .folder, .folder, .sender, .sender, .sender])
        #expect(all.prefix(3).map(\.title) == ["Health/Alder Clinic", "Health/Alma Clinic", "Health/Alpha Clinic"])
    }

    @Test func anExactNameComesFirstThenTheMostLetters() throws {
        let f = try DomFixture()
        try letter("Car/Insurance", "A.pdf", sender: "Rentex", in: f)
        try letter("Car/Insurance", "B.pdf", sender: "Rentex", in: f)
        try letter("Car/Insurance", "C.pdf", sender: "Rent", in: f)
        try letter("Car/Insurance", "D.pdf", sender: "Rents", in: f)
        #expect(try suggest("rent", f).map(\.title) == ["Rent", "Rentex", "Rents"])
    }

    @Test func aTokenHasLettersOnlyWhileSomethingMatches() throws {
        let f = try fixture()
        let library = try f.library()
        #expect(SearchSuggestions.hasLetters(.topic("insurance"), library: library, topics: .starter))
        #expect(SearchSuggestions.hasLetters(.sender("Heimschutz"), library: library, topics: .starter))
        #expect(!SearchSuggestions.hasLetters(.topic("Pension"), library: library, topics: .starter))
        #expect(!SearchSuggestions.hasLetters(.sender("Nobody"), library: library, topics: .starter))
    }

    private func meSuggest(_ query: String) throws -> [SearchSuggestion] {
        let f = try fixture()
        let profile = Profile(cards: ProfileTests.cards, today: ProfileTests.today)
        return SearchSuggestions.suggest(query: query, library: try f.library(), topics: .starter, profile: profile)
    }

    @Test func idAndItsGermanAndEnglishWordsSuggestIDPapers() throws {
        for word in ["ID", "Ausweis", "passport", "Personalausweis", "Führerschein"] {
            let first = try #require(try meSuggest(word).first, "\(word)")
            #expect(first.kind == .me)
            #expect(first.title == "ID papers")
            #expect(first.action == .token(.me(.idPaper)))
        }
        #expect(try meSuggest("ID").first?.count == 3)
    }

    @Test func meGroupsComeFirstAndMatchTheWholeQuery() throws {
        let found = try meSuggest("Versicherung")
        #expect(found.first?.kind == .me)
        #expect(found.first?.title == "Insurance")
        #expect(found.contains { $0.kind == .topic && $0.title == "Insurance" })
        #expect(try meSuggest("car ins").allSatisfy { $0.kind != .me })
        #expect(try meSuggest("Auto").first?.title == "Cars")
        #expect(try meSuggest("Meldebescheinigung").first?.title == "Where you live")
    }

    @Test func noProfileNoMeSuggestions() throws {
        #expect(try suggest("ID", try fixture()).allSatisfy { $0.kind != .me })
    }

    @Test func aMeTokenStillStandsWhileItsGroupHasEntries() throws {
        let f = try fixture()
        let profile = Profile(cards: ProfileTests.cards, today: ProfileTests.today)
        let library = try f.library()
        #expect(SearchSuggestions.hasLetters(.me(.car), library: library, topics: .starter, profile: profile))
        #expect(!SearchSuggestions.hasLetters(.me(.car), library: library, topics: .starter, profile: nil))
    }
}
