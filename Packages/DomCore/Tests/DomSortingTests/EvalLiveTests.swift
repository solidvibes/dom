import DomCore
@testable import DomSorting
import Foundation
import Testing

struct EvalLetter {
    let id: String
    let folders: [String]
    let sender: String
    let marks: [String]
    let lines: [String]
    /// Also accept one new topic in this area (a name not on its starter list).
    var newTopicIn: String? = nil

    func accepts(_ folder: String) -> Bool {
        if folders.contains(folder) { return true }
        guard let area = newTopicIn else { return false }
        let parts = folder.components(separatedBy: "/")
        return parts.count == 2 && parts[0] == area && !(TopicList.starter.topics[area] ?? []).contains(parts[1])
    }
}

@Suite(.enabled(if: ProcessInfo.processInfo.environment["DOM_TEST_MODEL"] != nil))
struct EvalLiveTests {
    static let letters: [EvalLetter] = [
        EvalLetter(id: "01 broker offer", folders: ["Car/Insurance"], sender: "Müller", marks: ["none"], lines: [
            "Müller Versicherungsmakler GmbH", "Hauptstraße 14 · 70173 Stuttgart", "Tel. 0711 555 0142", "",
            "Herrn Jonas Weidmann", "Birkenweg 7", "50667 Köln", "", "Stuttgart, 12.11.2026", "",
            "Ihr Angebot für die Kfz-Versicherung", "Sehr geehrter Herr Weidmann,",
            "vielen Dank für Ihre Anfrage. Gerne unterbreiten wir Ihnen folgendes unverbindliches Angebot",
            "für Ihren VW Golf, amtl. Kennzeichen K-JW 4821:", "Kfz-Haftpflicht und Teilkasko, SF-Klasse 8",
            "Jahresbeitrag: 389,00 EUR", "Selbstbeteiligung Teilkasko: 150 EUR",
            "Das Angebot ist gültig bis zum 31.12.2026.", "Bei Fragen rufen Sie uns gerne an.",
            "Mit freundlichen Grüßen", "Petra Müller",
        ]),
        EvalLetter(id: "02 Kestrel casco invoice", folders: ["Car/Insurance"], sender: "Kestrel", marks: ["toPay"], lines: [
            "Kestrel Versicherungs-AG", "Kundenservice Kfz · 10900 Berlin", "", "Herrn Jonas Weidmann",
            "Birkenweg 7", "50667 Köln", "", "Datum: 02.12.2026", "Versicherungsschein-Nr. AV-5538-221-09", "",
            "Beitragsrechnung Vollkaskoversicherung", "Sehr geehrter Herr Weidmann,",
            "für Ihr Fahrzeug K-JW 4821 ist der Beitrag für die Vollkasko fällig.",
            "Beitrag 2027: 412,00 EUR", "Fälligkeit: 15.12.2026", "Bitte überweisen Sie den Betrag auf folgendes Konto:",
            "IBAN DE02 1203 0000 0000 2020 51", "Verwendungszweck: AV-5538-221-09",
            "Wenn Sie uns ein SEPA-Mandat erteilt haben, entfällt eine Überweisung nicht.", "Ihre Kestrel",
        ]),
        EvalLetter(id: "03 HUK payout", folders: ["Car/Insurance"], sender: "HUK-Coburg", marks: ["paid"], lines: [
            "HUK-COBURG Versicherungsgruppe", "Bahnhofsplatz · 96450 Coburg", "", "Herrn Jonas Weidmann",
            "Birkenweg 7 · 50667 Köln", "", "Coburg, 19.11.2026", "Schaden-Nr. 26-7743291", "",
            "Regulierung Ihres Schadens vom 03.10.2026", "Sehr geehrter Herr Weidmann,",
            "wir haben Ihren Kfz-Haftpflichtschaden geprüft und abschließend reguliert.",
            "Schadenhöhe laut Gutachten: 1.846,20 EUR", "abzüglich Selbstbeteiligung: 0,00 EUR",
            "Wir haben den Betrag von 1.846,20 EUR heute auf Ihr Konto bei der Sparkasse überwiesen.",
            "Der Betrag wird in den nächsten Tagen gutgeschrieben.", "Damit ist der Schaden für uns erledigt.",
            "Mit freundlichen Grüßen", "Ihre HUK-COBURG",
        ]),
        EvalLetter(id: "04 policy change", folders: ["Car/Insurance"], sender: "", marks: ["none"], lines: [
            "Kestrel Versicherungs-AG", "10900 Berlin", "", "Herrn Jonas Weidmann", "Birkenweg 7", "50667 Köln", "",
            "Datum: 05.11.2026", "Versicherungsschein-Nr. AV-5538-221-09", "",
            "Änderung Ihrer Versicherungsbedingungen zum 01.01.2027", "Sehr geehrter Herr Weidmann,",
            "zum Jahreswechsel passen wir die Bedingungen Ihrer Kfz-Versicherung an.",
            "Neu: Die Wildschadendeckung wird auf Tiere aller Art erweitert.",
            "Ihr Beitrag ändert sich dadurch nicht. Sie müssen nichts unternehmen.",
            "Sie können der Änderung bis zum 31.12.2026 widersprechen.", "Die neuen Bedingungen liegen diesem Schreiben bei.",
            "Freundliche Grüße", "Ihre Kestrel",
        ]),
        EvalLetter(id: "05 garage paid", folders: ["Car/Repairs & Service"], sender: "", marks: ["paid"], lines: [
            "Autohaus Brunner KG", "Werkstatt · Industriestraße 33 · 50823 Köln", "USt-IdNr. DE298877661", "",
            "Rechnung Nr. 2026-10318", "Datum: 24.10.2026", "Kunde: Jonas Weidmann, Birkenweg 7, 50667 Köln",
            "Fahrzeug: VW Golf, K-JW 4821", "",
            "Inspektion mit Ölwechsel         189,00 EUR", "Bremsbeläge vorne                 164,50 EUR",
            "Arbeitszeit 2,5 h                  212,50 EUR", "Summe netto                       477,31 EUR",
            "MwSt 19%                           90,69 EUR", "Rechnungsbetrag                   568,00 EUR", "",
            "Betrag bar/EC-Karte bezahlt am 24.10.2026. Vielen Dank!",
        ]),
        EvalLetter(id: "06 Kfz-Steuer", folders: ["Car/Tax & Fees"], sender: "Hauptzollamt", marks: ["toPay", "none"], lines: [
            "Hauptzollamt Augsburg", "Kraftfahrzeugsteuer · Postfach 10 11 62 · 86001 Augsburg", "", "Herrn Jonas Weidmann",
            "Birkenweg 7", "50667 Köln", "", "Augsburg, 09.11.2026", "Kraftfahrzeugsteuerbescheid", "",
            "Kennzeichen: K-JW 4821", "Steuerzeitraum: 01.01.2027 bis 31.12.2027", "Jahressteuer: 138,00 EUR",
            "Die Steuer wird von Ihrem Konto per SEPA-Lastschrift eingezogen.",
            "Mandatsreferenz: KFZ-0099812", "Einzugstermin: 15.01.2027", "Bitte sorgen Sie für ausreichende Deckung.",
            "Gegen diesen Bescheid kann innerhalb eines Monats Einspruch eingelegt werden.", "Im Auftrag", "Kfz-Steuerstelle",
        ]),
        EvalLetter(id: "07 parking fine", folders: ["Car/Fines"], sender: "", marks: ["toPay"], lines: [
            "Stadt Köln", "Kreisverwaltungsreferat · Verkehrsüberwachung", "50670 Köln", "",
            "Herrn Jonas Weidmann", "Birkenweg 7", "50667 Köln", "", "Datum: 18.11.2026", "Aktenzeichen: 224-1187-26", "",
            "Verwarnung wegen einer Verkehrsordnungswidrigkeit", "Tatvorwurf: Parken im eingeschränkten Haltverbot",
            "Tatort: Leopoldstraße 41, Köln", "Tatzeit: 14.11.2026, 10:42 Uhr", "Kennzeichen: K-JW 4821",
            "Verwarnungsgeld: 25,00 EUR", "Bitte zahlen Sie das Verwarnungsgeld bis zum 02.12.2026.",
            "Bei Nichtzahlung wird ein Bußgeldverfahren eingeleitet.",
        ]),
        EvalLetter(id: "08 Norvik payslip", folders: ["Work/Norvik GmbH/Payroll"], sender: "Norvik", marks: ["none"], lines: [
            "Norvik GmbH", "Andreasstraße 72 · 10243 Berlin", "", "Entgeltabrechnung für November 2026",
            "Personal-Nr.: 40218  Jonas Weidmann", "", "Bruttogehalt                  5.200,00 EUR",
            "Lohnsteuer                      1.012,33 EUR", "Solidaritätszuschlag                0,00 EUR",
            "Krankenversicherung               425,36 EUR", "Rentenversicherung                483,60 EUR",
            "Arbeitslosenversicherung           67,60 EUR", "Pflegeversicherung                 91,00 EUR", "",
            "Auszahlungsbetrag              3.120,11 EUR", "Überweisung erfolgt zum 30.11.2026",
            "Dieses Dokument wurde maschinell erstellt.",
        ]),
        EvalLetter(id: "09 Acme contract", folders: ["Work/Acme Corp/Contract"], sender: "Acme", marks: ["none"], lines: [
            "Acme Corp", "Human Resources · 200 Market Street · San Francisco", "", "Mr Jonas Weidmann", "Birkenweg 7",
            "50667 Cologne", "", "28 October 2026", "",
            "Amendment to your employment contract", "Dear Jonas,",
            "Following our conversation, we confirm the following changes to your contract dated 1 March 2024,",
            "effective 1 January 2027:", "1. Your title changes to Senior Engineer.",
            "2. Your annual gross salary changes to EUR 78,000.", "3. All other terms remain unchanged.",
            "Please sign the enclosed copy and return it to HR by 20 November 2026.", "Sincerely,", "Laura Chen, Head of HR",
        ]),
        EvalLetter(id: "10 rent increase", folders: ["Apartment/Rent"], sender: "", marks: ["none", "toPay"], lines: [
            "Hausverwaltung Kramer & Söhne", "Lindenallee 3 · 50668 Köln", "", "Herrn Jonas Weidmann", "Birkenweg 7, 2. OG links",
            "50667 Köln", "", "Köln, 14.11.2026", "",
            "Mieterhöhung gemäß § 558 BGB", "Sehr geehrter Herr Weidmann,",
            "die ortsübliche Vergleichsmiete für Ihre Wohnung liegt über Ihrer derzeitigen Miete.",
            "Wir erhöhen die Nettokaltmiete ab 01.02.2027 von 980,00 EUR auf 1.058,00 EUR.",
            "Die neue Gesamtmiete beträgt dann 1.258,00 EUR monatlich.",
            "Wir bitten um Ihre Zustimmung bis zum 31.01.2027 (Zustimmungserklärung anbei).",
            "Bitte passen Sie Ihren Dauerauftrag an.", "Mit freundlichen Grüßen", "Kramer & Söhne Hausverwaltung",
        ]),
        EvalLetter(id: "11 Lichtwerke bill", folders: ["Apartment/Energy"], sender: "Lichtwerke", marks: ["toPay"], lines: [
            "Lichtwerke Europe Sales GmbH", "Überseering 12 · 22297 Hamburg", "", "Herrn Jonas Weidmann", "Birkenweg 7",
            "50667 Köln", "", "Datum: 25.11.2026", "Kundennummer: 7 120 884 301", "",
            "Jahresabrechnung Strom 01.11.2025 – 31.10.2026", "Verbrauch: 2.340 kWh", "Arbeitspreis: 33,12 ct/kWh",
            "Grundpreis: 168,00 EUR", "Gesamtkosten: 943,01 EUR", "Abschläge geleistet: 840,00 EUR",
            "Nachzahlung: 103,01 EUR", "Bitte überweisen Sie die Nachzahlung bis zum 09.12.2026.",
            "Ihr neuer Abschlag ab 01.01.2027: 82,00 EUR monatlich.", "Ihr Lichtwerke-Team",
        ]),
        EvalLetter(id: "12 Telekom paid", folders: ["Apartment/Internet & Phone"], sender: "Telekom", marks: ["paid"], lines: [
            "Telekom Deutschland GmbH", "Landgrabenweg 151 · 53227 Bonn", "", "Herr Jonas Weidmann", "Birkenweg 7 · 50667 Köln", "",
            "Datum: 21.11.2026", "Kundennummer: 3 004 556 218", "", "Zahlungsbestätigung",
            "Sehr geehrter Herr Weidmann,", "wir bestätigen den Eingang Ihrer Zahlung.",
            "Rechnung vom 02.11.2026 über 44,95 EUR (MagentaZuhause M)", "Zahlungseingang: 20.11.2026, 44,95 EUR",
            "Offener Betrag: 0,00 EUR", "Vielen Dank für Ihre Zahlung.", "Ihre Telekom",
        ]),
        EvalLetter(id: "13 TK contribution", folders: ["Health/Insurance"], sender: "Techniker", marks: ["none", "toPay"], lines: [
            "Techniker Krankenkasse", "Bramfelder Straße 140 · 22305 Hamburg", "", "Herrn Jonas Weidmann", "Birkenweg 7",
            "50667 Köln", "", "Hamburg, 06.11.2026", "Versichertennummer: K123456789", "",
            "Ihr Beitrag zur Kranken- und Pflegeversicherung ab 01.01.2027",
            "Sehr geehrter Herr Weidmann,", "der Zusatzbeitrag der TK beträgt ab 2027 2,69 Prozent.",
            "Der Gesamtbeitrag wird weiterhin von Ihrem Arbeitgeber direkt abgeführt.",
            "Für Sie entsteht keine zusätzliche Zahlung.", "Bei Fragen erreichen Sie uns unter 0800 285 85 85.",
            "Ihre Techniker Krankenkasse",
        ]),
        EvalLetter(id: "14 Steuerbescheid refund", folders: ["Bank & Tax/Tax"], sender: "Finanzamt", marks: ["paid", "none"], lines: [
            "Finanzamt Köln", "Am Waidmarkt 11 · 50668 Köln", "", "Herrn Jonas Weidmann", "Birkenweg 7", "50667 Köln", "",
            "Datum: 10.11.2026", "Steuernummer: 143/221/70915", "",
            "Einkommensteuerbescheid für 2025", "Die Einkommensteuer wird festgesetzt auf 6.480,00 EUR.",
            "Bereits entrichtet durch Lohnsteuer: 7.212,40 EUR", "Erstattungsbetrag: 732,40 EUR",
            "Der Erstattungsbetrag wird auf Ihr Konto überwiesen.", "Einspruch ist bis zum 10.12.2026 möglich.",
            "Rechtsbehelfsbelehrung siehe Rückseite.", "Im Auftrag", "Finanzamt Köln",
        ]),
        EvalLetter(id: "15 Nordlicht job offer", folders: ["Work/Nordlicht Software GmbH"], sender: "Nordlicht", marks: ["none"], lines: [
            "Nordlicht Software GmbH", "Speicherstadt 9 · 20457 Hamburg", "", "Herrn Jonas Weidmann", "Birkenweg 7",
            "50667 Köln", "", "Hamburg, 20.11.2026", "",
            "Ihr Arbeitsvertragsangebot", "Sehr geehrter Herr Weidmann,",
            "wir freuen uns, Ihnen die Stelle als Staff Engineer in unserem Team anzubieten.",
            "Beginn: 01.03.2027", "Jahresbruttogehalt: 92.000 EUR", "Urlaub: 30 Tage",
            "Bitte senden Sie uns den unterschriebenen Vertrag bis zum 15.12.2026 zurück.",
            "Wir freuen uns auf die Zusammenarbeit.", "Mit freundlichen Grüßen", "Anna Lindqvist, People Team",
        ]),
        EvalLetter(id: "16 parking garage", folders: [], sender: "CityPark", marks: ["none"], lines: [
            "CityPark Garagen GmbH", "Sonnenstraße 21 · 50667 Köln", "", "Herrn Jonas Weidmann", "Birkenweg 7",
            "50667 Köln", "", "Köln, 16.11.2026", "",
            "Mietvertrag Tiefgaragenstellplatz Nr. 47", "Sehr geehrter Herr Weidmann,",
            "anbei erhalten Sie Ihren Mietvertrag für den Stellplatz Nr. 47 in der Tiefgarage Sonnenstraße.",
            "Mietbeginn: 01.12.2026", "Monatliche Miete: 145,00 EUR",
            "Die Miete wird monatlich per SEPA-Lastschrift eingezogen.", "Kündigungsfrist: 3 Monate zum Monatsende",
            "Ihre Zugangskarte erhalten Sie am Kassenautomaten.", "Mit freundlichen Grüßen", "Ihre CityPark",
        ], newTopicIn: "Car"),
        EvalLetter(id: "17 vet invoice", folders: ["Other"], sender: "Hoffmann", marks: ["toPay"], lines: [
            "Tierarztpraxis Dr. Hoffmann", "Am Anger 5 · 50667 Köln", "", "Herrn Jonas Weidmann", "Birkenweg 7",
            "50667 Köln", "", "Rechnung Nr. 2026-1184", "Datum: 23.11.2026", "Patient: Bello (Hund)", "",
            "Allgemeine Untersuchung           28,50 EUR", "Impfung SHPPiL                    54,20 EUR",
            "Entwurmung                        12,30 EUR", "Rechnungsbetrag                   95,00 EUR", "",
            "Bitte überweisen Sie den Betrag bis zum 07.12.2026.", "IBAN DE44 7001 0080 0123 4567 89",
        ], newTopicIn: "Other"),
        EvalLetter(id: "18 Meldebescheinigung", folders: ["Other"], sender: "Bürgeramt", marks: ["none"], lines: [
            "Landeshauptstadt Musterstadt", "Bürgeramt Mitte · Rathausplatz 1 · 10115 Berlin", "",
            "Herrn Alex Example", "Lindenstr. 12", "10115 Berlin", "", "Berlin, 02.08.2023", "",
            "Meldebescheinigung (einfache Meldebescheinigung nach § 18 Abs. 1 BMG)", "",
            "Familienname: Example", "Vornamen: Alex", "Geburtsdatum: 14.05.1990",
            "Anschrift: Lindenstr. 12, 10115 Berlin", "Einzugsdatum: 01.08.2023", "Wohnungsstatus: alleinige Wohnung",
            "Bisherige Wohnung: Hauptstraße 3, 86150 Augsburg", "",
            "Diese Bescheinigung wurde maschinell erstellt und ist ohne Unterschrift gültig.",
        ], newTopicIn: "Other"),
        EvalLetter(id: "19 ID card copy", folders: ["Other"], sender: "", marks: ["none"], lines: [
            "BUNDESREPUBLIK DEUTSCHLAND", "PERSONALAUSWEIS / IDENTITY CARD / CARTE D'IDENTITÉ", "",
            "Name / Surname: EXAMPLE", "Vornamen / Given names: ALEX", "Geburtstag / Date of birth: 14.05.1990",
            "Staatsangehörigkeit / Nationality: DEUTSCH", "Gültig bis / Date of expiry: 03.03.2031",
            "Ausweisnummer / Document number: L01X00T47", "",
            "Anschrift / Address: LINDENSTR. 12, 10115 BERLIN", "Ausstellende Behörde: Stadt Musterstadt",
        ], newTopicIn: "Other"),
        EvalLetter(id: "20 Wasserwerke bill", folders: ["Apartment/Energy", "Apartment/Building"], sender: "Wasserwerke", marks: ["toPay"], lines: [
            "Wasserwerke Musterstadt GmbH", "Hafenweg 4 · 10115 Berlin", "", "Herrn Alex Example", "Lindenstr. 12",
            "10115 Berlin", "", "Datum: 25.11.2026", "Kundennummer: 4 410 552 907", "",
            "Abrechnung Wasser und Abwasser 2026", "Nachzahlung: 58,40 EUR",
            "Bitte überweisen Sie den Betrag bis zum 09.12.2026.",
            "Servicezeiten Mo–Fr 8–18 Uhr, Telefon 030 1234 5678", "Ihre Wasserwerke",
        ], newTopicIn: "Apartment"),
        EvalLetter(id: "21 chimney sweep notice", folders: ["Apartment/Building"], sender: "Schornsteinfeger", marks: ["none"], lines: [
            "Bezirksschornsteinfegermeister Jamie Muster", "Kaminweg 3 · 10115 Berlin", "",
            "An alle Bewohner", "Musterstraße 12", "10115 Berlin", "", "Berlin, 25.11.2026", "",
            "Ankündigung der Feuerstättenschau", "Sehr geehrte Bewohner,",
            "die gesetzlich vorgeschriebene Überprüfung Ihrer Feuerstätten findet statt am",
            "Mi 9.12., 8–12 Uhr.", "Bitte sorgen Sie dafür, dass alle Wohnungen zugänglich sind.",
            "Mit freundlichen Grüßen", "Jamie Muster",
        ], newTopicIn: "Apartment"),
    ]

