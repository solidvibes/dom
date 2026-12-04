import DomCore
import Testing

struct LetterObjectionTests {
    @Test func readsTheTimeToObjectFromADecision() {
        let tax = """
            Bescheid für 2025 über Einkommensteuer
            Festgesetzt werden 1.234,00 €.
            Rechtsbehelfsbelehrung
            Gegen diesen Bescheid kann innerhalb eines Monats nach Bekanntgabe Einspruch eingelegt werden.
            """
        #expect(LetterObjection.period(in: tax) == FactPeriod(count: 1, unit: .month))
        let benefit = "Widerspruchsbescheid. Gegen diese Entscheidung können Sie binnen zwei Wochen Widerspruch erheben."
        #expect(LetterObjection.period(in: benefit) == FactPeriod(count: 2, unit: .week))
        let english = "Decision on your application. If you disagree, you may object within 30 days of this notice."
        #expect(LetterObjection.period(in: english) == FactPeriod(count: 30, unit: .day))
    }

    @Test func noTimeToObjectWithoutADecisionOrANotice() {
        #expect(LetterObjection.period(in: "Rechnung. Bitte zahlen Sie innerhalb von 14 Tagen.") == nil)
        #expect(LetterObjection.period(in: "Bescheid. Bitte zahlen Sie innerhalb von 14 Tagen.") == nil, "No remedy word")
        #expect(LetterObjection.period(in: "Bescheid über Ihren Antrag. Einspruch ist möglich.") == nil, "No period")
        let far = "Bescheid. Einspruch ist möglich." + String(repeating: " Text", count: 200) + " Zahlung innerhalb von 14 Tagen."
        #expect(LetterObjection.period(in: far) == nil, "The period must be near the remedy notice")
    }
}
