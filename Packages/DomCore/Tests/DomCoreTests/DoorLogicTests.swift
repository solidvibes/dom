@testable import DomCore
import Foundation
import Testing

struct DoorLogicTests {
    static func door(_ id: String, _ folder: String, _ when: SortingRule.Conditions, made: Double = 0) -> SortingRule {
        DoorCheckTests.door(id, folder, when, made: made)
    }

    static func euros(_ side: SortingRule.AmountBound.Side, _ euros: Int64, _ currency: String = "EUR") -> SortingRule.AmountBound {
        SortingRule.AmountBound(side, Amount(minor: euros * 100, currency: currency))
    }

    @Test func anOlderDoorWithAShorterNameShadowsALongerOne() {
        let kestrel = Self.door("k", "Car", .init(sender: "Kestrel"))
        let longer = Self.door("kv", "Apartment", .init(sender: "Kestrel Versicherung"), made: 1)
        #expect(DoorLogic.shadow(of: longer, among: [kestrel, longer]) == kestrel)
        #expect(DoorLogic.shadow(of: kestrel, among: [kestrel, longer]) == nil, "The longer name fits fewer letters")
        let flags = DoorCheckTests.check([kestrel, longer], []).checkAll()["kv"]?.flags
        #expect(flags == [.neverFires(by: kestrel)])
        #expect(flags?.first?.message(for: longer) == "Never used: ‘Letters from Kestrel’ comes first and fits every letter this rule fits.")
    }

    @Test func aDoorThatRanksLaterIsNeverTheShadow() {
        let newer = Self.door("k", "Car", .init(sender: "Kestrel"), made: 2)
        let older = Self.door("kv", "Apartment", .init(sender: "Kestrel Versicherung"), made: 1)
        #expect(DoorLogic.shadow(of: older, among: [newer, older]) == nil)
        let more = Self.door("m", "Apartment", .init(sender: "Kestrel", type: "Invoice"))
        #expect(DoorLogic.shadow(of: more, among: [newer, more]) == nil, "More conditions rank first")
    }

    @Test func eachKindOfConditionImpliesItsOwn() {
        #expect(DoorLogic.implies(.init(words: "Bussgeld Bescheid"), .init(words: "Bussgeld")))
        #expect(!DoorLogic.implies(.init(words: "Bussgeld"), .init(words: "Bussgeld Bescheid")))
        #expect(DoorLogic.implies(.init(number: "40 112 993"), .init(number: "40-112-993")))
        #expect(!DoorLogic.implies(.init(number: "40-112-994"), .init(number: "40-112-993")))
        #expect(DoorLogic.implies(.init(addressee: "Example Ventures UG"), .init(addressee: "Example Ventures GmbH")))
        #expect(DoorLogic.implies(.init(type: "Tax assessment"), .init(type: "Tax")))
        #expect(DoorLogic.implies(.init(amount: Self.euros(.over, 500)), .init(amount: Self.euros(.over, 100))))
        #expect(!DoorLogic.implies(.init(amount: Self.euros(.over, 100)), .init(amount: Self.euros(.over, 500))))
        #expect(DoorLogic.implies(.init(amount: Self.euros(.under, 50)), .init(amount: Self.euros(.under, 100))))
        #expect(!DoorLogic.implies(.init(amount: Self.euros(.over, 500, "USD")), .init(amount: Self.euros(.over, 100))))
        #expect(DoorLogic.implies(.init(payment: .paid), .init(payment: .paid)))
        #expect(!DoorLogic.implies(.init(payment: .toPay), .init(payment: .paid)))
        #expect(DoorLogic.implies(.init(sender: "Kestrel", type: "Invoice"), .init(sender: "Kestrel")))
        #expect(!DoorLogic.implies(.init(sender: "Kestrel"), .init(sender: "Kestrel", type: "Invoice")))
        #expect(!DoorLogic.implies(.init(sender: "Kestrel"), .init(addressee: "Kestrel")), "A sender never says who it is to")
    }

