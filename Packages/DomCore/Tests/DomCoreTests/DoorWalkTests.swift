@testable import DomCore
import Foundation
import Testing

struct DoorWalkTests {
    static let folders = [
        "Car", "Car/Insurance", "Car/Fines", "Apartment", "Apartment/Insurance", "Apartment/Energy", "Bank & Tax", "Bank & Tax/Tax",
        "Example Ventures", "Example Ventures/Insurance", "Example Ventures/Tax",
    ]

    static func door(
        _ id: String, _ folder: String, _ when: SortingRule.Conditions, then: SortingRule.Actions = .init(), made: Double = 0
    ) -> SortingRule {
        SortingRule(id: id, created: .distantPast + made, folder: FolderPath(path: folder)!, when: when, then: then)
    }

    static func walk(_ doors: [SortingRule], cardDoors: [SortingRule] = [], folders: [String] = folders) -> DoorWalk {
        DoorWalk(rules: SortingRules(rules: doors), cardDoors: cardDoors, folders: folders)
    }

    static func euros(_ minor: Int64) -> Amount {
        Amount(minor: minor, currency: "EUR")
    }

    // MARK: The door

    @Test func oneInsurerTwoContractsAreToldApartByNumber() {
        let doors = [
            Self.door("car", "Car/Insurance", .init(number: "40-112-993", sender: "Kestrel")),
            Self.door("home", "Apartment/Insurance", .init(number: "77-000-111", sender: "Kestrel")),
        ]
        let home = "Kestrel Versicherung\nVersicherungsschein-Nr.: 77 000 111\nBeitrag 84,00 EUR"
        let path = Self.walk(doors).walk(text: home, number: nil)
        #expect(path.folder?.path == "Apartment/Insurance")
        #expect(path.isCertain, "A sender in the head is certain next to a number")
        #expect(path.doors.map(\.id) == ["home"])
        let car = "Kestrel Versicherung\nVersicherungsschein-Nr.: 40-112-993"
        #expect(Self.walk(doors).walk(text: car, number: nil).folder?.path == "Car/Insurance")
    }

    @Test func aCompanyLetterGoesByWhoItIsForAtATie() {
        let doors = [
            Self.door("finanzamt", "Bank & Tax", .init(sender: "Finanzamt"), made: 0),
            Self.door("company", "Example Ventures", .init(addressee: "Example Ventures UG"), made: 1),
        ]
        let answer = DoorWalk.Answer(sender: "Finanzamt Köln", addressee: "Example Ventures GmbH", folder: FolderPath(path: "Bank & Tax"))
        let path = Self.walk(doors).walk(text: "Steuerbescheid", number: nil, answer: answer)
        #expect(path.folder?.path == "Example Ventures")
        #expect(path.doors.map(\.id) == ["company"])
    }

    @Test func aDoorInsideAFolderWithoutOneIsTriedAtTheTop() {
        let doors = [
            Self.door("kestrel", "Car/Insurance", .init(sender: "Kestrel")),
            Self.door("lichtwerke", "Apartment", .init(sender: "Lichtwerke")),
        ]
        let path = Self.walk(doors).walk(text: "", number: nil, answer: DoorWalk.Answer(sender: "Kestrel Versicherung AG"))
        #expect(path.folder?.path == "Car/Insurance")
        #expect(path.doors.map(\.id) == ["kestrel"])
    }

    @Test func aFolderWithoutADoorRanksByTheDoorInsideIt() {
        let doors = [
            Self.door("invoice", "Car/Insurance", .init(sender: "Kestrel", type: "Invoice"), made: 1),
            Self.door("kestrel", "Apartment", .init(sender: "Kestrel"), made: 0),
        ]
        let answer = DoorWalk.Answer(sender: "Kestrel", type: "Invoice")
        #expect(Self.walk(doors).walk(text: "", number: nil, answer: answer).folder?.path == "Car/Insurance")
    }

