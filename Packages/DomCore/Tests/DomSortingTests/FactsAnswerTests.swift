import DomCore
@testable import DomSorting
import Foundation
import Testing

struct FactsAnswerTests {
    let today = Day(year: 2026, month: 11, day: 29)!

    @Test func valid() throws {
        let facts = try FactsAnswer.validate(FakeModel.policyFacts, kind: .insurance, today: today)
        var expected = Facts(kind: .insurance, thing: "VW Golf · K-AB 1234")
        expected["insurer"] = .text("Kestrel")
        expected["covers"] = .text("car")
        expected["costPerYear"] = .amount(Amount(minor: 61200, currency: "EUR"))
        expected["start"] = .day(Day(year: 2026, month: 1, day: 1)!)
        expected["end"] = .day(Day(year: 2027, month: 12, day: 31)!)
        expected["noticePeriod"] = .period(FactPeriod(count: 1, unit: .month))
        #expect(facts == expected)
    }

    @Test func eachBadFieldIsDropped() throws {
        let json = """
        {"thing": "  VW Golf\\u0000 ", "fields": {"insurer": 42, "covers": "car", "policyNumber": "", \
        "costPerYear": {"value": -5, "currency": "EUR"}, "start": "1 Jan 2026", "end": "2099-01-01", \
        "noticePeriod": {"count": 0, "unit": "month"}, "roadsideAssistance": true}, \
        "extra": [{"label": "Parking", "value": "no. 14"}, {"label": 1, "value": "x"}, "odd", \
        {"label": "A", "value": "1"}, {"label": "B", "value": "2"}, {"label": "C", "value": "3"}]}
        """
        let facts = try FactsAnswer.validate(json, kind: .insurance, today: today)
        #expect(facts.thing == "VW Golf")
        #expect(facts.fields == ["covers": .string("car")])
        #expect(facts.extra.map(\.label) == ["Parking", "A", "B"])
    }

    @Test func amountsAndPeriodsAreChecked() throws {
        let json = """
        {"thing": null, "fields": {"rent": {"value": 1450.5, "currency": "eur"}, "deposit": {"value": 1e9, "currency": "EUR"}, \
        "extraCosts": {"value": 200, "currency": "EURO"}, "sizeSquareMetres": 72, "rooms": -1, \
        "noticePeriod": {"count": 3, "unit": "month"}}, "extra": []}
        """
        let facts = try FactsAnswer.validate(json, kind: .lease, today: today)
        #expect(facts.amount("rent") == Amount(minor: 145050, currency: "EUR"))
        #expect(facts.amount("deposit") == nil)
        #expect(facts.amount("extraCosts") == nil)
        #expect(facts.number("sizeSquareMetres") == 72)
        #expect(facts.number("rooms") == nil)
        #expect(facts.period("noticePeriod") == FactPeriod(count: 3, unit: .month))
        #expect(facts.thing == nil)
    }

    @Test func notJSONOrNoFieldsIsAskedAgain() {
        #expect(throws: FactsAnswerError(problem: "the answer is not a JSON object")) {
            try FactsAnswer.validate("Here are the facts", kind: .insurance, today: today)
        }
        #expect(throws: FactsAnswerError(problem: "fields must be an object")) {
            try FactsAnswer.validate("{\"thing\": null, \"extra\": []}", kind: .insurance, today: today)
        }
        #expect(throws: FactsAnswerError(problem: "fields must be an object")) {
            try FactsAnswer.validate("{\"thing\": null, \"fields\": [], \"extra\": []}", kind: .insurance, today: today)
        }
    }
}
