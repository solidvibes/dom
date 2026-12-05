@testable import DomCore
import Foundation
import Testing

/// Made-up letters; the IBANs are published test numbers.
struct PaymentDetailsTests {
    let bill = """
        Stadtwerke Musterstadt GmbH · Hauptstr. 1 · 12345 Musterstadt
        Rechnung
        Rechnungsnummer: RE-2026-1234 vom 28.10.2026
        Bitte überweisen Sie 84,20 € bis zum 15.11.2026.
        Empfänger: Stadtwerke Musterstadt GmbH
        IBAN: DE89 3704 0044 0532 0130 00
        BIC: COBADEFFXXX
        Verwendungszweck: RE-2026-1234 Kd-Nr. 5521093
        """

    @Test func readsABill() {
        let found = LetterPayment.find(in: bill, sender: "Stadtwerke")
        #expect(found == PaymentDetails(
            iban: "DE89370400440532013000", bic: "COBADEFFXXX", recipient: "Stadtwerke Musterstadt GmbH",
            reference: "RE-2026-1234 Kd-Nr. 5521093"
        ))
    }

    @Test func ibanWithOrWithoutSpaces() {
        for text in [
            "IBAN DE89370400440532013000 BIC COBADEFFXXX", "Konto: DE89 3704 0044 0532 0130 00", "IBAN: DE89 3704 0044 0532 0130 00 Bitte",
            "IBAN AT61 1904 3002 3457 3201", "NL91ABNA0417164300", "IBAN GB29 NWBK 6016 1331 9268 19",
        ] {
            #expect(LetterPayment.find(in: text, sender: "Sender")?.iban != nil, "\(text)")
        }
        #expect(LetterPayment.find(in: "IBAN: DE89 3704 0044 0532 0130 00 Bitte", sender: nil)?.iban == "DE89370400440532013000")
        #expect(LetterPayment.find(in: "IBAN AT61 1904 3002 3457 3201", sender: nil)?.iban == "AT611904300234573201")
    }

    @Test func noIBANWithoutAValidChecksum() {
        for text in [
            "IBAN: DE89 3704 0044 0532 0130 01", "Kundennummer DE12 3456 7890", "Vertrag AB12345678901234", "Total €84.20",
            "Ihre IBAN: DE89 3704 0044 0532 0130 00",
        ] {
            #expect(LetterPayment.find(in: text, sender: "Sender") == nil, "\(text)")
        }
        #expect(!LetterPayment.isValidIBAN("DE89370400440532013001"))
        #expect(LetterPayment.isValidIBAN("FR1420041010050500013M02606"))
    }

    @Test func recipientIsTheSenderWhenNotLabelled() {
        let found = LetterPayment.find(in: "IBAN DE89370400440532013000", sender: "Lichtwerke GmbH")
        #expect(found?.recipient == "Lichtwerke GmbH")
        #expect(found?.bic == nil)
        #expect(found?.reference == nil)
        #expect(LetterPayment.find(in: "Kontoinhaber:\nIHK Musterstadt\nIBAN DE89370400440532013000", sender: "IHK")?.recipient == "IHK Musterstadt")
        #expect(LetterPayment.find(in: "Der Empfänger dieses Schreibens\nIBAN DE89370400440532013000", sender: "IHK")?.recipient == "IHK")
    }

    @Test func referenceInOrder() {
        let iban = "IBAN DE89370400440532013000\n"
        #expect(LetterPayment.find(in: iban + "Kassenzeichen: 5.1234.567890.1\nRechnungsnr. 99881", sender: nil)?.reference == "5.1234.567890.1")
        #expect(LetterPayment.find(in: iban + "Rechnungs-Nr. 2026 0045 vom 1.12.", sender: nil)?.reference == "2026 0045")
        #expect(LetterPayment.find(in: iban + "Bitte geben Sie die Rechnungsnummer an.", sender: nil)?.reference == nil)
        #expect(LetterPayment.find(in: iban + "Mandatsreferenz: M-0042", sender: nil)?.reference == nil)
        #expect(LetterPayment.find(in: iban + "Verwendungszweck:\nBeitrag 2027 Mitglied 0815", sender: nil)?.reference == "Beitrag 2027 Mitglied 0815")
    }

    @Test func directDebitMeansNothingToTransfer() {
        for text in [
            "Der Betrag wird am 15.11. von Ihrem Konto abgebucht.", "Den Betrag buchen wir am 1. Dezember von Ihrem Konto ab.",
            "Der Beitrag wird per Lastschrift eingezogen.", "Wir ziehen den Betrag zum Fälligkeitstag ein.",
            "Abbuchung am 15.11.2026", "SEPA-Lastschrift am 01.12.2026", "The amount will be debited from your account.",
            "Der Betrag wurde abgebucht.",
        ] {
            #expect(LetterPayment.find(in: text, sender: "Sender") == PaymentDetails(recipient: "Sender", directDebit: true), "\(text)")
        }
        let debit = LetterPayment.find(in: bill + "\nDer Betrag wird per Lastschrift eingezogen.", sender: nil)
        #expect(debit?.directDebit == true)
        #expect(LetterPayment.find(in: bill, sender: nil)?.directDebit == nil)
    }

    @Test func anOfferToPayByDirectDebitStillShowsTheTransfer() {
        for offer in [
            "Sie können uns ein SEPA-Lastschriftmandat erteilen.", "Bequem per Lastschrift zahlen: einfach das Formular ausfüllen.",
            "Lastschriftverfahren möglich.", "Gerne ziehen wir den Betrag ein, wenn Sie uns ein Mandat erteilen.", "Zahlung per SEPA-Lastschrift", "Pay by direct debit in future.",
        ] {
            #expect(!LetterPayment.isDirectDebit(offer), "\(offer)")
            #expect(LetterPayment.find(in: bill + "\n" + offer, sender: nil)?.directDebit == nil, "\(offer)")
        }
    }

    @Test func groupsAnIBAN() {
        #expect(PaymentDetails.grouped("DE89370400440532013000") == "DE89 3704 0044 0532 0130 00")
    }

    @Test func giroCode() {
        let details = PaymentDetails(
            iban: "DE89370400440532013000", bic: "COBADEFFXXX", recipient: "Stadtwerke Musterstadt GmbH", reference: "RE-2026-1234"
        )
        #expect(GiroCode.payload(details, amount: Amount(minor: 8420, currency: "EUR"))
            == "BCD\n002\n1\nSCT\nCOBADEFFXXX\nStadtwerke Musterstadt GmbH\nDE89370400440532013000\nEUR84.20\n\n\nRE-2026-1234")
        // The EPC069-12 example, in version 002.
        let example = PaymentDetails(iban: "BE72000000001616", bic: "BPOTBEB1", recipient: "Red Cross of Belgium", reference: "Urgency fund")
        #expect(GiroCode.payload(example, amount: Amount(minor: 100, currency: "EUR"))
            == "BCD\n002\n1\nSCT\nBPOTBEB1\nRed Cross of Belgium\nBE72000000001616\nEUR1.00\n\n\nUrgency fund")
    }

    @Test func giroCodeLimits() throws {
        let long = PaymentDetails(iban: "DE89370400440532013000", recipient: String(repeating: "N", count: 90), reference: String(repeating: "R", count: 200))
        let payload = try #require(GiroCode.payload(long, amount: nil))
        let lines = payload.components(separatedBy: "\n")
        #expect(lines.count == 11)
        #expect(lines[4] == "")
        #expect(lines[5].count == 70)
        #expect(lines[7] == "")
        #expect(lines[10].count == 140)
        #expect(payload.utf8.count <= 331)
        #expect(GiroCode.payload(PaymentDetails(iban: "DE89370400440532013000", recipient: "A"), amount: nil) == "BCD\n002\n1\nSCT\n\nA\nDE89370400440532013000")
        #expect(GiroCode.payload(long, amount: Amount(minor: 8420, currency: "USD")) == nil)
        #expect(GiroCode.payload(PaymentDetails(recipient: "A"), amount: nil) == nil)
        #expect(GiroCode.payload(PaymentDetails(iban: "DE89370400440532013000", recipient: "A\nB"), amount: nil)?.contains("\nA B\n") == true)
    }

    @Test func oldDetailsWithoutPaymentDetailsStillRead() throws {
        let json = """
            {"schema":1,"id":"0207f0cdceb6f69fcdc6eda852dbfdc63dff309dbf09418fb0337cb0121f3f33","state":"ready","folder":"Inbox",
             "fileName":"a.pdf","fileSize":1,"originalFileName":"a.pdf","addedAt":"2026-10-28T17:02:11Z","payment":"toPay"}
            """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let details = try decoder.decode(DocumentDetails.self, from: Data(json.utf8))
        #expect(details.paymentDetails == nil)
        #expect(details.payment == .toPay)

        let odd = json.replacingOccurrences(of: "\"payment\":\"toPay\"", with: "\"paymentDetails\":{\"iban\":5,\"recipient\":\"IHK\",\"directDebit\":true}")
        let read = try decoder.decode(DocumentDetails.self, from: Data(odd.utf8))
        #expect(read.paymentDetails == PaymentDetails(recipient: "IHK", directDebit: true))
    }

    @Test func readingsDifferIsWrittenOnlyWhenTrueAndReadsBack() throws {
        let plain = try JSONEncoder().encode(PaymentDetails(iban: "DE89370400440532013000"))
        #expect(!String(decoding: plain, as: UTF8.self).contains("readingsDiffer"))
        let flagged = PaymentDetails(iban: "DE89370400440532013000", readingsDiffer: true)
        #expect(try JSONDecoder().decode(PaymentDetails.self, from: JSONEncoder().encode(flagged)) == flagged)
        let old = try JSONDecoder().decode(PaymentDetails.self, from: Data(#"{"iban":"DE89370400440532013000","readingsDiffer":"yes"}"#.utf8))
        #expect(old == PaymentDetails(iban: "DE89370400440532013000"))
    }

    @Test func secondReadingFillsWhatTheTextLacks() {
        let second = SecondReading(vision: "BIC: COBADEFFXXX\nVerwendungszweck: RE-2026-1234\nEmpfänger: Lichtwerke GmbH")
        let found = LetterPayment.find(in: "IBAN DE89 3704 0044 0532 0130 00", second: second, sender: nil)
        #expect(found == PaymentDetails(
            iban: "DE89370400440532013000", bic: "COBADEFFXXX", recipient: "Lichtwerke GmbH", reference: "RE-2026-1234"
        ))
        let ownWins = LetterPayment.find(in: "IBAN DE89 3704 0044 0532 0130 00\nVerwendungszweck: RE-1", second: second, sender: nil)
        #expect(ownWins?.reference == "RE-1")
    }

    @Test func aRunnerUpOnlyFixesAnIBANThatFailsItsChecksum() {
        let runnerUps = SecondReading(runnerUps: ["IBAN DE89 3704 0044 0532 0130 00", "Verwendungszweck: RE-9"])
        let fixed = LetterPayment.find(in: "IBAN DE89 3704 0044 0532 0130 08", second: runnerUps, sender: nil)
        #expect(fixed?.iban == "DE89370400440532013000")
        #expect(fixed?.reference == nil, "A runner-up never sets a reference")
        let kept = LetterPayment.find(in: "IBAN DE02 1203 0000 0000 2020 51", second: runnerUps, sender: nil)
        #expect(kept?.iban == "DE02120300000000202051")
        #expect(kept?.readingsDiffer == nil, "A runner-up never counts as a disagreement")
        #expect(LetterPayment.find(in: "IBAN DE89 3704 0044 0532 0130 08", second: SecondReading(runnerUps: ["DE89 3704 0044 0532 0130 80"]), sender: nil) == nil)
    }

    @Test func onlyTwoDifferentValidIBANsDisagree() {
        let text = "IBAN DE89 3704 0044 0532 0130 00\nVerwendungszweck: RE-1"
        let differ = LetterPayment.find(in: text, second: SecondReading(vision: "IBAN DE02 1203 0000 0000 2020 51"), sender: nil)
        #expect(differ?.iban == "DE89370400440532013000", "The own text's IBAN is kept")
        #expect(differ?.readingsDiffer == true)
        let same = LetterPayment.find(in: text, second: SecondReading(vision: "IBAN DE8937040044053201 3000\nVerwendungszweck: RE-2"), sender: nil)
        #expect(same?.readingsDiffer == nil, "Spacing and other values never disagree")
        let misread = LetterPayment.find(in: text, second: SecondReading(vision: "IBAN DE89 3704 0044 0532 0130 08"), sender: nil)
        #expect(misread?.readingsDiffer == nil, "A Vision IBAN failing its checksum is a misread")
        let both = LetterPayment.find(
            in: text + "\nIBAN DE02 1203 0000 0000 2020 51",
            second: SecondReading(vision: "IBAN DE02 1203 0000 0000 2020 51\nIBAN DE89 3704 0044 0532 0130 00"), sender: nil
        )
        #expect(both?.readingsDiffer == nil, "Both readings hold the same two IBANs, in another order")
    }
}