    @Test func aParentsDoorDoesNotKeepAChildOut() {
        let doors = [
            Self.door("company", "Example Ventures", .init(addressee: "Example Ventures")),
            Self.door("policy", "Example Ventures/Insurance", .init(number: "40-112-993")),
        ]
        let text = "Kestrel Versicherung\nVersicherungsschein-Nr.: 40-112-993"
        let yours = Self.walk(doors).walk(text: text, number: nil, answer: DoorWalk.Answer(sender: "Kestrel", addressee: "Alex Example"))
        #expect(yours.folder?.path == "Example Ventures/Insurance")
        #expect(yours.doors.map(\.id) == ["policy"])
        let company = Self.walk(doors).walk(text: text, number: nil, answer: DoorWalk.Answer(sender: "Kestrel", addressee: "Example Ventures UG"))
        #expect(company.folder?.path == "Example Ventures/Insurance")
        #expect(company.doors.map(\.id) == ["company", "policy"])
    }

    @Test func anAmountFitsOnlyInTheSameCurrency() {
        let over = Self.door("big", "Car", .init(amount: .init(.over, Self.euros(10_000))))
        let fit = { (amount: Amount?) in over.fit(text: "", number: nil, answer: DoorWalk.Answer(amount: amount)) }
        #expect(fit(Self.euros(20_000)) == .yes)
        #expect(fit(Amount(minor: 20_000, currency: "USD")) == .no)
        #expect(fit(Self.euros(5_000)) == .no)
        #expect(fit(nil) == .no)
        let under = Self.door("small", "Car", .init(amount: .init(.under, Self.euros(10_000))))
        #expect(under.fit(text: "", number: nil, answer: DoorWalk.Answer(amount: Self.euros(5_000))) == .yes)
        #expect(over.fit(text: "200,00 EUR", number: nil) == .unknown, "The amount needs the model")
    }

    @Test func typeAndPaymentFitTheModelsReading() {
        let door = Self.door("paid", "Car", .init(type: "Invoice", payment: .paid))
        #expect(door.fit(text: "", number: nil, answer: .init(type: "Final invoice", payment: .paid)) == .yes)
        #expect(door.fit(text: "", number: nil, answer: .init(type: "Final invoice", payment: .toPay)) == .no)
        #expect(door.fit(text: "", number: nil, answer: .init(type: "Reminder", payment: .paid)) == .no)
        let none = Self.door("none", "Car", .init(payment: SortingRule.Payment.none))
        #expect(none.fit(text: "", number: nil, answer: .init(payment: nil)) == .yes)
    }

    /// Migration: a From rule naming the owner's company sits in every company letter's address block.
    @Test func aFromRuleNamingYourCompanyDoesNotFitLettersAddressedToIt() {
        let rule = SortingRule(id: "own", kind: .from, name: "Example Ventures", folder: FolderPath(path: "Example Ventures")!)
        let text = "Finanzamt Köln\nPostfach 1\n\nExample Ventures GmbH\nMusterstraße 1\n50667 Köln\n\nSteuerbescheid für 2025"
        #expect(rule.fit(text: text, number: nil) == .unknown)
        let before = Self.walk([rule]).walk(text: text, number: nil)
        #expect(before.folder == nil && !before.isCertain)

        let answer = DoorWalk.Answer(sender: "Finanzamt Köln", addressee: "Example Ventures GmbH", folder: FolderPath(path: "Bank & Tax/Tax"))
        #expect(rule.fit(text: text, number: nil, answer: answer) == .no)
        let after = Self.walk([rule]).walk(text: text, number: nil, answer: answer)
        #expect(after.folder?.path == "Bank & Tax/Tax")
        #expect(after.doors.isEmpty)
    }

    @Test func anAddresseeNotInTheHeadDoesNotFit() {
        let door = Self.door("company", "Example Ventures", .init(addressee: "Example Ventures"))
        #expect(door.fit(text: "Lichtwerke\nAlex Example\nAbschlag", number: nil) == .no)
        #expect(door.fit(text: "Lichtwerke\nExample Ventures UG\nAbschlag", number: nil) == .unknown)
        #expect(door.fit(text: "Lichtwerke\nExample Ventures UG\nAbschlag", number: nil, guess: true) == .yes)
    }

