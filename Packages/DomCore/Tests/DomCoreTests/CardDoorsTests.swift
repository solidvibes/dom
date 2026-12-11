@testable import DomCore
import Foundation
import Testing

struct CardDoorsTests {
    typealias Sample = NumberSample

    let placement = FolderPlacement(
        folderPaths: ["Car", "Car/Insurance", "Apartment", "Apartment/Insurance", "Bank & Tax", "Work"], topics: .starter
    )
    let policyText = "Kestrel Versicherung\nVersicherungsschein-Nr.: 40 112 993\nBeitrag 612,00 EUR"

    func golf(number: String = "40-112-993") -> Card {
        Sample.fill(
            Sample.card(Sample.golf, .car, "VW Golf · K-AB 1234", top: "Car", sections: ["vehicle", "insurance"]),
            "insurance", ["insurer": "Kestrel", "policyNumber": number], letter: 1
        )
    }

    func doors(_ cards: [Card], letters: [DocumentDetails] = []) -> [SortingRule] {
        CardDoors.doors(numbers: CardNumbers(cards: cards, letters: letters), cards: cards, placement: placement)
    }

    func known(_ text: String, _ cards: [Card]) -> NumberSlot? {
        CardNumbers(cards: cards, letters: []).reading(text: text, companies: []).knownSlot
    }

    @Test func aKnownNumberIsADoorOnItsCardsFolder() throws {
        let card = golf()
        let door = try #require(doors([card]).first)
        #expect(doors([card]).count == 1)
        #expect(door.folder.path == "Car/Insurance")
        #expect(door.when.number == "40112993")
        #expect(door.source == .card(card.id, slot: "insurance"))
        #expect(door.fromOrTo == nil && !door.isSimple)

        let path = DoorWalk(rules: SortingRules(), cardDoors: [door], folders: placement.folderPaths)
            .walk(text: policyText, number: known(policyText, [card]))
        #expect(path.folder?.path == "Car/Insurance")
        #expect(path.isCertain)
        #expect(path.cardDoor?.id == door.id)
    }

    @Test func aNumberOnlyInPassingOpensNoCardDoor() {
        let card = golf()
        let statement = "Example Bank Kontoauszug\n03.11. Lastschrift Kestrel Police 40-112-993  -51,00"
        let path = DoorWalk(rules: SortingRules(), cardDoors: doors([card]), folders: placement.folderPaths)
            .walk(text: statement, number: known(statement, [card]))
        #expect(path.folder == nil)
    }

    /// 4 Dec: a known number and a sender rule both fit; the number wins.
    @Test func aCardNumberWinsATieWithASenderRule() {
        let card = golf()
        let kestrel = SortingRule(id: "kestrel", kind: .from, name: "Kestrel", folder: FolderPath(path: "Bank & Tax")!)
        let walk = DoorWalk(rules: SortingRules(rules: [kestrel]), cardDoors: doors([card]), folders: placement.folderPaths)
        let number = known(policyText, [card])
        #expect(walk.walk(text: policyText, number: number, answer: .init(sender: "Kestrel")).folder?.path == "Car/Insurance")
        #expect(walk.walk(text: policyText, number: number, mode: .guess).folder?.path == "Car/Insurance")
    }

    @Test func aDoorWithMoreConditionsAtTheSameLevelBeatsACardNumber() {
        let card = golf()
        let invoice = SortingRule(
            id: "invoice", folder: FolderPath(path: "Bank & Tax")!, when: .init(sender: "Kestrel", type: "Invoice")
        )
        let walk = DoorWalk(rules: SortingRules(rules: [invoice]), cardDoors: doors([card]), folders: placement.folderPaths)
        let number = known(policyText, [card])
        #expect(walk.walk(text: policyText, number: number, answer: .init(sender: "Kestrel", type: "Invoice")).folder?.path == "Bank & Tax")
        #expect(walk.walk(text: policyText, number: number, answer: .init(sender: "Kestrel", type: "Policy")).folder?.path == "Car/Insurance")
    }

    @Test func theFingerprintIgnoresALettersNumberLink() {
        let card = golf()
        let linked = Sample.letter(
            2, number: AccountNumber(shown: "40 112 993", field: "policyNumber", card: card.id, slot: "insurance")
        )
        let rules = SortingRules(rules: [SortingRule(id: "a", kind: .from, name: "Kestrel", folder: FolderPath(path: "Car")!)])
        let before = doors([card])
        let after = doors([card], letters: [linked])
        #expect(before == after)
        #expect(rules.fingerprint(cardDoors: before) == rules.fingerprint(cardDoors: after))
        #expect(rules.fingerprint(cardDoors: before) != rules.fingerprint, "Card doors count")
        #expect(rules.fingerprint(cardDoors: doors([golf(number: "77-000-111")])) != rules.fingerprint(cardDoors: before), "A new number does")
    }

    @Test func aCardWhoseFolderCannotBePlacedHasNoDoor() {
        let card = golf()
        #expect(CardDoors.doors(numbers: CardNumbers(cards: [card], letters: []), cards: [], placement: placement).isEmpty)
    }
}
