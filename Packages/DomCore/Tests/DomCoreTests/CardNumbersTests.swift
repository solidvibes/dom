@testable import DomCore
import Foundation
import Testing

enum NumberSample {
    static let now = CardSample.now

    static func card(
        _ hex: String, _ kind: CardKind, _ title: String, top: String, sections: [String], past: Bool = false
    ) -> Card {
        var file = CardFile.make(id: CardID(hex: hex)!, kind: kind, title: title, sections: sections.compactMap { CardSections.section($0) })
        if past { file.setStatus(.past("sold", Day(year: 2025, month: 1, day: 1))) }
        return Card(id: file.id!, path: "\(top)/\(title).md", file: file, sources: nil)
    }

    static func fill(_ card: Card, _ slot: String, _ values: [String: String], letter n: Int, year: Int = 2026) -> Card {
        CardFiller.fill(card, with: CardReading(letter: CardSample.letter(n, year), slot: slot, values: values), now: now)
    }

    static func letter(_ n: Int, year: Int = 2026, number: AccountNumber?) -> DocumentDetails {
        var details = FactsSample.letter(n, folder: DomFolder.inboxName, date: Day(year: year, month: 11, day: 9), facts: nil)
        details.accountNumber = number
        return details
    }

    static let golf = "aaaaaaaaaaaaaaa1"
    static let audi = "aaaaaaaaaaaaaaa2"
    static let flat = "aaaaaaaaaaaaaaa3"
}

extension NumberReading {
    var knownSlot: NumberSlot? { if case .known(_, let slot) = self { slot } else { nil } }
    var knownShown: String? { if case .known(let shown, _) = self { shown } else { nil } }
    var asking: NewNumber? { if case .new(let new) = self { new } else { nil } }
}

struct CardNumbersTests {
    typealias Sample = NumberSample

    func car(_ hex: String, _ title: String, number: String = "40-112-993", past: Bool = false, letter: Int = 1) -> Card {
        Sample.fill(
            Sample.card(hex, .car, title, top: "Car", sections: ["vehicle", "insurance"], past: past),
            "insurance", ["insurer": "Kestrel", "policyNumber": number], letter: letter
        )
    }

    let policyText = "Kestrel Versicherung\nVersicherungsschein-Nr.: 40 112 993\nBeitrag 612,00 EUR"

    @Test func theIndexHoldsTheLineHistoryAndLetterSays() throws {
        var golf = car(Sample.golf, "VW Golf · K-AB 1234")
        golf = Sample.fill(golf, "insurance", ["insurer": "Kestrel", "policyNumber": "50-223-004"], letter: 2, year: 2027)
        var typed = try CardEditor.setting(["policyNumber": "77-000-111"], slot: "insurance", on: golf, today: Day(year: 2027, month: 12, day: 1)!, now: Sample.now)
        typed = Sample.fill(typed, "insurance", ["policyNumber": "88-123-456"], letter: 3, year: 2028)

        let numbers = CardNumbers(cards: [typed], letters: [])
        let bySource = Dictionary(uniqueKeysWithValues: numbers.entries.map { ($0.normalised, $0.source) })
        #expect(bySource == ["77000111": .currentLine, "40112993": .earlier, "50223004": .earlier, "88123456": .earlier])
        #expect(numbers.entries.first { $0.normalised == "88123456" }?.day == Day(year: 2028, month: 11, day: 9))
        #expect(numbers.entries.allSatisfy { $0.company == "Kestrel" })
        #expect(numbers.isKnown("40112993") && !numbers.isKnown("99999999"))
    }

    @Test func aRemovedSectionIsLeftOut() throws {
        let removed = CardEditor.removing(slot: "insurance", from: car(Sample.golf, "VW Golf"), now: Sample.now)
        #expect(CardNumbers(cards: [removed], letters: []).entries.isEmpty)
    }

    @Test func aLabelledKnownNumberLinksToItsSlot() throws {
        let numbers = CardNumbers(cards: [car(Sample.golf, "VW Golf")], letters: [])
        let reading = numbers.reading(text: policyText, companies: [])
        let slot = try #require(reading.knownSlot)
        #expect(reading.knownShown == "40 112 993")
        #expect(slot == NumberSlot(card: CardID(hex: Sample.golf)!, topFolder: "Car", slot: "insurance", field: "policyNumber"))
    }

    @Test func aCurrentCardBeatsASoldOne() throws {
        let sold = car(Sample.golf, "VW Golf", past: true)
        let current = car(Sample.audi, "Audi A3")
        for cards in [[sold, current], [current, sold]] {
            let slot = try #require(CardNumbers(cards: cards, letters: []).reading(text: policyText, companies: []).knownSlot)
            #expect(slot.card == current.id)
        }
    }