    // MARK: The walk

    @Test func anUnknownDoorRankedFirstStopsTheCertainWalk() {
        let typed = Self.door("typed", "Car", .init(sender: "Kestrel", type: "Invoice"))
        let words = Self.door("words", "Apartment", .init(words: "Versicherungsschein"))
        let text = "Kestrel Versicherung\nVersicherungsschein-Nr.: 40-112-993"
        let stopped = Self.walk([typed, words]).walk(text: text, number: nil)
        #expect(stopped.folder == nil)
        #expect(!stopped.isCertain)
        #expect(Self.walk([typed, words]).walk(text: text, number: nil, mode: .guess).isCertain == false, "The type still needs the model")

        let sender = Self.door("sender", "Car", .init(sender: "Kestrel"), made: 1)
        let older = Self.door("words", "Apartment", .init(words: "Versicherungsschein"), made: 0)
        let path = Self.walk([sender, older]).walk(text: text, number: nil)
        #expect(path.folder?.path == "Apartment", "An unknown door ranked below the first fitting one doesn't stop it")
        #expect(path.isCertain)
    }

    @Test func theModelsPickIsFollowedOnlyWhereNoDoorFits() {
        let doors = [
            Self.door("kestrel", "Car", .init(sender: "Kestrel")),
            Self.door("fines", "Car/Fines", .init(type: "Reminder")),
        ]
        let walk = Self.walk(doors)
        let pick = { (sender: String, type: String?, folder: String) in
            walk.walk(text: "", number: nil, answer: DoorWalk.Answer(sender: sender, type: type, folder: FolderPath(path: folder))).folder?.path
        }
        #expect(pick("Kestrel", "Invoice", "Apartment/Energy") == "Car", "A door wins; a pick outside isn't followed")
        #expect(pick("Kestrel", "Invoice", "Car/Insurance") == "Car/Insurance", "Inside the door's folder the pick is followed")
        #expect(pick("Kestrel", "Reminder", "Car/Insurance") == "Car/Fines", "A door wins again one level down")
        #expect(pick("Lichtwerke", nil, "Apartment/Energy") == "Apartment/Energy", "No door fits: the model's pick")
    }

    @Test func thePickEntersAFolderWhoseOwnDoorsSayNo() {
        let walk = Self.walk([Self.door("company", "Example Ventures", .init(addressee: "Example Ventures"))])
        let answer = DoorWalk.Answer(addressee: "Max Mustermann", folder: FolderPath(path: "Example Ventures/Tax"))
        #expect(walk.walk(text: "", number: nil, answer: answer).folder?.path == "Example Ventures/Tax")
    }

    @Test func aCardDoorIsReachedWhenItsFoldersOwnDoorsSayNo() {
        let card = SortingRule(
            id: "card", folder: FolderPath(path: "Example Ventures/Insurance")!, when: .init(number: "40-112-993"), source: .card(CardID.random(), slot: "insurance")
        )
        guard case .card(let id, let slot) = card.source else { return }
        let number = NumberSlot(card: id, topFolder: "Example Ventures", slot: slot, field: "policyNumber")
        let walk = Self.walk([Self.door("company", "Example Ventures", .init(addressee: "Example Ventures"))], cardDoors: [card])
        let toYou = walk.walk(text: "", number: number, answer: DoorWalk.Answer(addressee: "Max Mustermann", folder: FolderPath(path: "Example Ventures/Tax")))
        #expect(toYou.folder?.path == "Example Ventures/Insurance", "The company's door says no, but its card door is a way in")
        #expect(toYou.doors.map(\.id) == ["card"])
        let toIt = walk.walk(text: "", number: number, answer: DoorWalk.Answer(addressee: "Example Ventures GmbH", folder: FolderPath(path: "Example Ventures/Tax")))
        #expect(toIt.folder?.path == "Example Ventures/Insurance")
        #expect(toIt.doors.map(\.id) == ["company", "card"])
    }

