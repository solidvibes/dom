@testable import DomCore
import Foundation
import Testing

struct RulesFromLetterTests {
    typealias Filed = (id: DocumentID, folder: String, tokens: Set<String>)

    static let insurance = FolderPath(path: "Car/Insurance")!

    static func details(addressee: String? = "Example Ventures UG") -> DocumentDetails {
        var details = FactsSample.letter(1, folder: DomFolder.inboxName, date: nil, facts: nil, sender: "Kestrel")
        details.addressee = addressee
        return details
    }

    static func filed(_ n: Int, _ folder: String, _ text: String) -> Filed {
        (FactsSample.id(n), folder, Set(SortingRule.words(text)))
    }

    static func proposals(
        _ text: String, details: DocumentDetails = details(), filed: [Filed] = [], doors: [SortingRule] = [], items: [LibraryItem] = []
    ) -> [RulesFromLetter.Proposal] {
        RulesFromLetter.proposals(details: details, text: text, folder: insurance, filed: filed, doors: doors, items: items, cards: [])
    }

    static func sentences(_ proposals: [RulesFromLetter.Proposal]) -> [String] {
        proposals.map(\.rule.summary)
    }

    @Test func numbersThenForThenFromThenWords() {
        let text = "Vertragsnummer: 40-112-993\nIhr Schaden vom Mai"
        let filed = [Self.filed(2, "Car/Insurance", "Schaden"), Self.filed(3, "Car/Insurance/Claims", "Schaden")]
        let found = Self.proposals(text, filed: filed)
        #expect(Self.sentences(found) == [
            "Letters that mention 40112993", "Letters for Example Ventures UG", "Letters from Kestrel", "Letters that mention Schaden",
        ])
        #expect(found.allSatisfy { $0.rule.folder == Self.insurance && $0.rule.when.count == 1 && $0.blocked == nil })
    }

    @Test func atMostTwoNumbers() {
        let text = "Vertragsnummer: 40-112-993\nHRB 12345\nHRA 6789"
        let numbers = Self.proposals(text).compactMap(\.rule.when.number)
        #expect(numbers == ["40112993", "hrb12345"])
    }

    @Test func forOnlyWhenTheLetterIsSomeoneElses() {
        let owner = "Alex Morgan"
        let items = (2...4).map { n in
            var details = FactsSample.letter(n, folder: "Apartment", date: nil, facts: nil)
            details.addressee = owner
            return FactsSample.item(details)
        }
        let found = Self.proposals("Hallo", details: Self.details(addressee: owner), items: items)
        #expect(Self.sentences(found) == ["Letters from Kestrel"])
    }

    @Test func aWordNeedsTwoOtherLettersAllInsideTheFolder() {
        let text = "Schaden Fahrzeug Werkstatt"
        let filed = [
            Self.filed(2, "Car/Insurance", "Schaden Fahrzeug Werkstatt"),
            Self.filed(3, "Car/Insurance", "Schaden Werkstatt"),
            Self.filed(4, "Apartment", "Werkstatt"),
        ]
        let words = Self.proposals(text, filed: filed).compactMap(\.rule.when.words)
        #expect(words == ["Schaden"], "Fahrzeug is in one other letter; a letter outside has Werkstatt")
    }

    @Test func theLetterItselfIsNotCounted() {
        let filed = [Self.filed(1, "Car/Insurance", "Schaden"), Self.filed(2, "Car/Insurance", "Schaden")]
        #expect(Self.proposals("Schaden", filed: filed).compactMap(\.rule.when.words).isEmpty)
    }

    @Test func caseAndAccentsAreFoldedAndShownAsTheLetterSpellsThem() {
        let filed = [Self.filed(2, "Car/Insurance", "PRUFUNG"), Self.filed(3, "Car/Insurance", "prüfung")]
        #expect(Self.proposals("Ihre Prüfung", filed: filed).compactMap(\.rule.when.words) == ["Prüfung"])
        let streets = [Self.filed(2, "Car/Insurance", "Straße"), Self.filed(3, "Car/Insurance", "STRASSE")]
        #expect(Self.proposals("Straße", filed: streets).compactMap(\.rule.when.words) == ["Straße"])
    }

    @Test func aCompoundStaysWhole() {
        let parts = [Self.filed(2, "Car/Insurance", "Grundsteuer"), Self.filed(3, "Car/Insurance", "Grundsteuer")]
        #expect(Self.proposals("Grundsteuerbescheid", filed: parts).compactMap(\.rule.when.words).isEmpty)
        let whole = [Self.filed(2, "Car/Insurance", "Grundsteuerbescheid"), Self.filed(3, "Car/Insurance", "grundsteuerbescheid")]
        #expect(Self.proposals("Grundsteuerbescheid", filed: whole).compactMap(\.rule.when.words) == ["Grundsteuerbescheid"])
    }

    @Test func shortWordsDigitsAndNamesAreLeftOut() {
        let text = "Kestrel Ventures Haus A4711B Schaden"
        let tokens = "Kestrel Ventures Haus A4711B Schaden"
        let filed = [Self.filed(2, "Car/Insurance", tokens), Self.filed(3, "Car/Insurance", tokens)]
        #expect(Self.proposals(text, filed: filed).compactMap(\.rule.when.words) == ["Schaden"])
    }

    @Test func atMostThreeWordsMostLettersFirst() {
        let text = "Alpha1 Bravo Charlie Delta Echoes Foxtrot"
        let filed = [
            Self.filed(2, "Car/Insurance", "Bravo Charlie Delta Echoes Foxtrot"),
            Self.filed(3, "Car/Insurance", "Bravo Charlie Delta Echoes Foxtrot"),
            Self.filed(4, "Car/Insurance", "Foxtrot Delta"),
        ]
        #expect(Self.proposals(text, filed: filed).compactMap(\.rule.when.words) == ["Delta", "Foxtrot", "Bravo"])
    }

    @Test func aNumberWithADoorElsewhereIsBlockedWithThatFolder() {
        let car = FolderPath(path: "Car")!
        let card = SortingRule(id: "card:x", folder: car, when: .init(number: "40112993"), source: .card(.random(), slot: "insurance"))
        let found = Self.proposals("Vertragsnummer: 40-112-993", doors: [card])
        #expect(found.first?.blocked == .elsewhere(car))
    }

    @Test func aRuleThisFolderHasIsBlockedAsAlreadyHere() {
        let door = SortingRule(kind: .from, name: "kestrel", folder: FolderPath(path: "car/insurance")!)
        let found = Self.proposals("Hallo", doors: [door])
        #expect(found.first { $0.rule.when.sender != nil }?.blocked == .alreadyHere)
        let number = SortingRule(folder: Self.insurance, when: .init(number: "40-112-993"))
        #expect(Self.proposals("Vertragsnummer: 40-112-993", doors: [number]).first?.blocked == .alreadyHere)
    }
}