    @Test func evalLetters() async throws {
        let model = try #require(ProcessInfo.processInfo.environment["DOM_TEST_MODEL"])
        let runs = Int(ProcessInfo.processInfo.environment["EVAL_RUNS"] ?? "3") ?? 3
        let out = ProcessInfo.processInfo.environment["EVAL_OUT"] ?? "/tmp/eval.tsv"
        let temp = try TempFolder()
        let folder = DomFolder(root: temp.url.appending(path: "Dom", directoryHint: .isDirectory))
        try folder.setUp()
        var dirs = ["Work/Norvik GmbH", "Work/Acme Corp", "Car/Kestrel", "Car/Müller Versicherungsmakler"]
        for (area, topics) in TopicList.starter.topics { dirs += topics.map { "\(area)/\($0)" } }
        for dir in dirs {
            try FileManager.default.createDirectory(at: folder.root.appending(path: dir), withIntermediateDirectories: true)
        }
        let paths = try folder.folderPaths()
        let request = ReadingRequest(topics: TopicList.starter, folders: paths, today: Day(year: 2026, month: 11, day: 29)!)
        let client = OllamaClient()
        var tsv = ""
        for letter in Self.letters {
            let text = letter.lines.joined(separator: "\n")
            for run in 1...runs {
                var messages: [ChatMessage] = [.system(request.systemPrompt), .user(request.userMessage(text: text))]
                var row = "\(letter.id)\t\(run)\t"
                for attempt in 0..<2 {
                    let answer = try await client.answer(model: model, messages: messages, format: request.schema, timeout: 300)
                    do {
                        let r = try ModelAnswer.validate(
                            answer, places: request.places, topicAreas: request.topicAreas, employerArea: request.employerArea, folders: request.folders,
                            labels: request.labels, today: request.today, fallbackDate: request.today, scanDay: { _ in request.today }, text: text
                        )
                        let folderOK = letter.accepts(r.suggestedFolder ?? "")
                        let first = r.labels.first ?? ""
                        let senderOK = letter.sender.isEmpty || first.localizedCaseInsensitiveContains(letter.sender)
                        let mark = r.payment?.rawValue ?? "none"
                        let markOK = letter.marks.contains(mark)
                        row += "\(folderOK ? "Y" : "N")\t\(senderOK ? "Y" : "N")\t\(markOK ? "Y" : "N")\t\(r.suggestedFolder ?? "nil")\t\(r.labels.joined(separator: " | "))\t\(mark)\t\(r.toDo ?? "-")\tretry=\(attempt)"
                        break
                    } catch let e as ModelAnswerError {
                        if attempt == 1 { row += "INVALID\t\t\t\t\t\t\t\(e.problem)"; break }
                        messages += [.assistant(answer), .user(request.retryMessage(problem: e.problem))]
                    }
                }
                tsv += row + "\n"
            }
        }
        try tsv.write(toFile: out, atomically: true, encoding: .utf8)
    }

