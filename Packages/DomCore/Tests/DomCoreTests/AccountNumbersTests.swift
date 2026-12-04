@testable import DomCore
import Testing

struct AccountNumbersTests {
    func numbers(_ text: String) -> [String] {
        AccountNumbers.find(in: text).map(\.shown)
    }

    @Test func eachKeywordReadsItsKind() {
        let cases: [(String, AccountNumberKind)] = [
            ("Versicherungsschein-Nr.: 40-112-993", .policy), ("Versicherungsscheinnummer 40-112-993", .policy),
            ("Vers.-Nr. 40-112-993", .policy), ("Versicherungsnummer: 40-112-993", .policy),
            ("Policennummer 40-112-993", .policy), ("Police-Nr: 40-112-993", .policy), ("Policy number: 40-112-993", .policy),
            ("Mitgliedsnummer: 40-112-993", .member), ("Versichertennummer 40-112-993", .member),
            ("Krankenversichertennummer 40-112-993", .member), ("Member number 40-112-993", .member),
            ("Vertragsnummer: 40-112-993", .contract), ("Vertrags-Nr. 40-112-993", .contract), ("Contract number 40-112-993", .contract),
            ("Beitragsnummer 40-112-993", .contribution),
            ("Kundennummer: 40-112-993", .customer), ("Kunden-Nr. 40-112-993", .customer), ("Kd.-Nr.: 40-112-993", .customer),
            ("Vertragskonto 40-112-993", .customer), ("Customer number 40-112-993", .customer),
        ]
        for (text, kind) in cases {
            #expect(AccountNumbers.find(in: text) == [.init(shown: "40-112-993", normalised: "40112993", kind: kind)], "\(text)")
        }
    }

    @Test func keywordsIgnoreCaseAndAccents() {
        #expect(numbers("KUNDENNUMMER: 55 4411") == ["55 4411"])
        #expect(numbers("kundennummér: 554411") == ["554411"])
    }

    @Test func normalising() {
        #expect(AccountNumbers.normalised("40-112-993") == "40112993")
        #expect(AccountNumbers.normalised("KH 5521093") == "kh5521093")
    }

    @Test func tableLayoutsReadTheNextLine() {
        #expect(numbers("Versicherungsschein-Nr.\n40-112-993\nBeitrag") == ["40-112-993"])
        #expect(numbers("Kundennummer:  \n  KH 5521093") == ["KH 5521093"])
        #expect(numbers("Kundennummer Datum\n40-112-993") == [], "Something else on the line: no table")
    }

    @Test func aTokenStopsAtAWordTwoSpacesOrSixGroups() {
        #expect(numbers("Vertragsnummer: 12345 Bitte geben Sie sie an") == ["12345"])
        #expect(numbers("Vertragsnummer: 12345  98765") == ["12345"])
        #expect(numbers("Vertragsnummer: 1-2-3-4-5-6-7-8") == ["1-2-3-4-5-6"])
        #expect(numbers("Vertragsnummer: 40-112-993.") == ["40-112-993"])
        #expect(numbers("Policennummer AS-123-456") == ["AS-123-456"])
        #expect(numbers("Policennummer KH 5521093 vom 2026") == ["KH 5521093"])
        #expect(numbers("Policennummer: Nr. 5521093") == ["5521093"])
    }

    @Test func wordsDatesAndShortNumbersReadNothing() {
        #expect(numbers("Police vom 01.01.2026") == [])
        #expect(numbers("Policennummer vom 01.01.2026") == [])
        #expect(numbers("Vers.-Nr. 01.01.2026") == [])
        #expect(numbers("Vers.-Nr. 2026-01-31") == [])
        #expect(numbers("Kundennummer: 123") == [])
        #expect(numbers("Kundennummer: ABCD") == [])
        #expect(numbers("Kundennummer: ABCDE 12345") == [])
        #expect(numbers("No keyword here 40-112-993") == [])
        #expect(numbers("Kundennummer: " + String(repeating: "1", count: 31)) == [])
    }

    @Test func mostSpecificKindFirstAndOneNumberOnce() {
        let text = "Kundennummer: 7788991\nVersicherungsschein-Nr.: 40-112-993\nPolicennummer 40 112 993\nVertragsnummer 40112993"
        #expect(AccountNumbers.find(in: text).map(\.kind) == [.policy, .customer])
        #expect(AccountNumbers.find(in: text).map(\.normalised) == ["40112993", "7788991"])
    }

    @Test func spacingVariantsMatchAKnownNumber() {
        let text = "Beitrag für 40 112 993 und 40.112.993 sowie 40/112/993"
        #expect(AccountNumbers.matches(["40112993"], in: text) == ["40112993"])
        #expect(AccountNumbers.matches(["40112993"], in: "Nummer 4011 2993 bitte") == ["40112993"])
        #expect(AccountNumbers.matches(["kh5521093"], in: "Police KH 5521093") == ["kh5521093"])
    }

    @Test func aNumberInsideAnotherNumberOrAnIBANDoesNotMatch() {
        #expect(AccountNumbers.matches(["40112993"], in: "Nummer 140112993").isEmpty)
        #expect(AccountNumbers.matches(["40112993"], in: "Nummer 401129930").isEmpty)
        #expect(AccountNumbers.matches(["40112993"], in: "IBAN DE8937040044040112993").isEmpty)
        #expect(AccountNumbers.matches(["40112993"], in: "Nr. A40112993").isEmpty)
    }
}
