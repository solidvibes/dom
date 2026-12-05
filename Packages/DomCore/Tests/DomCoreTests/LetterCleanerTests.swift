@testable import DomCore
import Testing

/// Made-up values only.
struct LetterCleanerTests {
    static func clean(_ text: String, _ known: KnownDetails = KnownDetails()) -> String {
        LetterCleaner.clean(text, known: known).text
    }

    // MARK: Ranges

    @Test func anEarlierRangeWinsAndAnOverlapIsDropped() {
        let text = "abc def ghi"
        var ranges = Ranges(text)
        let first = ranges.add(text.range(of: "def")!, .name)
        let overlapping = ranges.add(text.range(of: "c de")!, .number)
        let last = ranges.add(text.range(of: "ghi")!, .number)
        #expect(first && !overlapping && last)
        #expect(ranges.cleaned().text == "abc [NAME 1] [NUMBER 1]")
    }

    @Test func rangesLoseTheirOuterWhiteSpace() {
        let text = "a  b  c"
        var ranges = Ranges(text)
        ranges.add(text.range(of: " b ")!, .name)
        let blank = ranges.add(text.range(of: "  ")!, .name)
        #expect(ranges.cleaned().text == "a  [NAME 1]  c")
        #expect(!blank)
    }

    @Test func theSameValueGetsTheSamePlaceholderAndNumbersCountPerKind() {
        let text = "x DE89 3704 y de8937040044053201300 z Alex q DE89 3704"
        var ranges = Ranges(text)
        ranges.add(text.range(of: "DE89 3704 y")!.lowerBound..<text.range(of: " y")!.lowerBound, .iban)
        ranges.add(text.range(of: "de8937040044053201300")!, .iban)
        ranges.add(text.range(of: "Alex")!, .name)
        ranges.add(text.range(of: "DE89 3704", options: .backwards)!, .iban)
        let cleaned = ranges.cleaned()
        #expect(cleaned.text == "x [IBAN 1] y [IBAN 2] z [NAME 1] q [IBAN 1]")
        #expect(cleaned.swaps.map(\.placeholder) == ["[IBAN 1]", "[IBAN 2]", "[NAME 1]"])
    }

    @Test func sameValueIgnoresSpacesAndCase() {
        let cleaned = LetterCleaner.clean("IBAN DE89 3704 0044 0532 0130 00 und DE89370400440532013000.", known: KnownDetails())
        #expect(cleaned.text == "IBAN [IBAN 1] und [IBAN 1].")
        #expect(cleaned.swaps == [Swap(kind: .iban, placeholder: "[IBAN 1]", original: "DE89 3704 0044 0532 0130 00")])
    }

    // MARK: Restore

    @Test func restorePutsTheOriginalsBack() {
        let cleaned = LetterCleaner.clean("Sehr geehrte Frau Example, Ihre IBAN DE89 3704 0044 0532 0130 00.", known: KnownDetails())
        #expect(cleaned.restore("Frau [NAME 1] pays from [IBAN 1].") == "Frau Example pays from DE89 3704 0044 0532 0130 00.")
    }

    @Test func restoreLeavesUnknownPlaceholders() {
        let cleaned = CleanedLetter(text: "[NAME 1]", swaps: [Swap(kind: .name, placeholder: "[NAME 1]", original: "Alex")])
        #expect(cleaned.restore("[NAME 1], [NAME 2], [IBAN 1], [name 1]") == "Alex, [NAME 2], [IBAN 1], [name 1]")
    }

    @Test func restoreRunsOnce() {
        let cleaned = CleanedLetter(text: "", swaps: [
            Swap(kind: .number, placeholder: "[NUMBER 1]", original: "[NUMBER 2]"),
            Swap(kind: .number, placeholder: "[NUMBER 2]", original: "4711"),
        ])
        #expect(cleaned.restore("[NUMBER 1] and [NUMBER 2]") == "[NUMBER 2] and 4711")
    }

    @Test func summaryCountsTheKinds() {
        let cleaned = LetterCleaner.clean(
            "Herrn Alex Example\nSehr geehrter Herr Sample,\nMusterstraße 12\nIBAN DE89 3704 0044 0532 0130 00", known: KnownDetails()
        )
        #expect(cleaned.summary == "2 names, 1 address, 1 IBAN")
        #expect(LetterCleaner.clean("Nothing here.", known: KnownDetails()).summary == "")
    }

    // MARK: What stays

    @Test func theSenderDatesAndAmountsStay() {
        let text = "Kontoinhaber: Beispiel Energie GmbH\nRechnungsbetrag 1.234,56 EUR, fällig am 15.12.2026; Abschlag 125.000 EUR ab 2026-01-01."
        #expect(Self.clean(text, KnownDetails(keep: ["Beispiel Energie GmbH"])) == text)
    }

    @Test func greetingsThatAreNotNamesStay() {
        let text = "Sehr geehrte Damen und Herren,\nLiebe Kundin, lieber Kunde,\nDear Customer,\nLiebe Grüße"
        #expect(Self.clean(text) == text)
    }

    @Test func aLabelInASentenceHidesNothing() {
        let text = "Ihre Kundennummer finden Sie oben rechts."
        #expect(Self.clean(text) == text)
    }

    // MARK: Finders