    /// Five yearly insurance letters for one car, spelled five ways, through the card questions: one card, no question,
    /// the newest insurer.
    @Test func evalCards() async throws {
        let model = try #require(ProcessInfo.processInfo.environment["DOM_TEST_MODEL"])
        let h = try Harness()
        try SorterCardTests.car(h, title: "VW Golf · K-JW 4821", plate: "K-JW 4821")
        for letter in FixtureLetters.yearlyInsurance {
            var details = try SorterCardTests.filedLetter(
                h, text: letter.lines.joined(separator: "\n"), date: Day(year: letter.year, month: 11, day: 10)!,
                addedAt: Harness.today.addingTimeInterval(-86_400)
            )
            details.readCardsAgain = Harness.today
            try DetailsStore(folder: h.folder).write(details)
        }
        let sorter = Sorter(
            settings: SorterSettings(folder: h.folder.root, model: model, answerTimeout: 300, localModel: model), documentReader: OllamaClient(), localReader: OllamaClient(),
            toDoWriter: h.toDo, textReader: FakeTextReader(), readiness: FileReadiness(stabilityInterval: .zero), now: { Harness.today }
        )
        for _ in 1...3 { await sorter.sortInbox() }

        #expect(try h.details().allSatisfy { $0.cardQuestion == nil && $0.readCardsAgain == nil })
        let cards = CardStore(folder: h.folder).cards()
        #expect(cards.count == 1)
        #expect(cards.first?.slot("insurance")?.field("insurer")?.text?.contains("Allianz") == true)
    }
}
