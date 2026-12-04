@testable import DomCore
import Foundation
import Testing

/// A Dom folder with an old `Car/Kestrel` folder and made-up filed letters in it, plus Dom Sorter's guesses.
final class TidyFixture {
    let f: DomFixture
    let list = TidyGuesses.listHash(TopicList.starter.topics["Car"]!)
    var guesses = TidyGuesses()

    init() throws {
        f = try DomFixture()
        try f.makeFolder("Car/Kestrel")
    }

    /// A filed letter in `folder` with a guess for it (no guess when `topic` is `.none`).
    @discardableResult
    func letter(
        _ name: String, in folder: String = "Car/Kestrel", topic: String?? = "Insurance", guessedFolder: String? = nil,
        labels: [String]? = nil, state: DocumentState = .filed
    ) throws -> DocumentDetails {
        var details = try f.document(folder, name, state: state, text: "Made-up letter \(name)", suggested: folder)
        if let labels {
            details.labels = labels
            try f.store.write(details)
        }
        if case .some(let topic) = topic {
            guesses[details.id] = TidyGuess(folder: guessedFolder ?? folder, topic: topic, list: list)
        }
        return details
    }

    /// A made-up company with a topic, and the owner's To rule for it.
    static let company = "Muster Atelier"

    func addCompany() throws -> SortingRule {
        try f.makeFolder(Self.company)
        try TopicStore(folder: f.folder).addTopic("Tax", to: Self.company)
        let rule = SortingRule(kind: .to, name: Self.company, folder: FolderPath(path: Self.company)!)
        try RuleStore(folder: f.folder).add(rule)
        return rule
    }

    /// A filed letter addressed to the company (in its details, or only in the guess), with a rule guess.
    @discardableResult
    func companyLetter(
        _ name: String, in folder: String = "Bank & Tax/Tax", addressee: String? = "Muster Atelier GmbH",
        guessedAddressee: String? = nil, to: String? = "Muster Atelier/Tax", guessedFolder: String? = nil
    ) throws -> DocumentDetails {
        try f.makeFolder(folder)
        var details = try f.document(folder, name, state: .filed, text: "Made-up letter \(name)", suggested: folder)
        details.addressee = addressee
        try f.store.write(details)
        guesses[rule: details.id] = RuleGuess(
            folder: guessedFolder ?? folder, rules: RuleStore(folder: f.folder).read().fingerprint, list: "", addressee: guessedAddressee, to: to
        )
        return details
    }

