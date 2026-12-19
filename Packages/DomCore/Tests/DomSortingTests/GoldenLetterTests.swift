import DomCore
@testable import DomSorting
import Foundation
import Testing

/// The eval letters (`EvalLiveTests.letters`, made up) with a recorded model answer each, run through the answer
/// check and the first step with no model. The recorded answers include wrong values the check must drop.
struct GoldenLetterTests {
    struct Expected: Sendable {
        let id: String
        var folder: String
        var labels: [String]
        var payment: PaymentMark?
        var toDo: String?
        var due: Day?
        var amountMinor: Int64?
        var numberKind: AccountNumberKind? = nil
        var appointment: Appointment? = nil
        /// What the recorded answer got wrong, and the check dropped.
        var dropped = ""
    }

    static let scanDay = Day(year: 2026, month: 12, day: 2)!

    static let table: [Expected] = [
        Expected(
            id: "02 Kestrel casco invoice", folder: "Car/Insurance", labels: ["Kestrel"], payment: .toPay, toDo: "Pay Kestrel €412.00",
            due: Day(year: 2026, month: 12, day: 15)!, amountMinor: 41_200, numberKind: .policy, dropped: "the date inside the to-do"
        ),
        Expected(
            id: "06 Kfz-Steuer", folder: "Car/Tax & Fees", labels: ["Hauptzollamt"], payment: nil, toDo: LetterObjection.toDo,
            due: Day(year: 2027, month: 1, day: 2)!, amountMinor: 13_800, dropped: "the printed collection date as the due date"
        ),
        Expected(
            id: "08 Norvik payslip", folder: "Work/Norvik GmbH/Payroll", labels: ["Norvik GmbH"], payment: nil, toDo: nil, due: nil,
            amountMinor: 312_011, dropped: "to pay on a payslip"
        ),
        Expected(
            id: "11 Lichtwerke bill", folder: "Apartment/Energy", labels: ["Lichtwerke"], payment: .toPay, toDo: "Pay Lichtwerke", due: nil,
            amountMinor: nil, numberKind: .customer, dropped: "an invented due date and an amount not in the letter"
        ),
        Expected(
            id: "12 Telekom paid", folder: "Apartment/Internet & Phone", labels: ["Telekom"], payment: .paid, toDo: nil, due: nil,
            amountMinor: 4_495, numberKind: .customer, dropped: "the sender's long spelling; a to-do that says nothing"
        ),
        Expected(
            id: "14 Steuerbescheid refund", folder: "Bank & Tax/Tax", labels: ["Finanzamt"], payment: nil, toDo: "Check assessment; object",
            due: Day(year: 2026, month: 12, day: 10)!, amountMinor: 73_240, numberKind: .taxNumber, dropped: "the date inside the to-do"
        ),
        Expected(
            id: "17 vet invoice", folder: "Other", labels: ["Hoffmann"], payment: .toPay, toDo: "Pay Hoffmann €95.00",
            due: Day(year: 2026, month: 12, day: 7)!, amountMinor: 9_500, dropped: "a folder that does not exist"
        ),
        Expected(
            id: "20 Wasserwerke bill", folder: "Apartment/Energy", labels: ["Wasserwerke"], payment: .toPay, toDo: "Pay Wasserwerke €58.40",
            due: Day(year: 2026, month: 12, day: 9)!, amountMinor: 5_840, numberKind: .customer, dropped: "the service hours as an appointment"
        ),
        Expected(
            id: "21 chimney sweep notice", folder: "Apartment/Building", labels: ["Schornsteinfeger"], payment: nil,
            toDo: "Let the chimney sweep in", due: Day(year: 2026, month: 12, day: 9)!, amountMinor: nil,
            appointment: Appointment(start: TimeOfDay(hour: 8, minute: 0)!, end: TimeOfDay(hour: 12, minute: 0)!)
        ),
    ]

