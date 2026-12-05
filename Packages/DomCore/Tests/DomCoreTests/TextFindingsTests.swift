@testable import DomCore
import Foundation
import Testing

/// Made-up letters; the IBANs are published test numbers.
struct TextFindingsTests {
    let today = Day(year: 2026, month: 12, day: 5)!
    let bill = """
        Lichtwerke GmbH · Am Markt 3 · 12345 Musterstadt
        Rechnung Nr. 2026-0815
        Rechnungsbetrag: 84,20 €
        zahlbar bis 17.12.2026
        Empfänger: Lichtwerke GmbH
        IBAN: DE89 3704 0044 0532 0130 00
        """
    let decision = """
        Finanzamt Musterstadt
        Bescheid für 2025 über Einkommensteuer
        Rechtsbehelfsbelehrung: Gegen diesen Bescheid kann innerhalb eines Monats nach Bekanntgabe Einspruch eingelegt werden.
        """

    func find(_ text: String, _ second: SecondReading? = nil, scanDay: Day? = nil) -> TextFindings {
        TextFindings.find(text: text, second: second, scanDay: scanDay, today: today)
    }

    @Test func readsABill() {
        let found = find(bill)
        #expect(found.total == Amount(minor: 8_420, currency: "EUR"))
        #expect(found.payBy == Day(year: 2026, month: 12, day: 17))
        #expect(found.payment == PaymentDetails(iban: "DE89370400440532013000", recipient: "Lichtwerke GmbH"))
        #expect(found.objectBy == nil)
    }

    @Test func theOwnTextWinsOverVision() {
        let second = SecondReading(vision: "Rechnungsbetrag: 94,20 €\nzahlbar bis 19.12.2026\nVerwendungszweck: RE-9")
        let found = find(bill + "\nVerwendungszweck: RE-2026-0815", second)
        #expect(found.total?.minor == 8_420)
        #expect(found.payBy == Day(year: 2026, month: 12, day: 17))
        #expect(found.payment?.reference == "RE-2026-0815")
    }

    @Test func visionFillsWhatTheTextLacks() {
        let second = SecondReading(vision: "Verwendungszweck: RE-2026-0815\nGesamtbetrag 84,20 EUR\nfällig am 17.12.2026")
        let found = find("Lichtwerke GmbH\nIBAN: DE89 3704 0044 0532 0130 00", second)
        #expect(found.payment?.reference == "RE-2026-0815")
        #expect(found.total == Amount(minor: 8_420, currency: "EUR"))
        #expect(found.payBy == Day(year: 2026, month: 12, day: 17))
    }

    @Test func aRunnerUpFixesAChecksumFailingIBAN() {
        let found = find("Rechnungsbetrag: 84,20 €\nIBAN: DE89 3704 0044 0532 0130 08", SecondReading(runnerUps: ["IBAN: DE89 3704 0044 0532 0130 00"]))
        #expect(found.payment?.iban == "DE89370400440532013000")
    }

    @Test func theOwnersOwnIBANMisreadByARunnerUpOrVisionIsNotWhereToPay() {
        let text = "Rechnungsbetrag: 84,20 €\nIhre IBAN: GB82 WEST 1234 5698 7654 32"
        #expect(find(text, SecondReading(runnerUps: ["lhre IBAN: GB82 WEST 1234 5698 7654 32"])).payment == nil)
        #expect(find(text, SecondReading(vision: "lhre IBAN: GB82 WEST 1234 5698 7654 32")).payment == nil)
        let bill = text + "\nIBAN: DE89 3704 0044 0532 0130 00"
        #expect(find(bill, SecondReading(vision: "lhre IBAN: GB82 WEST 1234 5698 7654 32\nIBAN: DE89 3704 0044 0532 0130 00")).payment?.readingsDiffer == nil)
    }

    @Test func aRunnerUpNeverSetsADateATotalOrAReference() {
        let second = SecondReading(runnerUps: ["Rechnungsbetrag 84,20 EUR", "zahlbar bis 17.12.2026", "Kassenzeichen 5.1234.567890.1"])
        let found = find("IBAN: DE89 3704 0044 0532 0130 00\nVielen Dank.", second)
        #expect(found.total == nil)
        #expect(found.payBy == nil)
        #expect(found.payment?.reference == nil)
        let decision = find(self.decision.replacingOccurrences(of: "innerhalb eines Monats", with: "fristgerecht"),
                            SecondReading(runnerUps: ["innerhalb eines Monats"]), scanDay: today)
        #expect(decision.objectBy == nil)
    }

