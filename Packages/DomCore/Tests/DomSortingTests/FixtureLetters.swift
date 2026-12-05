import DomCore
import DomSorting
import Foundation
import Testing

/// Writes the made-up letters with facts that the folder home UI tests read (`DomUITests/Fixture/Dom/`): each PDF, its
/// details and its thumbnail. Run by hand after changing the table below:
/// `DOM_MAKE_FIXTURE_LETTERS=1 swift test --package-path Packages/DomCore --filter FixtureLetters`.
/// Every deadline is in 2035 or later, so the UI tests don't age. The letters already in the fixture are not touched.
struct FixtureLetters {
    struct Letter {
        let folder: String
        let date: Day
        let sender: String
        let type: String
        let subject: String
        let facts: Facts
    }

    static let thing = "VW Golf · K-AB 1234"

    static func day(_ year: Int, _ month: Int, _ day: Int) -> Day { Day(year: year, month: month, day: day)! }

    static func euros(_ euros: Int64) -> Amount { Amount(minor: euros * 100, currency: "EUR") }

    static var letters: [Letter] {
        func insurance(end: Day, perYear: Int64) -> Facts {
            var facts = Facts(kind: .insurance, thing: thing)
            facts["insurer"] = .text("Kestrel")
            facts["covers"] = .text("car")
            facts["policyNumber"] = .text("AL-4471102")
            facts["costPerYear"] = .amount(euros(perYear))
            facts["start"] = .day(day(2026, 1, 1))
            facts["end"] = .day(end)
            facts["noticePeriod"] = .period(FactPeriod(count: 1, unit: .month))
            return facts
        }
        var tuev = Facts(kind: .checkDue, thing: thing)
        tuev["what"] = .text("TÜV")
        tuev["lastDone"] = .day(day(2026, 3, 1))
        tuev["nextDue"] = .day(day(2036, 3, 1))
        var vehicle = Facts(kind: .vehicle, thing: thing)
        vehicle["makeAndModel"] = .text("VW Golf")
        vehicle["plate"] = .text("K-AB 1234")
        vehicle["firstRegistration"] = .day(day(2019, 5, 2))
        var lease = Facts(kind: .lease, thing: "Lindenstr. 12", extra: [ExtraFact(label: "Parking space", value: "no. 14")])
        lease["landlord"] = .text("Hausverwaltung Meier")
        lease["address"] = .text("Lindenstr. 12, 10115 Berlin")
        lease["sizeSquareMetres"] = .number(72)
        lease["rooms"] = .number(3)
        lease["rent"] = .amount(euros(1450))
        lease["extraCosts"] = .amount(euros(220))
        lease["deposit"] = .amount(euros(4350))
        lease["start"] = .day(day(2024, 3, 1))
        lease["noticePeriod"] = .period(FactPeriod(count: 3, unit: .month))
        var home = Facts(kind: .insurance, thing: "Seeweg 3")
        home["insurer"] = .text("Heimschutz")
        home["covers"] = .text("home contents")
        home["costPerYear"] = .amount(euros(180))
        home["start"] = .day(day(2026, 9, 1))
        home["end"] = .day(day(2036, 8, 31))
        home["noticePeriod"] = .period(FactPeriod(count: 3, unit: .month))
        return [
            Letter(folder: "Car/Insurance", date: day(2025, 11, 10), sender: "Kestrel", type: "Insurance policy", subject: "Car",
                   facts: insurance(end: day(2035, 12, 31), perYear: 612)),
            Letter(folder: "Car/Insurance", date: day(2026, 11, 12), sender: "Kestrel", type: "Insurance policy", subject: "Car",
                   facts: insurance(end: day(2036, 12, 31), perYear: 624)),
            Letter(folder: "Car/Repairs & Service", date: day(2026, 3, 1), sender: "TÜV Süd", type: "Inspection report", subject: "VW Golf", facts: tuev),
            Letter(folder: "Car/Purchase & Leasing", date: day(2019, 5, 2), sender: "KBA", type: "Registration", subject: "VW Golf", facts: vehicle),
            Letter(folder: "Apartment/Rent", date: day(2024, 2, 1), sender: "Hausverwaltung Meier", type: "Lease", subject: "Lindenstr. 12", facts: lease),
            Letter(folder: "Apartment/Insurance", date: day(2026, 8, 1), sender: "Heimschutz", type: "Insurance policy", subject: "Home", facts: home),
        ]
    }