    @Test func aPastLineBeatsHistory() throws {
        let moved = Sample.fill(car(Sample.audi, "Audi A3", past: true, letter: 1), "insurance", ["insurer": "Kestrel", "policyNumber": "50-223-004"], letter: 2, year: 2027)
        let pastLine = car(Sample.golf, "VW Golf", past: true, letter: 3)
        let slot = try #require(CardNumbers(cards: [moved, pastLine], letters: []).reading(text: policyText, companies: []).knownSlot)
        #expect(slot.card == pastLine.id)
    }

    @Test func aBankStatementListingANumberCountsNothing() throws {
        let numbers = CardNumbers(cards: [car(Sample.golf, "VW Golf")], letters: [])
        let statement = "Example Bank Kontoauszug\n03.11. Lastschrift Kestrel Police 40-112-993  -51,00\n05.11. Supermarkt -23,40"
        #expect(numbers.reading(text: statement, companies: ["Example Bank"]) == .none)
    }

    @Test func aNumberInPassingCountsWhenTheCompanyIsTheSectionsInsurer() throws {
        let numbers = CardNumbers(cards: [car(Sample.golf, "VW Golf")], letters: [])
        let reminder = "Zahlungserinnerung für Police 40-112-993, bitte überweisen."
        let shown = try #require(numbers.reading(text: reminder, companies: ["Kestrel Versicherung AG"]).knownShown)
        #expect(shown == "40-112-993")
    }

    @Test func twoSlotsTiedGoToTheSlotTheNewestLinkedLetterHad() throws {
        let golf = car(Sample.golf, "VW Golf")
        let audi = car(Sample.audi, "Audi A3")
        let link = { (n: Int, year: Int, card: Card) in
            Sample.letter(n, year: year, number: AccountNumber(shown: "40-112-993", field: "policyNumber", card: card.id, slot: "insurance"))
        }
        let letters = [link(1, 2025, golf), link(2, 2026, audi), Sample.letter(3, year: 2027, number: AccountNumber(shown: "40 112 993"))]
        let slot = try #require(CardNumbers(cards: [golf, audi], letters: letters).reading(text: policyText, companies: []).knownSlot)
        #expect(slot.card == audi.id)
    }

    @Test func aTieWithNoLinkedLetterAsksWithThoseSlots() throws {
        let golf = car(Sample.golf, "VW Golf")
        let audi = car(Sample.audi, "Audi A3")
        let new = try #require(CardNumbers(cards: [golf, audi], letters: []).reading(text: policyText, companies: ["Kestrel"]).asking)
        #expect(new.kind == .policy)
        #expect(Set(new.sameCompany.map(\.card)) == [golf.id, audi.id])
    }

    @Test func aNewNumberOffersTheSameCompanysSectionsOfItsKind() throws {
        let golf = Sample.fill(
            Sample.card(Sample.golf, .car, "VW Golf", top: "Car", sections: ["insurance", "breakdown"]),
            "insurance", ["insurer": "Kestrel"], letter: 1
        )
        let other = Sample.fill(Sample.card(Sample.audi, .car, "Audi A3", top: "Car", sections: ["insurance"]), "insurance", ["insurer": "Lichtwerke"], letter: 2)
        let reading = CardNumbers(cards: [golf, other], letters: []).reading(text: policyText, companies: ["Kestrel"])
        let new = try #require(reading.asking)
        #expect(new.shown == "40 112 993" && new.normalised == "40112993")
        #expect(new.sameCompany.map(\.slot) == ["insurance"] && new.sameCompany.map(\.card) == [golf.id])
        #expect(new.guess == nil)
    }

    @Test func aNumberWithNoSameCompanySectionStillComesBackSoOnlyAGuessCanAsk() throws {
        let numbers = CardNumbers(cards: [car(Sample.golf, "VW Golf")], letters: [])
        let new = try #require(numbers.reading(text: "Mitgliedsnummer: 9988776", companies: ["Kestrel"]).asking)
        #expect(new.sameCompany.isEmpty && new.kind == .member)
        #expect(numbers.reading(text: "Hello", companies: []) == .none)
    }

    @Test func aShopInvoiceWithACustomerNumberHasNoSameCompanySection() throws {
        let phone = Sample.fill(Sample.card(Sample.flat, .home, "Flat", top: "Apartment", sections: ["phone"]), "phone", ["provider": "Funkwerk"], letter: 1)
        let new = try #require(CardNumbers(cards: [phone], letters: []).reading(text: "Kundennummer: 123456", companies: ["Bookshop"]).asking)
        #expect(new.sameCompany.isEmpty)
    }