    @Test func aRunnerUpNeverConfirmsAMention() {
        let runnerUps = SecondReading(runnerUps: ["84,20 EUR", "17.12.2026"])
        let day = Day(year: 2026, month: 12, day: 17)!
        #expect(!TextFindings.mentions(minor: 8_420, in: "Vielen Dank.", second: runnerUps))
        #expect(!TextFindings.mentions(day, in: "Vielen Dank.", second: runnerUps))
        let vision = SecondReading(vision: "84,20 EUR bis 17.12.2026")
        #expect(TextFindings.mentions(minor: 8_420, in: "Vielen Dank.", second: vision))
        #expect(TextFindings.mentions(day, in: "Vielen Dank.", second: vision))
        #expect(TextFindings.mentions(minor: 8_420, in: "84,20 €", second: nil))
        #expect(TextFindings.mentions(day, in: "bis 17.12.2026", second: nil))
    }

    @Test func twoValidDifferingIBANsDisagree() {
        let found = find(bill, SecondReading(vision: "IBAN: DE02 1203 0000 0000 2020 51"))
        #expect(found.payment?.iban == "DE89370400440532013000")
        #expect(found.payment?.readingsDiffer == true)
    }

    @Test func differingReferencesAndTotalsDontDisagree() {
        let found = find(bill + "\nVerwendungszweck: RE-1", SecondReading(vision: "Verwendungszweck: RE-7\nRechnungsbetrag: 8,42 €\nIBAN: DE89 3704 0044 0532 0130 00"))
        #expect(found.payment?.readingsDiffer == nil)
    }

    @Test func aFooterIBANAloneIsNoBill() {
        let found = find("Kestrel Versicherung AG\nIhr Vertrag 40 112 993\nBankverbindung: IBAN DE89 3704 0044 0532 0130 00")
        #expect(found.payment?.iban == "DE89370400440532013000")
        #expect(found.total == nil)
        #expect(found.payBy == nil)
    }

    @Test func totalsAndPayByDatesByTheirLabels() {
        #expect(find("Gesamtbetrag\n1.234,56 EUR").total == Amount(minor: 123_456, currency: "EUR"))
        #expect(find("Amount due: $1,234.56").total == Amount(minor: 123_456, currency: "USD"))
        #expect(find("Balance due £ 40.00").total == Amount(minor: 4_000, currency: "GBP"))
        #expect(find("Zu zahlen: 84,20 Euro").total == Amount(minor: 8_420, currency: "EUR"))
        #expect(find("Rechnungsbetrag (inkl. 19 % MwSt.): 84,20 €").total?.minor == 8_420)
        #expect(find("Offener Betrag: 12,00\nSumme 12,00 EUR").total == Amount(minor: 1_200, currency: "EUR"))
        #expect(find("Please pay by December 17, 2026").payBy == Day(year: 2026, month: 12, day: 17))
        #expect(find("Due date: 2026-12-17").payBy == Day(year: 2026, month: 12, day: 17))
        #expect(find("Zahlungsziel: 17. Dezember 2026").payBy == Day(year: 2026, month: 12, day: 17))
        #expect(find("Payable by 17.12.26").payBy == Day(year: 2026, month: 12, day: 17))
    }

    @Test func noTotalOrDateWithoutALabelOrAClearValue() {
        for text in [
            "Bitte zahlen Sie 84,20 € bis zum 17.12.2026.", "Rechnungsbetrag 84", "Der Betrag ist bis 17.12.2026 zu zahlen.",
            "Rechnungsbetrag: siehe Anlage", "Gesamtbetrag 0,00 €", "Amount due 15 DEC 2026\nTotal 99,00 EUR",
        ] {
            #expect(find(text).total == nil, "\(text)")
        }
        #expect(find("Zahlungsziel: 14 Tage").payBy == nil)
        #expect(find("zahlbar bis 17.12.").payBy == nil)
        #expect(find("zahlbar bis 17.12.2099").payBy == nil, "Further than five years out is a misread")
        #expect(find("Rechnungsbetrag: 84,20").total == nil, "No currency anywhere: nothing early")
    }