    @Test func fileAsIsOnlyWhenTheWalkIsCertain() {
        let tax = Self.door(
            "tax", "Bank & Tax/Tax", .init(words: "Steuerbescheid"),
            then: .init(labels: ["Tax"], reminderOff: true, asIs: .init(type: "Tax assessment", sender: "Finanzamt"))
        )
        let text = "Finanzamt Köln\nSteuerbescheid für 2025"
        let certain = Self.walk([tax]).walk(text: text, number: nil)
        #expect(certain.folder?.path == "Bank & Tax/Tax")
        #expect(certain.asIs == .init(type: "Tax assessment", sender: "Finanzamt"))
        #expect(certain.labels == ["Tax"])
        #expect(certain.reminderOff && !certain.paid)

        let objections = Self.door("objections", "Bank & Tax/Tax/Objections", .init(sender: "Finanzamt"))
        let unsure = Self.walk([tax, objections], folders: Self.folders + ["Bank & Tax/Tax/Objections"]).walk(text: text, number: nil)
        #expect(unsure.folder?.path == "Bank & Tax/Tax")
        #expect(!unsure.isCertain)
        #expect(unsure.asIs == nil, "A door below might still take it")

        let sender = Self.door("sender", "Car", .init(sender: "Kestrel"), then: .init(asIs: .init(type: "Invoice", sender: "Kestrel")))
        #expect(Self.walk([sender]).walk(text: "", number: nil, answer: .init(sender: "Kestrel")).asIs == nil, "Needs words or a number")
    }

    @Test func actionsAddUpTopDown() {
        let doors = [
            Self.door("company", "Example Ventures", .init(addressee: "Example Ventures"), then: .init(labels: ["Example Ventures"], paid: true)),
            Self.door("tax", "Example Ventures/Tax", .init(words: "Steuer"), then: .init(labels: ["Tax", "example ventures"], reminderOff: true)),
        ]
        let answer = DoorWalk.Answer(sender: "Finanzamt", addressee: "Example Ventures UG")
        let path = Self.walk(doors).walk(text: "Steuer 2025", number: nil, answer: answer)
        #expect(path.folder?.path == "Example Ventures/Tax")
        #expect(path.labels == ["Example Ventures", "Tax"])
        #expect(path.paid && path.reminderOff)
    }

    @Test func aDoorWhoseTopFolderIsGoneIsSkipped() {
        let gone = Self.door("gone", "Garden", .init(sender: "Kestrel"))
        #expect(Self.walk([gone]).walk(text: "", number: nil, answer: .init(sender: "Kestrel")).folder == nil)
    }

    @Test func doorsRankByConditionsThenCardThenAddresseeThenAge() {
        let card = SortingRule(
            id: "card", folder: FolderPath(path: "Car")!, when: .init(number: "40-112-993"), source: .card(CardID(hex: NumberSample.golf)!, slot: "insurance")
        )
        let two = Self.door("two", "Car", .init(sender: "Kestrel", type: "Invoice"), made: 9)
        let to = Self.door("to", "Car", .init(addressee: "Example Ventures"), made: 5)
        let old = Self.door("old", "Car", .init(sender: "Kestrel"), made: 1)
        let young = Self.door("young", "Car", .init(sender: "Kestrel"), made: 2)
        let ranked = [young, old, to, card, two].sorted(by: SortingRule.ranks)
        #expect(ranked.map(\.id) == ["two", "card", "to", "old", "young"])
    }

    @Test func aSummaryNamesEveryCondition() {
        let door = Self.door(
            "all", "Car", .init(words: "Mahnung", number: "40-112-993", sender: "Kestrel", type: "Reminder", amount: .init(.over, Self.euros(5_000)), payment: .toPay)
        )
        #expect(door.summary == "Reminder letters from Kestrel over €50.00 to pay that mention Mahnung and 40112993")
        #expect(SortingRule(kind: .to, name: "Example Ventures", folder: FolderPath(path: "Example Ventures")!).summary == "Letters for Example Ventures")
    }
}
