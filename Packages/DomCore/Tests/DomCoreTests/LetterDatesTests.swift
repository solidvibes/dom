@testable import DomCore
import Testing

struct LetterDatesTests {
    let due = Day(year: 2026, month: 12, day: 17)!

    @Test func findsAPrintedDate() {
        for text in [
            "Please pay by 17.12.2026.", "Zahlbar bis 17.12.26", "due 12/17/2026", "Due date: 2026-12-17", "bis zum 17.12. zahlen",
            "by 17 December 2026", "by December 17th", "bis 17. Dezember", "until 17 Dec.", "Fällig am 17. Dez. 2026",
        ] {
            #expect(LetterDates.mentions(due, in: text), "\(text)")
        }
    }

    @Test func ignoresOtherDates() {
        for text in ["Letter of 17.11.2026", "Invoice 2017-12-01", "Customer 117.12.2026", "by 7 December", "Ref 1712"] {
            #expect(!LetterDates.mentions(due, in: text), "\(text)")
        }
    }

    @Test func findsAPrintedTimeToAct() {
        #expect(LetterDates.mentions(FactPeriod(count: 30, unit: .day), in: "Please pay within 30 days."))
        #expect(LetterDates.mentions(FactPeriod(count: 14, unit: .day), in: "innerhalb von 14 Tagen"))
        #expect(LetterDates.mentions(FactPeriod(count: 30, unit: .day), in: "a 30-day payment term"))
        #expect(LetterDates.mentions(FactPeriod(count: 2, unit: .week), in: "binnen zwei Wochen"))
        #expect(LetterDates.mentions(FactPeriod(count: 1, unit: .month), in: "within one month"))
        #expect(LetterDates.mentions(FactPeriod(count: 1, unit: .month), in: "innerhalb eines Monats nach Bekanntgabe"))
        #expect(!LetterDates.mentions(FactPeriod(count: 30, unit: .day), in: "Thank you for your order of 30 November."))
        #expect(!LetterDates.mentions(FactPeriod(count: 30, unit: .day), in: "within 130 days"))
        #expect(!LetterDates.mentions(FactPeriod(count: 14, unit: .day), in: "within 14 weeks"))
    }
}
