@testable import DomCore
import Foundation
import Testing

struct NumberQuestionTests {
    typealias Sample = NumberSample

    let golf = Sample.card(Sample.golf, .car, "VW Golf · K-AB 1234", top: "Car", sections: ["vehicle", "insurance"])
    let audi = Sample.card(Sample.audi, .car, "Audi A3", top: "Car", sections: ["insurance"])
    let flat = Sample.card(Sample.flat, .home, "Flat Lindenstraße", top: "Apartment", sections: ["homeContents", "electricity"])

    func cards() -> [Card] {
        [
            Sample.fill(golf, "insurance", ["insurer": "Kestrel"], letter: 1),
            Sample.fill(audi, "insurance", ["insurer": "Kestrel"], letter: 2),
            Sample.fill(flat, "homeContents", ["insurer": "Kestrel"], letter: 3),
        ]
    }

    func letter(guess: AccountNumber.Guess? = nil, field: String = "policyNumber", folder: String = DomFolder.inboxName) -> DocumentDetails {
        var details = Sample.letter(9, number: AccountNumber(shown: "40-112-993", field: field, guess: guess))
        details.sender = "Kestrel"
        details.folder = folder
        return details
    }

    @Test func theGuessComesFirstAndIsSelected() throws {
        let guess = AccountNumber.Guess(card: CardID(hex: Sample.flat)!, slot: "homeContents")
        let question = try #require(NumberQuestion(details: letter(guess: guess), cards: cards()))
        #expect(question.title == "New policy 40-112-993")
        #expect(question.selected?.heading == "Home contents insurance")
        #expect(question.rows.first == question.selected)
        #expect(question.rows.count == 3)
        #expect(Set(question.rows.map(\.cardTitle)) == ["VW Golf", "Audi A3", "Flat Lindenstraße"])
    }

    @Test func withoutAGuessNothingIsSelectedAndRowsAreTheCompanysSections() throws {
        let question = try #require(NumberQuestion(details: letter(), cards: cards()))
        #expect(question.selected == nil)
        #expect(question.rows.count == 3)
    }

    @Test func otherCompaniesAreNotRowsButAreInSomethingElse() throws {
        var other = letter()
        other.sender = "Other Insurer"
        let question = try #require(NumberQuestion(details: other, cards: cards()))
        #expect(question.rows.isEmpty)
        #expect(question.more.map(\.topFolder) == ["Car", "Apartment"])
        #expect(question.more[0].options.count == 2)
        #expect(question.more[1].options.map(\.heading) == ["Home contents insurance"])
    }

    @Test func aCustomerNumberFillsContractLinesToo() throws {
        let question = try #require(NumberQuestion(details: letter(field: "customerNumber"), cards: cards()))
        #expect(question.title == "New customer number 40-112-993")
        #expect(question.more.flatMap(\.options).map(\.heading) == ["Electricity"])
    }

    @Test func noQuestionOnceAnsweredOrFiled() {
        var answered = letter()
        answered.accountNumber?.card = CardID(hex: Sample.flat)
        #expect(NumberQuestion(details: answered, cards: cards()) == nil)
        #expect(NumberQuestion(details: letter(folder: "Car"), cards: cards()) == nil)
    }
}
