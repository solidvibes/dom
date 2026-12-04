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

    @Test func officeKeywordsReadTheirKind() {
        let cases: [(String, String, String, AccountNumberKind)] = [
            ("Steuernummer: 12/345/67890", "12/345/67890", "1234567890", .taxNumber),
            ("St.-Nr. 123/456/78901", "123/456/78901", "12345678901", .taxNumber),
            ("Steuer-Nr.: 2893081508152", "2893081508152", "2893081508152", .taxNumber),
            ("Ihre Steuer-ID: 86 095 742 719", "86 095 742 719", "86095742719", .taxID),
            ("Identifikationsnummer 86095742719", "86095742719", "86095742719", .taxID),
            ("Steuerliche Identifikationsnummer: 12 345 678 901", "12 345 678 901", "12345678901", .taxID),
            ("Aktenzeichen: 123/26-45", "123/26-45", "1232645", .reference),
            ("Az.: AB-2026-12345", "AB-2026-12345", "ab202612345", .reference),
            ("Geschäftszeichen 4711.12/2026", "4711.12/2026", "4711122026", .reference),
            ("Rentenversicherungsnummer: 12 150385 M 123", "12 150385 M 123", "12150385m123", .pension),
            ("Versicherungsnummer 12150385M123", "12150385M123", "12150385m123", .pension),
        ]
        for (text, shown, normalised, kind) in cases {
            #expect(AccountNumbers.find(in: text) == [.init(shown: shown, normalised: normalised, kind: kind)], "\(text)")
        }
    }

    @Test func aPlainVersicherungsnummerStaysAPolicyUnlessItIsAPensionNumber() {
        #expect(AccountNumbers.find(in: "Versicherungsnummer: 40-112-993").map(\.kind) == [.policy])
        #expect(AccountNumbers.find(in: "Versicherungsnummer: 12 150385 M 123").map(\.kind) == [.pension])
    }

    @Test func officeNumbersWithTheWrongShapeReadNothing() {
        #expect(numbers("Steuernummer: 12/34/567") == [])
        #expect(numbers("Steuernummer: 01.01.2026") == [])
        #expect(numbers("Steuernummer: 030 1234567") == [])
        #expect(numbers("Steuernummer: 12345678901234") == [])
        #expect(numbers("Steuernummer: 10115 Berlin") == [])
        #expect(numbers("Steuer-ID: 1234567890") == [])
        #expect(numbers("Steuer-ID: 123456789012") == [])
        #expect(numbers("Steuer-ID: DE89 3704 0044 0532 0130 00") == [])
        #expect(numbers("Steuer-ID: +49 30 1234567") == [])
        #expect(numbers("Rentenversicherungsnummer: 12 150385 123") == [])
        #expect(numbers("Rentenversicherungsnummer: 40-112-993") == [])
        #expect(numbers("Azure Konto 12345") == [])
        #expect(numbers("Aktenzeichen: Antrag") == [])
        #expect(numbers("Aktenzeichen: 01.01.2026") == [])
    }

    @Test func aTaxNumberIsFoundWhereTheNumberIsOnTheNextLine() {
        #expect(numbers("Steuernummer\n12/345/67890\nFinanzamt") == ["12/345/67890"])
    }

    @Test func officeNumbersMatchAKnownNumberInAnyTypedSpacing() {
        #expect(AccountNumbers.matches(["12345678901"], in: "Steuer-ID 12 345 678 901").count == 1)
        #expect(AccountNumbers.matches(["1234567890"], in: "Steuernummer 12/345/67890") == ["1234567890"])
        #expect(AccountNumbers.matches(["1234567890"], in: "Steuernummer 112/345/67890").isEmpty)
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