    /// Five yearly car insurance letters for one made-up car: the car and the insurer spelled differently each year, the
    /// last one from another insurer. The answer is what a good model gives for the Insurance section.
    struct YearlyLetter {
        let year: Int
        let lines: [String]
        let answer: String
    }

    static let yearlyInsurance: [YearlyLetter] = [
        (2022, "VHV Allgemeine Versicherung AG", "VW Golf 1.5 TSI", "K-JW 4821", "980,00", "V-77310"),
        (2023, "VHV Versicherungen", "Volkswagen Golf", "K JW4821", "1.010,00", "V-77310"),
        (2024, "VHV", "VW Golf VIII", "KJW 4821", "1.050,00", "V-77310"),
        (2025, "VHV Allgemeine", "Golf", "K-JW-4821", "1.100,00", "V 77310"),
        (2026, "Allianz Versicherungs-AG", "VW Golf", "K-JW 4821", "1.212,00", "AS-123-456"),
    ].map { year, insurer, car, plate, premium, policy in
        let euros = premium.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")
        return YearlyLetter(
            year: year,
            lines: [
                insurer, "Kundenservice Kfz", "", "Herrn Jonas Weidmann", "Birkenweg 7", "50667 Köln", "",
                "Datum: 10.11.\(year)", "Versicherungsschein-Nr. \(policy)", "",
                "Beitragsrechnung Kfz-Versicherung \(year + 1)", "Fahrzeug: \(car), amtl. Kennzeichen \(plate)",
                "Haftpflicht und Vollkasko", "Versicherungszeitraum: 01.01.\(year + 1) bis 31.12.\(year + 1)",
                "Jahresbeitrag: \(premium) EUR", "Kündigungsfrist: 1 Monat zum Ablauf", "Ihre \(insurer)",
            ],
            answer: """
            {"insurer": "\(insurer)", "covers": "car", "policyNumber": "\(policy)", \
            "costPerYear": {"value": \(euros), "currency": "EUR"}, "start": "\(year + 1)-01-01", "end": "\(year + 1)-12-31", \
            "noticePeriod": {"count": 1, "unit": "month"}, "makeAndModel": "\(car)", "plate": "\(plate)", "vin": null}
            """
        )
    }

    /// A made-up letter's text with labelled numbers: for the number step's tests and the apps' fixture.
    struct NumberLetter {
        let sender: String
        let lines: [String]

        var text: String { lines.joined(separator: "\n") }
    }

    /// Two policies from one made-up insurer, and a statement whose debit lines list both numbers without a label.
    enum Numbered {
        static let homeContents = NumberLetter(sender: "Heimschutz", lines: [
            "Heimschutz", "Versicherungsschein-Nr. 40-112-993", "Hausratversicherung Lindenstraße 12", "Beitrag 180,00 EUR",
        ])
        static let liability = NumberLetter(sender: "Heimschutz", lines: [
            "Heimschutz", "Versicherungsschein-Nr. 40-221-557", "Privathaftpflichtversicherung", "Beitrag 96,00 EUR",
        ])
        static let statement = NumberLetter(sender: "Sparkasse Example", lines: [
            "Sparkasse Example", "Kontoauszug Oktober 2026", "02.10. Lastschrift Heimschutz 40-112-993 15,00",
            "02.10. Lastschrift Heimschutz 40-221-557 8,00", "15.10. Miete Lindenstraße 12 1450,00",
        ])
    }