    @Test func doorsOnOneFolderOrAtAnotherLevelAreNeverShadows() {
        let a = Self.door("a", "Car", .init(sender: "Kestrel"))
        let b = Self.door("b", "Car", .init(sender: "Kestrel Versicherung"), made: 1)
        let inside = Self.door("c", "Car/Claims", .init(sender: "Kestrel Versicherung"), made: 1)
        #expect(DoorLogic.shadow(of: b, among: [a, b, inside]) == nil)
        #expect(DoorLogic.shadow(of: inside, among: [a, b, inside]) == nil)
    }

    @Test func aCardDoorIsNeitherShadowNorShadowed() {
        let card = SortingRule(
            id: "card:x:1", folder: FolderPath(path: "Car/Insurance")!, when: .init(number: "40112993"), source: .card(CardID(hex: "5f2c9e1a7b3d4e60")!, slot: "1")
        )
        let number = Self.door("n", "Apartment", .init(number: "40-112-993"))
        #expect(DoorLogic.shadow(of: number, among: [card, number]) == nil)
        #expect(DoorLogic.shadow(of: card, among: [card, number]) == nil)
    }

    @Test func aParentDoorAskingForAnotherPaymentContradicts() {
        let paid = Self.door("ev", "Example Ventures", .init(payment: .paid))
        let toPay = Self.door("tax", "Example Ventures/Tax", .init(type: "Tax assessment", payment: .toPay))
        let found = DoorLogic.contradiction(of: toPay, among: [paid, toPay])
        #expect(found?.folder == paid.folder)
        #expect(found?.exclusion == .payment(.paid))
        let flags = DoorCheckTests.check([paid, toPay], []).checkAll()["tax"]?.flags
        #expect(flags == [.contradiction(paid.folder, .payment(.paid))])
        #expect(flags?.first?.message(for: toPay) == "Never fits: Example Ventures only lets in letters marked Paid.")
    }

    @Test func amountsThatDontMeetContradict() {
        let small = Self.door("b", "Bank", .init(amount: Self.euros(.under, 100)))
        let big = Self.door("t", "Bank/Tax", .init(amount: Self.euros(.over, 500)))
        let found = DoorLogic.contradiction(of: big, among: [small, big])
        #expect(found?.exclusion == .amount(Self.euros(.under, 100)))
        #expect(DoorCheck.Flag.contradiction(small.folder, found?.exclusion).message(for: big) == "Never fits: Bank only lets in amounts under €100.00.")
        let meets = Self.door("m", "Bank/Tax", .init(amount: Self.euros(.over, 50)))
        #expect(DoorLogic.contradiction(of: meets, among: [small, meets]) == nil)
        let dollars = Self.door("d", "Bank/Tax", .init(amount: Self.euros(.over, 5, "USD")))
        #expect(DoorLogic.contradiction(of: dollars, among: [small, dollars])?.exclusion == .amount(Self.euros(.under, 100)))
    }

    @Test func oneParentDoorThatLetsItInIsEnough() {
        let paid = Self.door("p", "Example Ventures", .init(payment: .paid))
        let company = Self.door("c", "Example Ventures", .init(addressee: "Example Ventures"))
        let toPay = Self.door("t", "Example Ventures/Tax", .init(payment: .toPay))
        #expect(DoorLogic.contradiction(of: toPay, among: [paid, company, toPay]) == nil)
        let unpaid = Self.door("u", "Example Ventures", .init(payment: SortingRule.Payment.none))
        let both = DoorLogic.contradiction(of: toPay, among: [paid, unpaid, toPay])
        #expect(both?.folder == paid.folder)
        #expect(both?.exclusion == nil)
        #expect(DoorCheck.Flag.contradiction(paid.folder, nil).message(for: toPay) == "Never fits: no rule on Example Ventures lets in letters like this.")
    }

    @Test func aFolderWithNoDoorPassesTheCheckToTheOneAbove() {
        let paid = Self.door("p", "Example Ventures", .init(payment: .paid))
        let deep = Self.door("d", "Example Ventures/Tax/Assessments", .init(payment: .toPay))
        #expect(DoorLogic.contradiction(of: deep, among: [paid, deep])?.folder == paid.folder)
    }
}
