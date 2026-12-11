@testable import DomCore
import Testing

struct OldPaperTests {
    let today = Day(year: 2026, month: 12, day: 8)!
    let fallback = Day(year: 2026, month: 12, day: 1)!

    @Test func theModelsDateCountsOnlyWhenPrintedWithItsYear() {
        let model = Day(year: 2024, month: 12, day: 17)
        let text = "Datum: 17. Dezember 2026\nFrist bis 17.12."
        #expect(OldPaper.letterDate(model: model, text: text, second: nil, fallback: fallback) == Day(year: 2026, month: 12, day: 17))
        #expect(OldPaper.letterDate(model: model, text: "Bescheid vom 17.12.2024", second: nil, fallback: fallback) == model)
        #expect(OldPaper.letterDate(model: model, text: "Frist bis 17.12.", second: nil, fallback: fallback) == fallback)
    }

    @Test func noPrintedDateFallsBackToTheFileDate() {
        #expect(OldPaper.letterDate(model: nil, text: "Hello", second: nil, fallback: fallback) == fallback)
        let vision = SecondReading(vision: "Datum 03.05.2022")
        #expect(OldPaper.letterDate(model: nil, text: "Hello", second: vision, fallback: fallback) == Day(year: 2022, month: 5, day: 3))
    }

    @Test func oldMeansBeforeTodayMinusOneYear() {
        #expect(!OldPaper.isOld(Day(year: 2025, month: 12, day: 8)!, today: today))
        #expect(OldPaper.isOld(Day(year: 2025, month: 12, day: 7)!, today: today))
    }

    @Test func aDeadlineStillAheadKeepsTheToDo() {
        #expect(OldPaper.keepsDeadline(today, today: today))
        #expect(!OldPaper.keepsDeadline(today.adding(days: -1), today: today))
        #expect(!OldPaper.keepsDeadline(nil, today: today))
    }

    @Test func oldFindingsLoseTheObjectionAndAPastPayBy() {
        let amount = Amount(minor: 8420, currency: "EUR")
        var findings = TextFindings(payment: nil, total: amount, payBy: today.adding(days: -3), objectBy: today.adding(days: 20))
        #expect(findings.forOldPaper(today: today) == TextFindings(payment: nil, total: nil, payBy: nil, objectBy: nil))
        findings.payBy = today.adding(days: 3)
        #expect(findings.forOldPaper(today: today) == TextFindings(payment: nil, total: amount, payBy: today.adding(days: 3), objectBy: nil))
    }
}