    @Test func theNumberedLettersReadAsDesigned() {
        #expect(AccountNumbers.find(in: Numbered.homeContents.text).map(\.normalised) == ["40112993"])
        #expect(AccountNumbers.find(in: Numbered.liability.text).map(\.kind) == [.policy])
        #expect(AccountNumbers.find(in: Numbered.statement.text).isEmpty)
        #expect(AccountNumbers.matches(["40112993", "40221557"], in: Numbered.statement.text) == ["40112993", "40221557"])
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["DOM_MAKE_FIXTURE_LETTERS"] == "1"))
    func write() throws {
        let root = URL(filePath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "DomUITests/Fixture/Dom", directoryHint: .isDirectory)
        let folder = DomFolder(root: root)
        let store = DetailsStore(folder: folder)
        for letter in Self.letters {
            let name = "\(letter.date) · \(letter.sender) · \(letter.type) · \(letter.subject).pdf"
            let directory = root.appending(path: letter.folder, directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let url = directory.appending(path: name, directoryHint: .notDirectory)
            let pdf = Self.pdf(lines: [
                "\(letter.sender) (made up)", "\(letter.type), \(letter.subject)", letter.date.description, "Made-up letter for Dom's tests.",
            ])
            try pdf.write(to: url)
            let id = try DocumentID.of(fileAt: url)
            let addedAt = ISO8601DateFormatter().date(from: "\(letter.date)T10:05:00Z")!
            var details = DocumentDetails(
                id: id, state: .filed, folder: letter.folder, fileName: name, fileSize: Int64(pdf.count),
                originalFileName: "Scan \(letter.date) at 10.00.00.pdf", addedAt: addedAt
            )
            details.done = Done(renamed: true, tagged: true, reminder: true, event: true)
            details.pageCount = 1
            details.readAt = addedAt
            details.sender = letter.sender
            details.type = letter.type
            details.subject = letter.subject
            details.documentDate = letter.date
            details.suggestedFolder = letter.folder
            details.facts = letter.facts
            try store.write(details)
            #expect(try ThumbnailMaker.makeIfMissing(for: id, fromPDFAt: url, in: folder) || FileManager.default.fileExists(atPath: folder.thumbnailURL(for: id).path(percentEncoded: false)))
        }
    }

    /// Writes the cards the folder home UI tests read, from the fixture's letters: the VW Golf (Car details, both
    /// Kestrel policies, the TÜV report, a car tax the owner typed), a sold Opel Corsa under Earlier, a "New car: BMW
    /// 320d · B-CD 567?" asked by two letters, and Lindenstr. 12 from the lease with a line the owner added and the
    /// home contents number typed (`Numbered.homeContents`, the Inbox scan the iPhone files by number). The
    /// Heimschutz policy and the Norvik payslip stay unread for cards, so Apartment and Work ask for Read folder again.
    /// Run by hand after the letters: `DOM_MAKE_FIXTURE_CARDS=1 swift test --package-path Packages/DomCore --filter FixtureLetters`.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["DOM_MAKE_FIXTURE_CARDS"] == "1"))
    func writeCards() throws {
        let root = URL(filePath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "DomUITests/Fixture/Dom", directoryHint: .isDirectory)
        let folder = DomFolder(root: root)
        let store = DetailsStore(folder: folder)
        let cards = CardStore(folder: folder)
        let now = ISO8601DateFormatter().date(from: "2026-11-30T09:00:00Z")!
        #expect(cards.cards().isEmpty, "Starts from a fixture without cards")
        let letters = try store.all()
        func letter(_ sender: String, _ date: Day) throws -> DocumentDetails {
            try #require(letters.first { $0.sender == sender && $0.documentDate == date })
        }
        func fill(_ card: Card, _ details: DocumentDetails, _ slot: String, _ values: [String: String]) throws -> Card {
            let reading = CardReading(letter: CardLetter(details: details), slot: slot, values: values)
            return try cards.write(CardFiller.fill(try #require(try cards.read(card.path)), with: reading, now: now))
        }
        func read(_ details: DocumentDetails, question: CardQuestion? = nil) throws {
            var details = try #require(try store.read(details.id))
            details.cardsRead = now
            details.cardQuestion = question
            try store.write(details)
        }

        var golf = try cards.create(kind: .car, title: Self.thing, inTopFolder: "Car")
        let registration = try letter("KBA", Self.day(2019, 5, 2))
        golf = try fill(golf, registration, "vehicle", ["makeAndModel": "VW Golf", "plate": "K-AB 1234", "firstRegistration": "2019-05-02"])
        let policies = [try letter("Kestrel", Self.day(2025, 11, 10)), try letter("Kestrel", Self.day(2026, 11, 12))]
        for (policy, (perYear, end)) in zip(policies, [("612.00 EUR", "2035-12-31"), ("624.00 EUR", "2036-12-31")]) {
            golf = try fill(golf, policy, "insurance", [
                "insurer": "Kestrel", "covers": "car", "policyNumber": "AL-4471102", "costPerYear": perYear, "start": "2026-01-01",
                "end": end, "noticePeriod": "1 month",
            ])
        }
        let tuev = try letter("TUV Sud", Self.day(2026, 3, 1))
        golf = try fill(golf, tuev, "tuv", ["lastDone": "2026-03-01", "nextDue": "2036-03-01"])
        golf.file.setValue("148.00 EUR", atLine: try #require(golf.slot("carTax")?.field("costPerYear")).line)
        try cards.write(golf)

        var opel = try cards.create(kind: .car, title: "Opel Corsa · K-XY 99", inTopFolder: "Car")
        opel.file.setStatus(.past("sold", Self.day(2023, 6, 30)))
        opel.file.setValue("Opel Corsa", atLine: try #require(opel.slot("vehicle")?.field("makeAndModel")).line)
        opel.file.setValue("K-XY 99", atLine: try #require(opel.slot("vehicle")?.field("plate")).line)
        try cards.write(opel)

        let bmw = { (insurer: String, perYear: String) in
            CardQuestion(
                kind: .car, title: "BMW 320d · B-CD 567", slot: "insurance",
                identity: ["makeAndModel": "BMW 320d", "plate": "B-CD 567"], values: ["insurer": insurer, "costPerYear": perYear]
            )
        }
        for details in [registration, tuev, try letter("Kestrel", Self.day(2026, 3, 14))] + policies { try read(details) }
        try read(try letter("HKV", Self.day(2026, 11, 2)), question: bmw("HKV", "1490.64 EUR"))
        try read(try letter("Kestrel", Self.day(2026, 6, 2)), question: bmw("Kestrel", "1380.00 EUR"))

        var home = try cards.create(kind: .home, title: "Lindenstr. 12", inTopFolder: "Apartment")
        let lease = try letter("Hausverwaltung Meier", Self.day(2024, 2, 1))
        home = try fill(home, lease, "home", ["address": "Lindenstr. 12, 10115 Berlin", "sizeSquareMetres": "72", "rooms": "3"])
        home = try fill(home, lease, "lease", [
            "landlord": "Hausverwaltung Meier", "rent": "1450.00 EUR", "extraCosts": "220.00 EUR", "deposit": "4350.00 EUR",
            "start": "2024-03-01", "noticePeriod": "3 months",
        ])
        home.file.addField("Parking space", value: "no. 14", toSectionAt: try #require(home.slot("lease")).file.line)
        let contents = try #require(home.slot("homeContents"))
        home.file.setValue("Heimschutz", atLine: try #require(contents.field("insurer")).line)
        home.file.setValue("40-112-993", atLine: try #require(contents.field("policyNumber")).line)
        try cards.write(home)
        try read(lease)
    }

    /// Made-up bills the iPhone shows before the Mac reads them. `electricity` is in the fixture's Inbox; `water` (no
    /// labelled recipient, so no GiroCode) and `serviceCharges` (its saved second reading holds another valid IBAN) are
    /// in `DomUITests/Fixture/Bills`, which a UI test copies into the fixture copy. Published test IBANs only.
    enum Bills {
        static let electricity = NumberLetter(sender: "Lichtwerke", lines: [
            "Lichtwerke GmbH (made up)", "Rechnung November 2026", "Rechnungsnummer RE-2026-11-5120", "Rechnungsbetrag 84,20 EUR",
            "zahlbar bis 17.12.2026", "Empfänger: Lichtwerke GmbH", "IBAN DE89 3704 0044 0532 0130 00", "Made-up letter for Dom's tests.",
        ])
        static let water = NumberLetter(sender: "Wasserwerk Nordheim", lines: [
            "Wasserwerk Nordheim (made up)", "Abrechnung Wasser 2026", "Gesamtbetrag 312,40 EUR", "IBAN DE02 1203 0000 0000 2020 51",
            "Verwendungszweck: Kunde 55-1020", "Made-up letter for Dom's tests.",
        ])
        static let serviceCharges = NumberLetter(sender: "Hausverwaltung Example", lines: [
            "Hausverwaltung Example (made up)", "Nebenkostenabrechnung 2025", "Zahlbetrag 145,00 EUR", "fällig am 15.01.2027",
            "Kontoinhaber: Hausverwaltung Example", "IBAN DE89 3704 0044 0532 0130 00", "Made-up letter for Dom's tests.",
        ])
        /// The service charges as if Vision had read another valid IBAN.
        static let serviceChargesVision = serviceCharges.text.replacingOccurrences(
            of: "DE89 3704 0044 0532 0130 00", with: "DE02 1203 0000 0000 2020 51"
        )
    }

    @Test func theBillsReadAsDesigned() throws {
        let today = Self.day(2026, 11, 4)
        let electricity = TextFindings.find(text: Bills.electricity.text, second: nil, scanDay: today, today: today)
        #expect(electricity.total == Amount(minor: 8420, currency: "EUR"))
        #expect(electricity.payBy == Self.day(2026, 12, 17))
        #expect(electricity.payment?.iban == "DE89370400440532013000")
        #expect(electricity.payment?.recipient == "Lichtwerke GmbH")
        #expect(electricity.payment.flatMap { GiroCode.payload($0, amount: electricity.total) } != nil)

        let water = TextFindings.find(text: Bills.water.text, second: nil, scanDay: today, today: today)
        #expect(water.total == Amount(minor: 31240, currency: "EUR"))
        #expect(water.payBy == nil)
        #expect(water.payment?.iban == "DE02120300000000202051")
        #expect(water.payment?.recipient == nil)
        #expect(water.payment.flatMap { GiroCode.payload($0, amount: water.total) } == nil)

        let second = SecondReading(vision: Bills.serviceChargesVision)
        let charges = TextFindings.find(text: Bills.serviceCharges.text, second: second, scanDay: today, today: today)
        #expect(charges.total == Amount(minor: 14500, currency: "EUR"))
        #expect(charges.payBy == Self.day(2027, 1, 15))
        #expect(charges.payment?.iban == "DE89370400440532013000", "The own text's IBAN is kept")
        #expect(charges.payment?.readingsDiffer == true)
    }

    /// Writes Other's Me card the Me page UI tests read: Alex Example and Lindenstr. 12 (moved in 1 Aug 2023) from a
    /// made-up Meldebescheinigung filed in Other, an earlier address in Augsburg and the ID card the owner typed.
    /// Run by hand once: `DOM_MAKE_FIXTURE_ME=1 swift test --package-path Packages/DomCore --filter FixtureLetters`.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["DOM_MAKE_FIXTURE_ME"] == "1"))
    func writeMe() throws {
        let root = URL(filePath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "DomUITests/Fixture/Dom", directoryHint: .isDirectory)
        let folder = DomFolder(root: root)
        let cards = CardStore(folder: folder)
        #expect(cards.cards(inTopFolder: "Other").isEmpty, "Starts from a fixture without a Me card")
        let date = Self.day(2023, 8, 2)
        let name = "\(date) · Bürgeramt Mitte · Registration certificate · Lindenstr. 12.pdf"
        let url = root.appending(path: "Other/\(name)", directoryHint: .notDirectory)
        let pdf = Self.pdf(lines: ["Bürgeramt Mitte (made up)", "Meldebescheinigung, Alex Example", "Lindenstr. 12, 10115 Berlin", "Einzugsdatum: 01.08.2023", "Made-up letter for Dom's tests."])
        try pdf.write(to: url)
        let id = try DocumentID.of(fileAt: url)
        let addedAt = ISO8601DateFormatter().date(from: "2023-08-02T10:05:00Z")!
        let now = ISO8601DateFormatter().date(from: "2026-11-30T09:00:00Z")!
        var details = DocumentDetails(
            id: id, state: .filed, folder: "Other", fileName: name, fileSize: Int64(pdf.count),
            originalFileName: "Scan 2023-08-02 at 10.00.00.pdf", addedAt: addedAt
        )
        details.done = Done(renamed: true, tagged: true, reminder: true, event: true)
        details.pageCount = 1
        details.readAt = addedAt
        details.sender = "Bürgeramt Mitte"
        details.type = "Registration certificate"
        details.subject = "Lindenstr. 12"
        details.documentDate = date
        details.suggestedFolder = "Other"
        details.cardsRead = now
        try DetailsStore(folder: folder).write(details)
        _ = try ThumbnailMaker.makeIfMissing(for: id, fromPDFAt: url, in: folder)

        var me = try cards.create(kind: .person, title: CardKind.meTitle, inTopFolder: "Other")
        let letter = CardLetter(details: details)
        me = CardFiller.fill(me, with: CardReading(letter: letter, slot: "person", values: ["name": "Alex Example"]), now: now)
        me = CardFiller.fill(me, with: CardReading(letter: letter, slot: "address", values: [
            "address": "Lindenstr. 12, 10115 Berlin", "movedIn": "2023-08-01",
        ]), now: now)
        me.file.addSection("Address · Hauptstraße 3, Augsburg", labels: ["Address", "Moved in", "Moved out"])
        let earlier = try #require(me.slots.last)
        for (key, value) in [("address", "Hauptstraße 3, Augsburg"), ("movedIn", "2018-04-01"), ("movedOut", "2023-07-31")] {
            me.file.setValue(value, atLine: try #require(earlier.field(key)).line)
        }
        let idCard = try #require(me.slot("idCard"))
        me.file.setValue("L01X00T47", atLine: try #require(idCard.field("number")).line)
        me.file.setValue("2031-03-03", atLine: try #require(idCard.field("expiresOn")).line)
        try cards.write(me)
    }

    /// Writes a ready Inbox letter to Jamie Muster that asks "Not for you?" (Alex Example is the owner): no to-do, no
    /// due date, so It's for me makes nothing in Reminders or Calendar.
    /// Run by hand once: `DOM_MAKE_FIXTURE_NOT_FOR_YOU=1 swift test --package-path Packages/DomCore --filter FixtureLetters`.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["DOM_MAKE_FIXTURE_NOT_FOR_YOU"] == "1"))
    func writeNotForYou() throws {
        let root = URL(filePath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "DomUITests/Fixture/Dom", directoryHint: .isDirectory)
        let folder = DomFolder(root: root)
        let date = Self.day(2026, 11, 1)
        let name = "\(date) · Sportverein Example · Membership letter · 2027.pdf"
        let url = root.appending(path: "Inbox/\(name)", directoryHint: .notDirectory)
        let pdf = Self.pdf(lines: [
            "Sportverein Example (made up)", "Frau Jamie Muster", "Lindenstr. 12, 10115 Berlin", "Mitgliedschaft 2027",
            "Made-up letter for Dom's tests.",
        ])
        try pdf.write(to: url)
        let id = try DocumentID.of(fileAt: url)
        let addedAt = ISO8601DateFormatter().date(from: "2026-11-01T09:20:00Z")!
        var details = DocumentDetails(
            id: id, state: .ready, folder: DomFolder.inboxName, fileName: name, fileSize: Int64(pdf.count),
            originalFileName: "Scan 2026-11-01 at 10.20.00.pdf", addedAt: addedAt
        )
        details.done = Done(renamed: true, tagged: true, reminder: true, event: true)
        details.pageCount = 1
        details.readAt = addedAt.addingTimeInterval(90)
        details.sender = "Sportverein Example"
        details.addressee = "Jamie Muster"
        details.type = "Membership letter"
        details.subject = "2027"
        details.documentDate = date
        details.suggestedFolder = "Other"
        details.forYou = .asking
        #expect(AddresseeCheck.isSomeoneElse(addressee: details.addressee, names: ["Alex Example"], rules: SortingRules()))
        try DetailsStore(folder: folder).write(details)
        _ = try ThumbnailMaker.makeIfMissing(for: id, fromPDFAt: url, in: folder)
    }

    /// Run by hand after changing `Bills`:
    /// `DOM_MAKE_FIXTURE_BILLS=1 swift test --package-path Packages/DomCore --filter FixtureLetters`.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["DOM_MAKE_FIXTURE_BILLS"] == "1"))
    func writeBills() throws {
        let fixture = URL(filePath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "DomUITests/Fixture", directoryHint: .isDirectory)
        func write(_ letter: NumberLetter, as name: String, in root: URL) throws -> DocumentID {
            let inbox = root.appending(path: "Inbox", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
            let url = inbox.appending(path: name, directoryHint: .notDirectory)
            try Self.pdf(lines: letter.lines).write(to: url)
            return try DocumentID.of(fileAt: url)
        }
        _ = try write(Bills.electricity, as: "Scan 2026-11-04 at 10.00.00.pdf", in: fixture.appending(path: "Dom", directoryHint: .isDirectory))
        let bills = fixture.appending(path: "Bills", directoryHint: .isDirectory)
        _ = try write(Bills.water, as: "Scan 2026-11-05 at 10.00.00.pdf", in: bills)
        let charges = try write(Bills.serviceCharges, as: "Scan 2026-11-06 at 10.00.00.pdf", in: bills)
        let store = DetailsStore(folder: DomFolder(root: bills))
        try store.writeText(Bills.serviceCharges.text, for: charges)
        try? FileManager.default.removeItem(at: DomFolder(root: bills).secondTextURL(for: charges))
        try store.addSecondText(SecondReading(vision: Bills.serviceChargesVision), for: charges)
    }

    /// A one-page PDF with the lines in Helvetica (Windows Latin-1, for "Ü").
    static func pdf(lines: [String]) -> Data {
        let text = "BT /F1 14 Tf 72 760 Td 18 TL " + lines.map { "(\($0)) Tj T*" }.joined(separator: " ") + " ET"
        let objects = [
            "<< /Type /Catalog /Pages 2 0 R >>",
            "<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
            "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >>",
            "<< /Length \(text.count) >>\nstream\n\(text)\nendstream",
            "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>",
        ]
        var body = "%PDF-1.4\n"
        var offsets: [Int] = []
        for (index, object) in objects.enumerated() {
            offsets.append(body.data(using: .isoLatin1)!.count)
            body += "\(index + 1) 0 obj\n\(object)\nendobj\n"
        }
        let xref = body.data(using: .isoLatin1)!.count
        body += "xref\n0 \(objects.count + 1)\n0000000000 65535 f \n"
        body += offsets.map { String(format: "%010d 00000 n \n", $0) }.joined()
        body += "trailer\n<< /Size \(objects.count + 1) /Root 1 0 R >>\nstartxref\n\(xref)\n%%EOF\n"
        return body.data(using: .isoLatin1)!
    }
}
