@testable import DomCore
import Foundation
import Testing

struct FactRulesTests {
    let today = Day(year: 2026, month: 11, day: 29)!

    @Test func textIsCleanedAndCapped() {
        #expect(FactRules.text(" Kestrel\u{0}\n  Versicherung\t") == "Kestrel Versicherung")
        #expect(FactRules.text(String(repeating: "a", count: 80))?.count == 60)
        #expect(FactRules.text(" \n ") == nil)
        #expect(FactRules.thing(String(repeating: "b", count: 70))?.count == 60)
    }

    @Test func datesOutOfRangeAreDropped() {
        #expect(FactRules.day(Day(year: 1949, month: 12, day: 31)!, today: today) == nil)
        #expect(FactRules.day(Day(year: 1950, month: 1, day: 1)!, today: today) == Day(year: 1950, month: 1, day: 1))
        #expect(FactRules.day(Day(year: 2056, month: 11, day: 29)!, today: today) == Day(year: 2056, month: 11, day: 29))
        #expect(FactRules.day(Day(year: 2056, month: 11, day: 30)!, today: today) == nil)
    }

    @Test func amounts() {
        #expect(FactRules.amount(Amount(minor: 61200, currency: " eur")) == Amount(minor: 61200, currency: "EUR"))
        #expect(FactRules.amount(Amount(minor: -1, currency: "EUR")) == nil)
        #expect(FactRules.amount(Amount(minor: 1_000_000_000, currency: "EUR")) == nil)
        #expect(FactRules.amount(Amount(minor: 100, currency: "EURO")) == nil)
        #expect(FactRules.amount(Amount(minor: 100, currency: "€")) == nil)
    }

    @Test func periods() {
        #expect(FactRules.period(FactPeriod(count: 0, unit: .month)) == nil)
        #expect(FactRules.period(FactPeriod(count: 37, unit: .month)) == nil)
        #expect(FactRules.period(FactPeriod(count: 36, unit: .month)) == FactPeriod(count: 36, unit: .month))
    }

    @Test func numbers() {
        #expect(FactRules.number(72) == 72)
        #expect(FactRules.number(0) == nil)
        #expect(FactRules.number(.infinity) == nil)
        #expect(FactRules.number(1_000_000) == nil)
    }

    @Test func aFourthExtraFactIsDropped() {
        let extra = (1...4).map { ExtraFact(label: "Label \($0)", value: "Value \($0)") }
            + [ExtraFact(label: "", value: "No label")]
        #expect(FactRules.extra(extra).map(\.label) == ["Label 1", "Label 2", "Label 3"])
        #expect(FactRules.extra([ExtraFact(label: String(repeating: "l", count: 40), value: "v")]).first?.label.count == 30)
        #expect(FactRules.extra([ExtraFact(label: " ", value: "v"), ExtraFact(label: "Parking space", value: "no. 14")])
            == [ExtraFact(label: "Parking space", value: "no. 14")])
    }

    @Test func cleanedDropsBadFieldsAndKeepsUnknownKeys() {
        var facts = Facts(kind: .insurance, thing: "  VW Golf\n· K-AB 1234 ", extra: [ExtraFact(label: "Parking", value: " no. 14 ")])
        facts["insurer"] = .text(" Kestrel ")
        facts["end"] = .day(Day(year: 2099, month: 1, day: 1)!)
        facts["noticePeriod"] = .period(FactPeriod(count: 0, unit: .month))
        facts.fields["costPerYear"] = .string("612 EUR")
        facts.fields["roadsideAssistance"] = .bool(true)

        let cleaned = FactRules.cleaned(facts, today: today)
        #expect(cleaned.thing == "VW Golf · K-AB 1234")
        #expect(cleaned.extra == [ExtraFact(label: "Parking", value: "no. 14")])
        #expect(cleaned.fields == ["insurer": .string("Kestrel"), "roadsideAssistance": .bool(true)])
    }
}