    @Test func objectByCountsFromTheScanDay() {
        let scanDay = Day(year: 2026, month: 12, day: 1)!
        #expect(find(decision, scanDay: scanDay).objectBy == Day(year: 2027, month: 1, day: 1))
        #expect(find("Finanzamt Musterstadt", SecondReading(vision: decision), scanDay: scanDay).objectBy == Day(year: 2027, month: 1, day: 1))
        #expect(find(decision).objectBy == nil, "No scan day, no deadline")
    }

    @Test func objectByIsHiddenForABill() {
        let scanDay = Day(year: 2026, month: 12, day: 1)!
        #expect(find(decision + "\nZu zahlen: 412,00 €", scanDay: scanDay).objectBy == nil)
        #expect(find(decision + "\nfällig am 4.1.2027", scanDay: scanDay).objectBy == nil)
    }

    @Test func aPastDeadlineIsNone() {
        #expect(find(decision, scanDay: Day(year: 2026, month: 10, day: 1)!).objectBy == nil)
        #expect(find(decision, scanDay: Day(year: 2026, month: 11, day: 5)!).objectBy == today, "The last day is still shown")
    }

    @Test func onlyALabelledRecipient() {
        #expect(find("Lichtwerke GmbH\nRechnungsbetrag: 84,20 €\nIBAN DE89 3704 0044 0532 0130 00").payment?.recipient == nil)
        #expect(find("Kontoinhaber: Lichtwerke GmbH\nIBAN DE89 3704 0044 0532 0130 00").payment?.recipient == "Lichtwerke GmbH")
        #expect(find("Account holder: Juniper Energy Ltd\nIBAN GB82 WEST 1234 5698 7654 32").payment?.recipient == "Juniper Energy Ltd")
    }

    // MARK: Scan day

    let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    func date(_ day: Day) -> Date { utc.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: 12))! }

    @Test func theMacTakesARecentScansCreationDay() {
        let created = Day(year: 2026, month: 12, day: 2)!
        let scanDay = TextFindings.scanDay(fileCreated: date(created), letterDate: Day(year: 2026, month: 11, day: 28)!, addedAt: date(today), calendar: utc)
        #expect(scanDay == created)
        #expect(TextFindings.scanDay(fileCreated: date(created), letterDate: nil, addedAt: date(today), calendar: utc) == created)
    }

    @Test func theMacTakesWhenItSawTheFileOtherwise() {
        let letterDate = Day(year: 2026, month: 11, day: 28)!
        #expect(TextFindings.scanDay(fileCreated: date(Day(year: 2026, month: 3, day: 1)!), letterDate: nil, addedAt: date(today), calendar: utc) == today,
                "An old file copied into Inbox")
        #expect(TextFindings.scanDay(fileCreated: date(Day(year: 2026, month: 11, day: 27)!), letterDate: letterDate, addedAt: date(today), calendar: utc) == today,
                "Made before the letter's date")
        #expect(TextFindings.scanDay(fileCreated: date(Day(year: 2026, month: 12, day: 7)!), letterDate: nil, addedAt: date(today), calendar: utc) == today,
                "Made after the Mac saw it")
        #expect(TextFindings.scanDay(fileCreated: nil, letterDate: letterDate, addedAt: date(today), calendar: utc) == today)
        #expect(TextFindings.scanDay(fileCreated: date(Day(year: 2026, month: 11, day: 21)!), letterDate: nil, addedAt: date(today), calendar: utc) == Day(year: 2026, month: 11, day: 21),
                "14 days before is still recent")
    }

    @Test func theIPhoneOnlyTakesARecentCreationDay() {
        #expect(TextFindings.scanDay(fileCreated: date(Day(year: 2026, month: 12, day: 3)!), today: today, calendar: utc) == Day(year: 2026, month: 12, day: 3))
        #expect(TextFindings.scanDay(fileCreated: date(Day(year: 2026, month: 11, day: 21)!), today: today, calendar: utc) == Day(year: 2026, month: 11, day: 21))
        #expect(TextFindings.scanDay(fileCreated: date(Day(year: 2026, month: 11, day: 20)!), today: today, calendar: utc) == nil)
        #expect(TextFindings.scanDay(fileCreated: date(Day(year: 2026, month: 12, day: 6)!), today: today, calendar: utc) == nil)
        #expect(TextFindings.scanDay(fileCreated: nil, today: today, calendar: utc) == nil)
    }
}