    @Test func ibanIsHiddenWhateverItsChecksum() {
        #expect(Self.clean("Konto DE89 3704 0044 0532 0130 01 bei") == "Konto [IBAN 1] bei")
        #expect(Self.clean("IBAN DE89 3704 0044 0532 0130 00 BIC EXMPDEFF") == "IBAN [IBAN 1] BIC [BIC 1]")
        #expect(Self.clean("Zählpunkt DE0001234567890000000000000012345") == "Zählpunkt [NUMBER 1]")
    }

    @Test func bicNeedsItsLabel() {
        #expect(Self.clean("SWIFT-Code: EXMPDEFFXXX") == "SWIFT-Code: [BIC 1]")
        #expect(Self.clean("EXMPDEFFXXX") == "EXMPDEFFXXX")
    }

    @Test func emailAndPhone() {
        #expect(Self.clean("alex.example@example.com") == "[EMAIL 1]")
        #expect(Self.clean("Tel.: 089 / 12 34 56") == "Tel.: [PHONE 1]")
        #expect(Self.clean("Rufen Sie 0151 2345678 an") == "Rufen Sie [PHONE 1] an")
        #expect(Self.clean("+49 30 1234567") == "[PHONE 1]")
    }

    @Test func onlyABirthDateIsHidden() {
        #expect(Self.clean("geboren am 15.03.1985, Brief vom 02.12.2026") == "geboren am [BIRTH DATE 1], Brief vom 02.12.2026")
        #expect(Self.clean("DOB: March 15, 1985") == "DOB: [BIRTH DATE 1]")
        #expect(Self.clean("Alex (*15.03.1985)") == "Alex (*[BIRTH DATE 1])")
    }

    @Test func aLabelledNumberIsHiddenLooselyAndEverywhere() {
        #expect(Self.clean("Kd.-Nr. 4711, Tarif 4711") == "Kd.-Nr. [NUMBER 1], Tarif [NUMBER 1]")
        #expect(Self.clean("Kundennummer\n12345") == "Kundennummer\n[NUMBER 1]")
        #expect(Self.clean("Az.: 2 C 123/24 bitte angeben") == "Az.: [NUMBER 1] bitte angeben")
        #expect(Self.clean("Steuer-ID: 12 345 678 901  Datum") == "Steuer-ID: [TAX ID 1]  Datum")
        #expect(Self.clean("St.-Nr. 143/123/45678") == "St.-Nr. [TAX NUMBER 1]")
        #expect(Self.clean("Zaehlernummer: 1EMH0012345678") == "Zaehlernummer: [NUMBER 1]")
    }

    @Test func knownNamesInEverySpelling() {
        let known = KnownDetails(names: ["Jörg von Müller-Beispiel"])
        #expect(Self.clean("Herrn Joerg von Mueller-Beispiel", known) == "Herrn [NAME 1]")
        #expect(Self.clean("Lieber Jörg, Familie Beispiel, von Müller", known) == "Lieber [NAME 1], Familie [NAME 2], von [NAME 3]")
        #expect(Set(LetterCleaner.nameParts("Max von Example")) == ["Max von Example", "Max", "von Example", "Example"])
    }

    @Test func knownAddressesInEverySpelling() {
        let known = KnownDetails(addresses: ["Musterstraße 12, 80331 München"])
        #expect(Self.clean("Musterstr. 12\n80331 München", known) == "[ADDRESS 1]")
        #expect(Self.clean("wohnhaft Musterstrasse 12.", known) == "wohnhaft [ADDRESS 1].")
    }

    @Test func aPostcodeLineJoinsTheStreetAboveIt() {
        let top = String(repeating: "Text\n", count: 20)
        #expect(Self.clean(top + "Musterweg 3\n80331 München") == top + "[ADDRESS 1]")
        #expect(Self.clean("Am 15. Mai 2026 im Jahr 2026") == "Am 15. Mai 2026 im Jahr 2026")
    }

    @Test func theCatchAllHidesLongDigitRuns() {
        #expect(Self.clean("Vorgang 12 34 56 78") == "Vorgang [NUMBER 1]")
        #expect(Self.clean("Vorgang X-123456/7") == "Vorgang [NUMBER 1]")
        #expect(Self.clean("Vorgang 12345, Rate 123.456,78") == "Vorgang 12345, Rate 123.456,78")
    }

    @Test func anIBANPrintedWithWideSpacesOrHyphensIsHidden() {
        #expect(Self.clean("IBAN: DE89  3704  0044  0532  0130  00") == "IBAN: [IBAN 1]")
        #expect(Self.clean("IBAN DE89-3704-0044-0532-0130-00") == "IBAN [IBAN 1]")
        #expect(Self.clean("IBAN DE 89 3704 0044 0532 0130 00 BIC") == "IBAN [IBAN 1] BIC")
    }

    @Test func moreLabelsSalutationsAndStreets() {
        #expect(Self.clean("Ihre Versicherungs-Nr.: AB 123/45") == "Ihre Versicherungs-Nr.: [NUMBER 1]")
        #expect(Self.clean("Personalnummer: 12345") == "Personalnummer: [NUMBER 1]")
        #expect(Self.clean("Hello Alex Example,") == "Hello [NAME 1],")
        #expect(Self.clean("Hi Alex,") == "Hi [NAME 1],")
        #expect(Self.clean("Musterstr.12") == "[ADDRESS 1]")
    }
}