    @Test func ignoredNumbersAreSkippedUntilALetterIsLinkedLater() throws {
        let ignored = Sample.letter(1, year: 2026, number: AccountNumber(shown: "40-112-993", ignored: true))
        let cards = [car(Sample.golf, "VW Golf", number: "11-222-333")]
        let numbers = CardNumbers(cards: cards, letters: [ignored])
        #expect(numbers.isIgnored("40112993"))
        #expect(numbers.reading(text: policyText, companies: ["Kestrel"]) == .none)

        let later = Sample.letter(2, year: 2027, number: AccountNumber(shown: "40 112 993", card: CardID(hex: Sample.golf)!, slot: "insurance"))
        #expect(!CardNumbers(cards: cards, letters: [ignored, later]).isIgnored("40112993"))
        #expect(!numbers.isIgnored("55555555"))
    }

    @Test func aSharedCustomerNumberDoesNotHideANewPolicy() throws {
        let phone = Sample.fill(Sample.card(Sample.flat, .home, "Flat", top: "Apartment", sections: ["phone"]), "phone", ["provider": "Funkwerk", "customerNumber": "778-899"], letter: 1)
        let text = "Funkwerk\nKundennummer: 778-899\nVertragsnummer: 99-001-234"
        let new = try #require(CardNumbers(cards: [phone], letters: []).reading(text: text, companies: ["Funkwerk"]).asking)
        #expect(new.kind == .contract && new.shown == "99-001-234")
        #expect(new.guess?.slot == "phone" && new.guess?.field == "customerNumber")
        #expect(new.sameCompany.map(\.slot) == ["phone"])

        let known = CardNumbers(cards: [phone], letters: []).reading(text: "Funkwerk\nKundennummer: 778-899", companies: ["Funkwerk"])
        #expect(known.knownSlot != nil)
    }

    @Test func aNewPolicyNoSectionCanTakeKeepsTheCustomerNumbersLink() throws {
        let phone = Sample.fill(Sample.card(Sample.flat, .home, "Flat", top: "Apartment", sections: ["phone"]), "phone", ["provider": "Funkwerk", "customerNumber": "778-899"], letter: 1)
        let text = "Funkwerk\nKundennummer: 778-899\nVersicherungsschein-Nr.: 55-123-456"
        let slot = try #require(CardNumbers(cards: [phone], letters: []).reading(text: text, companies: ["Funkwerk"]).knownSlot)
        #expect(slot.slot == "phone")
    }

    @Test func aKnownSpecificNumberOnTheSameLetterIsKnownNotNew() throws {
        let phone = Sample.fill(Sample.card(Sample.flat, .home, "Flat", top: "Apartment", sections: ["phone"]), "phone", ["provider": "Funkwerk", "customerNumber": "778-899"], letter: 1)
        let loan = Sample.fill(Sample.card(Sample.golf, .car, "VW Golf", top: "Car", sections: ["financing"]), "financing", ["provider": "Example Bank", "contractNumber": "99-001-234"], letter: 2, year: 2025)
        let text = "Kundennummer: 778-899\nVertragsnummer: 99-001-234"
        let slot = try #require(CardNumbers(cards: [phone, loan], letters: []).reading(text: text, companies: []).knownSlot)
        #expect(slot.slot == "phone")
    }

    @Test func theFingerprintChangesWithTheNumbersAndHoldsNoNumber() throws {
        let one = CardNumbers(cards: [car(Sample.golf, "VW Golf")], letters: [])
        let two = CardNumbers(cards: [car(Sample.golf, "VW Golf", number: "50-223-004")], letters: [])
        #expect(one.fingerprint == CardNumbers(cards: [car(Sample.golf, "VW Golf")], letters: []).fingerprint)
        #expect(one.fingerprint != two.fingerprint)
        #expect(!one.fingerprint.contains("40112993"))
    }

    @Test func everySectionWithANumberFieldHasExactlyOne() throws {
        let numberKeys = Set(AccountNumberKind.allCases.flatMap(\.fields))
        for section in CardSections.all {
            let count = section.fields.filter { numberKeys.contains($0.key) }.count
            #expect(count <= (section.key == "tax" ? 2 : 1), "\(section.key)")
            #expect((section.numberField != nil) == (count >= 1))
        }
        #expect(CardSections.section("homeContents")?.numberField == "policyNumber")
        #expect(CardSections.section("phone")?.numberField == "customerNumber")
        #expect(CardSections.section("financing")?.numberField == "contractNumber")
        #expect(CardSections.section("broadcasting")?.numberField == "contributionNumber")
        #expect(CardSections.section("health")?.numberField == "memberNumber")
        #expect(CardSections.section("tax")?.numberField == "taxNumber")
        #expect(CardSections.section("pension")?.numberField == "insuranceNumber")
    }
}