    static var folders: [String] {
        var paths = ["Work", "Work/Norvik GmbH", "Other"]
        for (area, topics) in TopicList.starter.topics { paths += [area] + topics.map { "\(area)/\($0)" } }
        return paths
    }

    static func recordedAnswer(_ id: String) throws -> String {
        let url = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "GoldenAnswers/\(id).json")
        return try String(contentsOf: url, encoding: .utf8)
    }

    static func letter(_ id: String) throws -> EvalLetter {
        try #require(EvalLiveTests.letters.first { $0.id == id })
    }

    @Test(arguments: table) func recordedAnswerBecomesTheExpectedRead(expected: Expected) throws {
        let letter = try Self.letter(expected.id)
        let text = letter.lines.joined(separator: "\n")
        let request = ReadingRequest(topics: TopicList.starter, folders: Self.folders, today: Self.scanDay)
        let result = try ModelAnswer.validate(
            try Self.recordedAnswer(expected.id), places: request.places, topicAreas: request.topicAreas, employerArea: request.employerArea, folders: Self.folders,
            labels: request.labels, today: Self.scanDay, fallbackDate: Self.scanDay, scanDay: { _ in Self.scanDay }, text: text, localCurrency: "EUR"
        )
        #expect(result.suggestedFolder == expected.folder, "\(expected.dropped)")
        #expect(result.labels == expected.labels)
        #expect(result.payment == expected.payment)
        #expect(result.toDo == expected.toDo)
        #expect(result.dueDate == expected.due)
        #expect(result.amount?.minor == expected.amountMinor)
        #expect(AccountNumbers.find(in: text).first?.kind == expected.numberKind)
        #expect(result.appointment == expected.appointment, "\(expected.id)")
    }

    /// A residents' notice is the owner's: the chimney sweep's appointment is not held by "Not for you?".
    @Test func theChimneySweepsNoticeToAllResidentsIsNotHeld() throws {
        let result = try Self.validate("21 chimney sweep notice", text: try Self.letter("21 chimney sweep notice").lines.joined(separator: "\n"), second: nil)
        #expect(!AddresseeCheck.isSomeoneElse(addressee: result.addressee, names: ["Alex Example"], rules: SortingRules()))
        #expect(result.appointment != nil)
    }

    static func validate(_ id: String, text: String, second: SecondReading?) throws -> ReadResult {
        let request = ReadingRequest(topics: TopicList.starter, folders: Self.folders, today: Self.scanDay)
        return try ModelAnswer.validate(
            try Self.recordedAnswer(id), places: request.places, topicAreas: request.topicAreas, employerArea: request.employerArea, folders: Self.folders,
            labels: request.labels, today: Self.scanDay, fallbackDate: Self.scanDay, scanDay: { _ in Self.scanDay }, text: text,
            second: second, localCurrency: "EUR"
        )
    }

    // MARK: Second reading

    /// The Kestrel invoice scanned: recognition misread the IBAN's last digit; a runner-up has it right.
    @Test func aScansMisreadIBANIsFixedByARunnerUp() throws {
        let lines = try Self.letter("02 Kestrel casco invoice").lines
        let misread = lines.map { $0.replacingOccurrences(of: "2020 51", with: "2020 57") }
        let second = SecondReading(runnerUps: ["IBAN DE02 1203 0000 0000 2020 51", "Beitrag 2027: 412,60 EUR"])
        let result = try Self.validate("02 Kestrel casco invoice", text: misread.joined(separator: "\n"), second: second)

        #expect(try Self.validate("02 Kestrel casco invoice", text: misread.joined(separator: "\n"), second: nil).paymentDetails?.iban == nil)
        #expect(result.paymentDetails?.iban == "DE02120300000000202051")
        #expect(result.paymentDetails?.readingsDiffer == nil)
        #expect(result.amount?.minor == 41_200)
    }

    /// The Kestrel invoice as a PDF with its own text: Vision's lines differ in spacing only.
    @Test func visionLinesThatDifferOnlyInSpacingChangeNothing() throws {
        let lines = try Self.letter("02 Kestrel casco invoice").lines
        let vision = lines.map { $0.replacingOccurrences(of: " ", with: "  ").replacingOccurrences(of: "DE02  1203", with: "DE021203") }
        let text = lines.joined(separator: "\n")
        let withVision = try Self.validate("02 Kestrel casco invoice", text: text, second: SecondReading(vision: vision.joined(separator: "\n")))

        #expect(withVision == (try Self.validate("02 Kestrel casco invoice", text: text, second: nil)))
        #expect(withVision.paymentDetails?.readingsDiffer == nil)
    }

    /// The Lichtwerke bill with a labelled total and pay-by day: the recorded answer's made-up amount and due date are
    /// dropped, then filled from the labels.
    @Test(arguments: [
        ["Zahlbetrag: 103,01 EUR", "zahlbar bis 09.12.2026"],
        ["Amount due: EUR 103.01", "Payable by December 9, 2026"],
        ["Zu zahlen", "103,01 €", "Fällig am", "9. Dezember 2026"],
    ])
    func aBillToPayTakesItsLabelledTotalAndPayByDay(labels: [String]) throws {
        let text = (try Self.letter("11 Lichtwerke bill").lines + labels).joined(separator: "\n")
        let result = try Self.validate("11 Lichtwerke bill", text: text, second: nil)

        #expect(result.amount == Amount(minor: 10_301, currency: "EUR"))
        #expect(result.dueDate == Day(year: 2026, month: 12, day: 9))
        #expect(result.toDo == "Pay Lichtwerke €103.01")
    }

    /// The model gets only the saved text: a second reading never changes what it is sent.
    @Test func thePromptIsTheSameWithASecondReading() async throws {
        for expected in Self.table {
            let text = try Self.letter(expected.id).lines.joined(separator: "\n")
            let h = try Harness()
            try h.inboxFile("Scan.pdf", text)
            let second = SecondReading(vision: text + "\nA made-up extra line", runnerUps: ["IBAN DE89 3704 0044 0532 0130 00"])
            await h.sorter(textReader: FakeTextReader(second: second)).sortInbox()

            let sent = try #require(h.model.calls.first?[1].content)
            #expect(sent == ReadingRequest(topics: .starter, folders: [], today: Self.scanDay).userMessage(text: text), "\(expected.id)")
        }
    }

    @Test func aDecisionsTimeToObjectCountsFromTheScanDay() throws {
        let later = Day(year: 2027, month: 1, day: 20)!
        let letter = try Self.letter("06 Kfz-Steuer")
        let request = ReadingRequest(topics: TopicList.starter, folders: Self.folders, today: later)
        let result = try ModelAnswer.validate(
            try Self.recordedAnswer("06 Kfz-Steuer"), places: request.places, topicAreas: request.topicAreas, employerArea: request.employerArea, folders: Self.folders,
            labels: [], today: later, fallbackDate: later, scanDay: { _ in later }, text: letter.lines.joined(separator: "\n"), localCurrency: "EUR"
        )
        #expect(result.dueDate == Day(year: 2027, month: 2, day: 20)!)
    }

    @Test func aRuleAtTheTopOfTheLetterFilesItWithNoModel() throws {
        let placement = FolderPlacement(folderPaths: Self.folders, topics: .starter)
        let rules = SortingRules(rules: [
            SortingRule(id: "finanzamt", kind: .from, name: "Finanzamt", folder: FolderPath(path: "Bank & Tax/Tax")!),
            SortingRule(id: "kestrel", kind: .from, name: "Kestrel", folder: FolderPath(path: "Car/Insurance")!),
        ])
        let numbers = CardNumbers(cards: [], letters: [])
        for (id, rule) in [("14 Steuerbescheid refund", "finanzamt"), ("02 Kestrel casco invoice", "kestrel")] {
            let text = try Self.letter(id).lines.joined(separator: "\n")
            let sort = try #require(FirstSort.find(text: text, rules: rules, numbers: numbers, cards: [], placement: placement))
            guard case .rule(let found, let folder) = sort else { Issue.record("\(id): not a rule"); continue }
            #expect(found.id == rule)
            #expect(folder == found.folder)
        }
    }

    // MARK: Online answer

    /// A made-up two-page register fee bill with clean text: the net amount and its label on separate lines, a time to
    /// pay instead of a date, two numbers to quote, no payee label and a "BIC-CODE".
    static let registerFeeBill = [
        "Beispiel Verlag GmbH · Musterallee 1 · 50667 Köln", "",
        "Example Ventures UG (haftungsbeschränkt)", "Lindenstr. 12", "10115 Berlin", "",
        "Rechnung", "Rechnungsdatum: 04.12.2026",
        "Bei Zahlungen und Rückfragen bitte angeben:", "Rechnungsnummer: 55512345", "Kundennummer: 700012345", "",
        "Jahresgebühr Unternehmensregister 2025", "21,50 EUR", "Jahresgebühr Transparenzregister 2026", "19,80 EUR",
        "Netto-Rechnungsbetrag", "41,30 EUR", "zzgl. 19 % USt", "7,85 EUR", "Rechnungsbetrag brutto", "49,15 EUR", "",
        "Zahlbar ohne Abzüge innerhalb von 14 Tagen.",
        "Bankverbindung: Postbank · IBAN DE08 3701 0050 0000 1234 56 · BIC-CODE PBNKDEFFXXX", "",
        "Seite 2",
        "Rechtsbehelfsbelehrung zur Gebühr Transparenzregister: Gegen diesen Gebührenbescheid kann innerhalb eines Monats nach Bekanntgabe Widerspruch erhoben werden.",
    ]

    static func validateOnline(_ answer: String, today: Day) throws -> ReadResult {
        let request = ReadingRequest(topics: TopicList.starter, folders: Self.folders, today: today, readsEverything: true)
        return try ModelAnswer.validate(
            answer, places: request.places, topicAreas: request.topicAreas, employerArea: request.employerArea, folders: Self.folders,
            labels: request.labels, today: today, fallbackDate: today, scanDay: { _ in today }, text: registerFeeBill.joined(separator: "\n"),
            localCurrency: "EUR", readsEverything: true
        )
    }

    @Test func anOnlineAnswerReadsTheRegisterFeeBillRight() throws {
        let today = Day(year: 2026, month: 12, day: 7)!
        let result = try Self.validateOnline(try Self.recordedAnswer("30 register fee bill.online"), today: today)
        #expect(result.amount == Amount(minor: 4_915, currency: "EUR"), "The gross total, not the net")
        #expect(result.documentDate == Day(year: 2026, month: 12, day: 4))
        #expect(result.dueDate == Day(year: 2026, month: 12, day: 18), "Counted by Dom from the letter's date")
        #expect(result.objectBy == Day(year: 2027, month: 1, day: 7), "Counted from the scan day; the AI's own sum is dropped")
        #expect(result.paymentDetails == PaymentDetails(
            iban: "DE08370100500000123456", bic: "PBNKDEFFXXX", recipient: "Beispiel Verlag GmbH",
            reference: "Rechnungsnummer: 55512345, Kundennummer: 700012345"
        ))
        #expect(result.toDo == "Pay Beispiel Verlag €49.15")
        #expect(result.payment == .toPay)
        #expect(result.summary?.hasPrefix("Invoice for the yearly register") == true)

        let local = try Self.validate("30 register fee bill.online", text: Self.registerFeeBill.joined(separator: "\n"), second: nil)
        #expect(local.paymentDetails?.reference == "55512345", "Dom's own reading keeps one number only")
    }

    @Test func aMadeUpAmountOrIBANInTheOnlineAnswerIsNotKept() throws {
        let answer = try Self.recordedAnswer("30 register fee bill.online")
            .replacingOccurrences(of: "\"value\":49.15", with: "\"value\":52.00")
            .replacingOccurrences(of: "DE08 3701 0050 0000 1234 56", with: "GB82 WEST 1234 5698 7654 32")
        let result = try Self.validateOnline(answer, today: Day(year: 2026, month: 12, day: 7)!)
        #expect(result.amount == nil)
        #expect(result.toDo == "Pay Beispiel Verlag")
        #expect(result.paymentDetails?.iban == "DE08370100500000123456", "Dom's own IBAN reading, never the made-up one")
    }

    // MARK: Card step

    /// Other's Me card as made before Address and Number, in a fresh folder.
    static func oldMe() throws -> (cards: CardStore, me: Card, temp: TempFolder) {
        let temp = try TempFolder()
        let folder = DomFolder(root: temp.url)
        try folder.setUp()
        let cards = CardStore(folder: folder)
        var me = try cards.create(kind: .person, title: CardKind.meTitle, inTopFolder: "Other")
        _ = me.file.removeSection(at: try #require(me.slot("address")).file.line)
        me.file = CardFile(text: me.file.lines.filter { !$0.hasPrefix("Number:") }.joined())
        me.file.setValue("Alex Example", atLine: try #require(me.slot("person")?.field("name")).line)
        return (cards, try cards.write(me), temp)
    }

    /// The card step on a recorded pick and fields answer (`GoldenAnswers/<id>.pick.json`, `.fields.json`).
    static func cardStep(_ id: String, on me: Card) throws -> (heading: String?, filled: Card) {
        let text = try letter(id).lines.joined(separator: "\n")
        let pickRequest = CardPickRequest(topFolder: "Other", cards: [me], kind: .person, today: scanDay)
        let pick = try CardAnswer.pick(try recordedAnswer("\(id).pick"), request: pickRequest)
        guard let heading = pick.section else { return (nil, me) }
        let fieldsRequest = CardReader.fieldsRequest(heading: heading, card: me, cards: [me], kind: .person, today: scanDay)
        let found = try CardAnswer.fields(try recordedAnswer("\(id).fields"), request: fieldsRequest, letter: text, localCurrency: "EUR")
        let letter = CardLetter(id: DocumentID(hex: String(repeating: "a", count: 64))!, day: scanDay, added: .distantPast)
        let reading = CardReading(letter: letter, slot: CardReader.slot(for: heading, on: me), values: found.values, identity: found.identity)
        #expect(CardFiller.decide(pick: pick.card, reading: reading, kind: .person, cards: [me]) == .fill(me.id))
        return (heading, CardFiller.fill(me, with: reading, now: .distantPast))
    }

    @Test func aMeldebescheinigungFillsTheCurrentAddressOnOthersMeCard() throws {
        let (_, me, _) = try Self.oldMe()
        let (heading, filled) = try Self.cardStep("18 Meldebescheinigung", on: me)
        #expect(heading == "Address")
        let addresses = filled.slots.filter { $0.section?.key == "address" }
        #expect(addresses.count == 1)
        let address = try #require(addresses.first)
        #expect(Card.normalised(address.field("address")?.text ?? "") == Card.normalised("Lindenstr. 12, 10115 Berlin"))
        #expect(address.field("movedIn")?.text == "2023-08-01")
        #expect(address.field("movedOut")?.text == nil, "The earlier home's address is not this one's move-out")
    }

    @Test func anIDCardCopyFillsItsNumberAndExpiry() throws {
        let (_, me, _) = try Self.oldMe()
        let (heading, filled) = try Self.cardStep("19 ID card copy", on: me)
        #expect(heading == "ID card")
        #expect(filled.slot("idCard")?.field("number")?.text == "L01X00T47")
        #expect(filled.slot("idCard")?.field("expiresOn")?.text == "2031-03-03")
        #expect(filled.slot("address") == nil && !filled.slots.contains { $0.id.hasPrefix("address·") })
    }
}
