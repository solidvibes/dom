@testable import DomSorting
import Testing

struct LetterAmountsTests {
    @Test func findsAPrintedAmount() {
        for text in ["Total 1.234,56", "Total 1234,56", "Total 1,234.56", "Total 1 234,56", "Summe: 1.234,56 EUR"] {
            #expect(LetterAmounts.mentions(minor: 123_456, in: text), "\(text)")
        }
        for text in ["389,00 EUR", "€ 389", "389 €", "389,-", "EUR 389", "389.00", "Betrag: 389 Euro"] {
            #expect(LetterAmounts.mentions(minor: 38_900, in: text), "\(text)")
        }
    }

    @Test func ignoresOtherNumbers() {
        for text in ["Hausnummer 389", "Kunde 1389,00", "Total 389,50", "Ref 3890", "38.900"] {
            #expect(!LetterAmounts.mentions(minor: 38_900, in: text), "\(text)")
        }
        #expect(!LetterAmounts.mentions(minor: 8_420, in: "Please pay by 15.11.2026."))
    }
}
