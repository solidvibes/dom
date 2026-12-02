import DomCore
@testable import DomSorting
import Foundation
import Testing

struct CardAnswerTests {
    static let today = Day(year: 2026, month: 11, day: 29)!
    static let golf = CardID(hex: "5f2c9e1a7b3d4e60")!

    let pick = CardPickRequest(topFolder: "Car", cards: [], kind: .car, today: CardAnswerTests.today)
    let fields = CardFieldsRequest(
        heading: "Insurance", about: "VW Golf", section: CardSections.section("insurance"),
        labels: ["Insurer", "Per year", "Runs until", "Notice period", "Broker"], kind: .car, today: CardAnswerTests.today
    )

    @Test func aPickOutsideTheListReadsAsNone() throws {
        #expect(try CardAnswer.pick(#"{"card": "new", "section": "Insurance"}"#, request: pick) == .init(card: .new, section: "Insurance"))
        #expect(try CardAnswer.pick(#"{"card": "new", "section": "Boat"}"#, request: pick) == .init(card: .none, section: nil))
        #expect(try CardAnswer.pick(#"{"card": "3 BMW", "section": "Insurance"}"#, request: pick) == .init(card: .none, section: nil))
        #expect(try CardAnswer.pick(#"{"card": "none", "section": "Insurance"}"#, request: pick) == .init(card: .none, section: nil))
        #expect(try CardAnswer.pick(#"{"card": "new", "section": "none"}"#, request: pick) == .init(card: .none, section: nil))
        #expect(try CardAnswer.pick("{}", request: pick) == .init(card: .none, section: nil))
        #expect(throws: CardAnswerError(problem: "the answer is not a JSON object")) { try CardAnswer.pick("Sorry", request: pick) }
    }

    @Test func aNumberedChoicePicksItsCard() throws {
        let temp = try TempFolder()
        let folder = DomFolder(root: temp.url)
        try folder.setUp()
        let card = try CardStore(folder: folder).create(kind: .car, title: "VW Golf", inTopFolder: "Car")
        let request = CardPickRequest(topFolder: "Car", cards: [card], kind: .car, today: Self.today)
        #expect(try CardAnswer.pick(#"{"card": "1 VW Golf", "section": "TÜV"}"#, request: request) == .init(card: .card(card.id), section: "TÜV"))
    }

    @Test func valuesAreCheckedAndWrittenAsOnACard() throws {
        let answer = """
        {"insurer": "  Kestrel\\nVersicherung ", "costPerYear": {"value": 612.5, "currency": "eur"}, "end": "2027-12-31", \
        "noticePeriod": {"count": 1, "unit": "month"}, "Broker": "Müller", "makeAndModel": "VW Golf", "plate": "K-AB 1234", "vin": null}
        """
        let found = try CardAnswer.fields(answer, request: fields, letter: "")
        #expect(found.values == [
            "insurer": "Kestrel Versicherung", "costPerYear": "612.50 EUR", "end": "2027-12-31", "noticePeriod": "1 month",
            "own·broker": "Müller",
        ])
        #expect(found.identity == ["makeAndModel": "VW Golf", "plate": "K-AB 1234"])
    }

    @Test func aValueThatDoesntCheckOutIsDropped() throws {
        let answer = """
        {"insurer": "", "costPerYear": {"value": -3, "currency": "EUR"}, "end": "1900-01-01", \
        "noticePeriod": {"count": 99, "unit": "month"}, "Broker": 7}
        """
        #expect(try CardAnswer.fields(answer, request: fields, letter: "").isEmpty)
        #expect(throws: CardAnswerError(problem: "the answer is not a JSON object")) { try CardAnswer.fields("[]", request: fields, letter: "") }
    }

    @Test func anAmountTakesTheCurrencyPrintedInTheLetter() throws {
        let answer = #"{"costPerYear": {"value": 45, "currency": "EUR"}}"#
        let us = try CardAnswer.fields(answer, request: fields, letter: "Your premium: $45.00 per year", localCurrency: "EUR")
        #expect(us.values == ["costPerYear": "45.00 USD"])
        let symbol = try CardAnswer.fields(#"{"costPerYear": {"value": 45, "currency": "€"}}"#, request: fields, letter: "", localCurrency: "USD")
        #expect(symbol.values == ["costPerYear": "45.00 EUR"], "The model's symbol maps to its code")
        let none = try CardAnswer.fields(#"{"costPerYear": {"value": 45, "currency": null}}"#, request: fields, letter: "", localCurrency: "GBP")
        #expect(none.values == ["costPerYear": "45.00 GBP"], "Neither the letter nor the model: the Mac's region")
    }

    @Test func factsTheOwnerFixedAreTakenByFieldKey() {
        var facts = Facts(kind: .insurance, thing: "VW Golf · K-AB 1234")
        facts["insurer"] = .text("HUK")
        facts["costPerYear"] = .amount(Amount(minor: 61200, currency: "EUR"))
        facts["policyNumber"] = .text("H-1")
        let found = CardAnswer.fields(from: facts, request: fields)
        #expect(found.values == ["insurer": "HUK", "costPerYear": "612.00 EUR"], "Keys the section doesn't ask for are ignored")
        #expect(found.identity.isEmpty)
    }
}
