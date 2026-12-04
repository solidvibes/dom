@testable import DomCore
import Foundation
import Testing

struct FirstSortTests {
    typealias Sample = NumberSample

    let placement = FolderPlacement(
        folderPaths: ["Car", "Car/Insurance", "Apartment", "Bank & Tax", "Work", "Work/Norvik GmbH"], topics: .starter
    )
    let policyText = "Kestrel Versicherung\nVersicherungsschein-Nr.: 40 112 993\nBeitrag 612,00 EUR"

    func golf(number: String = "40-112-993") -> Card {
        Sample.fill(
            Sample.card(Sample.golf, .car, "VW Golf · K-AB 1234", top: "Car", sections: ["vehicle", "insurance"]),
            "insurance", ["insurer": "Kestrel", "policyNumber": number], letter: 1
        )
    }

    func rules(_ list: [(String, String)]) -> SortingRules {
        SortingRules(rules: list.map { SortingRule(id: $0.0, kind: .from, name: $0.0, folder: FolderPath(path: $0.1)!) })
    }

    func find(_ text: String, rules: SortingRules = SortingRules(), cards: [Card]) -> FirstSort? {
        FirstSort.find(text: text, rules: rules, numbers: CardNumbers(cards: cards, letters: []), cards: cards, placement: placement)
    }

    @Test func aLabelledKnownNumberDecidesAndGivesItsFolder() throws {
        let card = golf()
        let sort = try #require(find(policyText, cards: [card]))
        guard case .number(let shown, let slot, let folder) = sort else { Issue.record("not a number"); return }
        #expect(shown == "40 112 993")
        #expect(slot.card == card.id && slot.slot == "insurance")
        #expect(folder.path == "Car/Insurance")
        #expect(sort.folder.path == "Car/Insurance")
    }

    @Test func theSameNumberOnlyInPassingDecidesNothing() {
        let statement = "Example Bank Kontoauszug\n03.11. Lastschrift Kestrel Police 40-112-993  -51,00\n05.11. Supermarkt -23,40"
        #expect(find(statement, cards: [golf()]) == nil)
    }

    @Test func aNumberBeatsARuleAtTheTop() throws {
        let sort = try #require(find(policyText, rules: rules([("Kestrel", "Bank & Tax")]), cards: [golf()]))
        #expect(sort.folder.path == "Car/Insurance")
    }

    @Test func aGoneCardFallsToTheRule() throws {
        let numbers = CardNumbers(cards: [golf()], letters: [])
        let sort = try #require(FirstSort.find(
            text: policyText, rules: rules([("Kestrel", "Bank & Tax")]), numbers: numbers, cards: [], placement: placement
        ))
        guard case .rule(let rule, let folder) = sort else { Issue.record("not a rule"); return }
        #expect(rule.id == "Kestrel" && folder.path == "Bank & Tax")
    }

    @Test func aNewNumberDecidesNothingButTheRuleIsStillFound() throws {
        let text = "Kestrel Versicherung\nVersicherungsschein-Nr.: 77 000 111"
        #expect(find(text, cards: [golf()]) == nil)
        let sort = try #require(find(text, rules: rules([("Kestrel", "Bank & Tax")]), cards: [golf()]))
        guard case .rule = sort else { Issue.record("not a rule"); return }
        #expect(sort.folder.path == "Bank & Tax")
    }

    @Test func aRuleAtTheTopSuggestsAndTheFirstInOrderWins() throws {
        let text = "Example Bank Statement\nDear Alex Sample"
        let sort = try #require(find(text, rules: rules([("Other Co", "Work"), ("Example Bank", "Bank & Tax"), ("Statement", "Apartment")]), cards: []))
        guard case .rule(let rule, _) = sort else { Issue.record("not a rule"); return }
        #expect(rule.id == "Example Bank")
    }

    @Test func aRuleNamePastTheHeadIsNotFound() {
        let text = String(repeating: "x ", count: LetterHead.length) + "Example Bank"
        #expect(find(text, rules: rules([("Example Bank", "Bank & Tax")]), cards: []) == nil)
    }

    @Test func aRuleWhoseTopFolderIsGoneIsNotFound() {
        #expect(find("Example Bank Statement", rules: rules([("Example Bank", "Health")]), cards: []) == nil)
    }

    @Test func anEmployerCardsBaseIsItsFolderUnderWork() throws {
        var norvik = Sample.card(Sample.audi, .employer, "Norvik GmbH", top: "Work", sections: ["job", "workPension"])
        norvik = Sample.fill(norvik, "workPension", ["provider": "Kestrel", "contractNumber": "WP-4411-22"], letter: 2)
        let text = "Kestrel Altersvorsorge\nVertragsnummer: WP-4411-22"
        let sort = try #require(find(text, cards: [norvik]))
        #expect(sort.folder.path == "Work/Norvik GmbH")
    }

    @Test func aRemovedTopicFallsBackToTheBaseFolder() throws {
        var topics = TopicList.starter
        _ = topics.removeTopic("Insurance", from: "Car", at: Sample.now)
        let removed = FolderPlacement(folderPaths: placement.folderPaths, topics: topics)
        let card = golf()
        let sort = try #require(FirstSort.find(
            text: policyText, rules: SortingRules(), numbers: CardNumbers(cards: [card], letters: []), cards: [card], placement: removed
        ))
        #expect(sort.folder.path == "Car")
    }
}