    /// The made-up flat with its home contents insurance from a made-up insurer.
    @discardableResult
    func flat(number: String = "40-112-993") throws -> Card {
        let cards = CardStore(folder: f.folder)
        var card = try cards.create(kind: .home, title: "Flat Lindenstraße", inTopFolder: "Apartment")
        card.file.setValue("Heimschutz", atLine: try #require(card.slot("homeContents")?.field("insurer")).line)
        card.file.setValue(number, atLine: try #require(card.slot("homeContents")?.field("policyNumber")).line)
        return try cards.write(card)
    }

    var numbers: String {
        CardNumbers(cards: CardStore(folder: f.folder).cards(), letters: []).fingerprint
    }

    /// A filed letter whose number belongs to `card`'s home contents insurance, with a number guess for it.
    @discardableResult
    func numberLetter(
        _ name: String, card: Card, in folder: String = "Bank & Tax/Insurance", to: String = "Apartment/Insurance",
        guessedFolder: String? = nil, ignored: Bool? = nil
    ) throws -> DocumentDetails {
        try f.makeFolder(folder)
        var details = try f.document(folder, name, state: .filed, text: "Made-up letter \(name)", suggested: folder)
        details.accountNumber = AccountNumber(
            shown: "40-112-993", field: "policyNumber", card: ignored == true ? nil : card.id,
            slot: ignored == true ? nil : "homeContents", ignored: ignored
        )
        try f.store.write(details)
        guesses[number: details.id] = NumberGuess(
            folder: guessedFolder ?? folder, to: to, card: card.id, slot: "homeContents", numbers: numbers
        )
        return details
    }

    func writeGuesses() throws {
        try guesses.write(in: f.folder)
    }

    func suggestions() throws -> [TidySuggestion] {
        try writeGuesses()
        return TidyPlan.suggestions(
            library: try f.library(), topics: TopicStore(folder: f.folder).read(), rules: RuleStore(folder: f.folder).read(),
            cards: CardStore(folder: f.folder).cards(), guesses: TidyGuesses.read(in: f.folder)
        )
    }
}

struct TidyPlanTests {
    @Test func lettersAreGroupedByOldFolderAndTopic() throws {
        let t = try TidyFixture()
        let a = try t.letter("A.pdf")
        let b = try t.letter("B.pdf")
        try t.f.makeFolder("Car/ADAC")
        let c = try t.letter("C.pdf", in: "Car/ADAC", topic: "Repairs & Service")

        let suggestions = try t.suggestions()
        #expect(suggestions.count == 2)
        #expect(suggestions[0].from.path == "Car/Kestrel")
        #expect(suggestions[0].to.path == "Car/Insurance")
        #expect(Set(suggestions[0].ids) == [a.id, b.id])
        #expect(suggestions[0].isNew)
        #expect(suggestions[0].label == "Kestrel")
        #expect(suggestions[1].from.path == "Car/ADAC")
        #expect(suggestions[1].to.path == "Car/Repairs & Service")
        #expect(suggestions[1].ids == [c.id])
    }

    @Test func aFolderSplitOverTwoTopicsGivesTwoSuggestions() throws {
        let t = try TidyFixture()
        try t.letter("A.pdf")
        try t.letter("B.pdf", topic: "Fines")
        let suggestions = try t.suggestions()
        #expect(Set(suggestions.map(\.to.path)) == ["Car/Insurance", "Car/Fines"])
        #expect(Set(suggestions.map(\.from.path)) == ["Car/Kestrel"])
    }

    @Test func staleGuessesAreIgnored() throws {
        let t = try TidyFixture()
        try t.letter("A.pdf", guessedFolder: "Car/ADAC")
        try t.letter("B.pdf", topic: "Parking")
        try t.letter("C.pdf", topic: .some(nil))
        try t.letter("D.pdf", topic: .none)
        #expect(try t.suggestions().isEmpty)
    }

    @Test func anExistingTargetIsNotNewAndKeepsItsDiskSpelling() throws {
        let t = try TidyFixture()
        try t.f.makeFolder("Car/insurance")
        try t.letter("A.pdf")
        let suggestion = try #require(try t.suggestions().first)
        #expect(suggestion.to.path == "Car/insurance")
        #expect(!suggestion.isNew)
    }

    @Test func ownFilesAndLettersNotFiledAreLeftOut() throws {
        let t = try TidyFixture()
        try t.f.file("Car/Kestrel", "My own notes.pdf")
        try t.letter("A.pdf", state: .ready)
        try t.letter("B.pdf", state: .needsLook)
        #expect(try t.suggestions().isEmpty)
    }

    @Test func aLetterWhoseFileSitsElsewhereIsLeftOut() throws {
        let t = try TidyFixture()
        let a = try t.letter("A.pdf")
        try FileManager.default.moveItem(at: t.f.url("Car/Kestrel", "A.pdf"), to: t.f.url("Car", "A.pdf"))
        #expect(try t.f.store.read(a.id)?.folder == "Car/Kestrel")
        #expect(try t.suggestions().isEmpty)
    }

    @Test func missingTidyFileGivesNoSuggestions() throws {
        let t = try TidyFixture()
        try t.letter("A.pdf")
        let plan = TidyPlan.suggestions(
            library: try t.f.library(), topics: .starter, rules: SortingRules(), cards: [], guesses: TidyGuesses.read(in: t.f.folder)
        )
        #expect(plan.isEmpty)
    }

    @Test func aTargetThatIsTheOldFolderGivesNoCard() throws {
        let t = try TidyFixture()
        try t.f.makeFolder("Car/Insurance/Kestrel")
        try t.letter("A.pdf", in: "Car/Insurance/Kestrel")
        try t.f.makeFolder("Car/fines")
        try t.letter("B.pdf", in: "Car/fines", topic: "Fines")
        let suggestions = try t.suggestions()
        #expect(suggestions.map(\.from.path) == ["Car/Insurance/Kestrel"], "Car/fines is the topic Fines on disk: not old")
        #expect(suggestions.first?.to.path == "Car/Insurance")
    }

    @Test func aFolderThatJoinedTheListIsNoLongerOld() throws {
        let t = try TidyFixture()
        try t.letter("A.pdf")
        try TopicStore(folder: t.f.folder).add(FolderPath(path: "Car/Kestrel")!)
        #expect(try t.suggestions().isEmpty)
    }

    @Test func workLettersGoToTheirEmployersTopic() throws {
        let t = try TidyFixture()
        try t.f.makeFolder("Work/Norvik GmbH/Misc")
        try t.letter("A.pdf", in: "Work/Norvik GmbH/Misc", topic: "Payroll")
        let suggestion = try #require(try t.suggestions().first)
        #expect(suggestion.to.path == "Work/Norvik GmbH/Payroll")
        #expect(suggestion.label == "Misc")
    }

    // MARK: To rules

    @Test func aToRuleCardOffersLettersAddressedToTheCompany() throws {
        let t = try TidyFixture()
        _ = try t.addCompany()
        let a = try t.companyLetter("A.pdf")
        let b = try t.companyLetter("B.pdf", addressee: nil, guessedAddressee: "Muster Atelier")
        let suggestion = try #require(try t.suggestions().first)
        #expect(suggestion.from.path == "Bank & Tax/Tax")
        #expect(suggestion.to.path == "Muster Atelier/Tax")
        #expect(Set(suggestion.ids) == [a.id, b.id])
        #expect(suggestion.reason == .toRule(name: "Muster Atelier"))
        #expect(suggestion.label == nil)
        #expect(suggestion.isNew)
    }

    @Test func aRuleCardNeedsItsRuleToStillComeFirst() throws {
        let t = try TidyFixture()
        let rule = try t.addCompany()
        try t.companyLetter("A.pdf")
        #expect(try t.suggestions().count == 1)

        let rules = RuleStore(folder: t.f.folder)
        let first = SortingRule(kind: .from, name: "Lichtwerke", folder: FolderPath(path: "Apartment")!)
        try rules.add(first)
        try rules.move(fromOffsets: IndexSet(integer: 1), toOffset: 0)
        #expect(try t.suggestions().isEmpty, "A From rule that fits comes first")

        try rules.remove(id: first.id)
        try rules.remove(id: rule.id)
        #expect(try t.suggestions().isEmpty, "The rule is gone")
    }

    @Test func aRuleCardIsDroppedWhenItsTopFolderOrTargetChanges() throws {
        let t = try TidyFixture()
        _ = try t.addCompany()
        try t.companyLetter("A.pdf", to: "Car/Insurance")
        try t.companyLetter("B.pdf", guessedFolder: "Health")
        try t.companyLetter("C.pdf", to: nil)
        try t.companyLetter("D.pdf", addressee: nil)
        try t.companyLetter("E.pdf", in: "Muster Atelier", to: "Muster Atelier/Tax")
        #expect(try t.suggestions().isEmpty)

        try t.companyLetter("F.pdf")
        #expect(try t.suggestions().count == 1)
        try FileManager.default.removeItem(at: t.f.folder.root.appending(path: TidyFixture.company))
        #expect(try t.suggestions().isEmpty, "A rule whose top folder is gone is skipped")
    }

    @Test func aLetterWithARuleCardGetsNoOldFolderCard() throws {
        let t = try TidyFixture()
        _ = try t.addCompany()
        let details = try t.companyLetter("A.pdf", in: "Car/Kestrel")
        t.guesses[details.id] = TidyGuess(folder: "Car/Kestrel", topic: "Insurance", list: t.list)
        let suggestions = try t.suggestions()
        #expect(suggestions.count == 1)
        #expect(suggestions.first?.reason == .toRule(name: "Muster Atelier"))
    }

    @Test func aLetterAlreadyWhereARulePutsItGetsNoOldFolderCard() throws {
        let t = try TidyFixture()
        try t.letter("A.pdf")
        #expect(try t.suggestions().count == 1)
        try RuleStore(folder: t.f.folder).add(SortingRule(kind: .from, name: "Lichtwerke", folder: FolderPath(path: "Car/Kestrel")!))
        #expect(try t.suggestions().isEmpty)
    }

    // MARK: Numbers

    @Test func aNumberGuessGivesANumberCardWithoutALabel() throws {
        let t = try TidyFixture()
        let flat = try t.flat()
        let a = try t.numberLetter("A.pdf", card: flat)
        let b = try t.numberLetter("B.pdf", card: flat)
        let suggestions = try t.suggestions()
        #expect(suggestions.count == 1)
        let card = try #require(suggestions.first)
        #expect(card.from.path == "Bank & Tax/Insurance")
        #expect(card.to.path == "Apartment/Insurance")
        #expect(Set(card.ids) == [a.id, b.id])
        #expect(card.reason == .number(card: flat.id, slot: "homeContents", section: "Home contents insurance", thing: "Flat Lindenstraße"))
        #expect(card.label == nil)
    }

    @Test func numberCardsComeFirstAndALetterIsOnOneCard() throws {
        let t = try TidyFixture()
        try t.letter("A.pdf")
        try t.letter("B.pdf")
        let flat = try t.flat()
        let c = try t.numberLetter("C.pdf", card: flat, in: "Car/Kestrel")
        t.guesses[c.id] = TidyGuess(folder: "Car/Kestrel", topic: "Insurance", list: t.list)
        let suggestions = try t.suggestions()
        #expect(suggestions.count == 2)
        #expect(suggestions[0].ids == [c.id])
        #expect(suggestions[0].to.path == "Apartment/Insurance")
        #expect(suggestions[1].ids.count == 2)
        #expect(!suggestions[1].ids.contains(c.id))
    }

    @Test func aStaleNumberGuessGivesNoCard() throws {
        let t = try TidyFixture()
        let flat = try t.flat()
        try t.numberLetter("A.pdf", card: flat, guessedFolder: "Health")
        try t.numberLetter("B.pdf", card: flat, to: "Apartment")
        try t.numberLetter("C.pdf", card: flat, ignored: true)
        try t.numberLetter("D.pdf", card: flat, in: "Apartment/Insurance")
        let e = try t.numberLetter("E.pdf", card: flat)
        t.guesses[number: e.id]?.numbers = "other numbers"
        var linkedElsewhere = try t.numberLetter("F.pdf", card: flat)
        linkedElsewhere.accountNumber?.slot = "liability"
        try t.f.store.write(linkedElsewhere)
        #expect(try t.suggestions().isEmpty)
    }

    @Test func aNumberCardGoesWhenTheCardsNumbersChange() throws {
        let t = try TidyFixture()
        var flat = try t.flat()
        try t.numberLetter("A.pdf", card: flat)
        #expect(try t.suggestions().count == 1)
        flat.file.setValue("40-999-000", atLine: try #require(flat.slot("homeContents")?.field("policyNumber")).line)
        try CardStore(folder: t.f.folder).write(flat)
        #expect(try t.suggestions().isEmpty)
    }

    @Test func aRemovedTopicPointsTheGuessElsewhere() throws {
        let t = try TidyFixture()
        let flat = try t.flat()
        try t.numberLetter("A.pdf", card: flat)
        try TopicStore(folder: t.f.folder).removeTopic("Insurance", from: "Apartment")
        #expect(try t.suggestions().isEmpty, "The card now puts it in Apartment, not where the guess said")
    }

    @Test func notNowKeyChangesWithItsLetters() throws {
        let t = try TidyFixture()
        let flat = try t.flat()
        try t.numberLetter("A.pdf", card: flat)
        let first = try #require(try t.suggestions().first)
        try t.numberLetter("B.pdf", card: flat)
        let second = try #require(try t.suggestions().first)
        #expect(first.id == second.id)
        #expect(first.notNowKey != second.notNowKey)
    }
}
