@testable import DomCore
import Foundation
import Testing

struct FactRulesTests {
    let today = Day(year: 2026, month: 11, day: 29)!

    @Test func textIsCleanedAndCapped() {
        #expect(FactRules.text(" Kestrel\u{0}\n  Versicherung\t") == "Kestrel Versicherung")
        #expect(FactRules.text(String(repeating: "a", count: 80))?.count == 60)
        #expect(FactRules.text(" \n ") == nil)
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
}
