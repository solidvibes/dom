import CoreGraphics
import CoreText
import DomCore
import DomSorting
import Foundation
import Testing

/// Writes the made-up letters of a US household that people see: "Try with sample letters", `scripts/run-app.sh` and
/// the store screenshots (`Samples/Dom/`). Every name, address and number is invented. The UI tests keep their own
/// letters in `DomUITests/Fixture/Dom`. Run by hand after changing the table below; it starts from an empty folder:
/// `DOM_MAKE_SAMPLE_LETTERS=1 swift test --package-path Packages/DomCore --filter SampleLetterMaker`.
struct SampleLetterMaker {
    struct Letter {
        var folder: String
        var date: Day
        var sender: String
        var senderFull: String
        var type: String
        var subject: String
        var heading: String
        var body: [String]
        var rows: [(String, String)] = []
        var accent: (CGFloat, CGFloat, CGFloat)
        var amount: Amount?
        var dueDate: Day?
        var toDo: String?
        var payment: PaymentMark?
        var labels: [String]?
        var rule: String?
        var card: CardFill?
        var inbox: Bool { folder == DomFolder.inboxName }
    }

    /// What a filed letter put on a card, as the reader would: one section's values and, on the letter that names the
    /// thing best, its identity (so the identity section credits that letter).
    struct CardFill {
        var card: String
        var slot: String
        var values: [String: String]
        var identity: [String: String] = [:]
    }

    /// The household's cards, by key: their kind, top folder, title and plain ASCII file name.
    static let cards: [(key: String, kind: CardKind, folder: String, title: String, file: String)] = [
        ("car", .car, "Car", "Trailmark SUV · 8LMN204", "Trailmark SUV"),
        ("home", .home, "Apartment", "418 Willowmere Ct", "418 Willowmere Ct"),
        ("health", .person, "Health", CardKind.meTitle, CardKind.meTitle),
        ("bank", .person, "Bank & Tax", CardKind.meTitle, CardKind.meTitle),
        ("other", .person, "Other", CardKind.meTitle, CardKind.meTitle),
        ("work", .employer, "Work", "Northmere Labs", "Northmere Labs"),
    ]

    /// Values the owner typed on a card: card key, section, values.
    static let typed: [(card: String, slot: String, values: [String: String])] = [
        ("other", "person", ["name": "Jordan Ellis"]),
        ("other", "passport", ["expiresOn": "2031-05-19"]),
        ("car", "carTax", ["costPerYear": "212.00 USD"]),
    ]

    static func day(_ year: Int, _ month: Int, _ day: Int) -> Day { Day(year: year, month: month, day: day)! }

    static func dollars(_ cents: Int64) -> Amount { Amount(minor: cents, currency: "USD") }

    static let household = ["Jordan & Casey Ellis", "418 Willowmere Ct, Apt 3B", "Linden Falls, OR 97999"]

    static let rules: [(id: String, name: String, folder: String)] = [
        ("sample-rule-tallow-creek", "Tallow Creek Electric", "Apartment/Energy"),
        ("sample-rule-linden-county", "Linden County Tax Office", "Bank & Tax/Tax"),
    ]

    /// Folders that hold no letter yet but are suggested or shown.
    static let emptyFolders = ["Apartment/Energy", "Health/Bills", "Car/Tax & Fees"]

    static var letters: [Letter] {
        let me = ["name": "Jordan Ellis"]
        let car = ["makeAndModel": "Trailmark SUV", "plate": "8LMN204"]
        let home = ["address": "418 Willowmere Ct, Apt 3B, Linden Falls, OR 97999"]

        let power = (CGFloat(0.85), CGFloat(0.55), CGFloat(0.1))
        let insurer = (CGFloat(0.13), CGFloat(0.42), CGFloat(0.33))
        let county = (CGFloat(0.2), CGFloat(0.27), CGFloat(0.45))
        let dental = (CGFloat(0.15), CGFloat(0.6), CGFloat(0.65))
        let school = (CGFloat(0.75), CGFloat(0.2), CGFloat(0.2))
        let landlord = (CGFloat(0.35), CGFloat(0.45), CGFloat(0.25))
        let bank = (CGFloat(0.55), CGFloat(0.12), CGFloat(0.2))
        let neutral = (CGFloat(0.3), CGFloat(0.3), CGFloat(0.32))

        return [
            Letter(
                folder: "Inbox", date: day(2026, 11, 24), sender: "Tallow Creek Electric", senderFull: "Tallow Creek Electric Co-op",
                type: "Electric bill", subject: "November", heading: "Your electric bill for November",
                body: ["Thank you for being a member. Your bill for service from", "October 22 to November 21 is ready."],
                rows: [("Energy used", "612 kWh"), ("Amount due", "$84.20"), ("Due date", "December 15, 2026")],
                accent: power, amount: dollars(8_420), dueDate: day(2026, 12, 15), toDo: "Pay Tallow Creek Electric $84.20",
                payment: .toPay, labels: ["Electricity"], rule: "sample-rule-tallow-creek"
            ),
            Letter(
                folder: "Inbox", date: day(2026, 11, 20), sender: "Bramblewood Auto", senderFull: "Bramblewood Auto Insurance",
                type: "Car insurance", subject: "Renewal", heading: "Your policy renews on January 1",
                body: ["Your auto policy BA-220417 for the Trailmark SUV renews", "for another year. Your new premium is below."],
                rows: [("Policy", "BA-220417"), ("Premium, 12 months", "$1,312.00"), ("First payment due", "December 28, 2026")],
                accent: insurer, amount: dollars(131_200), dueDate: day(2026, 12, 28), toDo: "Pay Bramblewood Auto $1,312.00",
                payment: .toPay, labels: ["Car insurance"]
            ),
            Letter(
                folder: "Inbox", date: day(2026, 11, 18), sender: "Linden County Tax Office", senderFull: "Linden County Tax Office",
                type: "Notice", subject: "Tax 2025", heading: "Notice about your 2025 return",
                body: ["We have processed your 2025 return. No action is needed.", "Keep this notice with your tax records."],
                rows: [("Tax year", "2025"), ("Status", "Processed"), ("Refund", "$214.00")],
                accent: county, rule: "sample-rule-linden-county"
            ),
            Letter(
                folder: "Inbox", date: day(2026, 11, 26), sender: "Juniper Lane Dental", senderFull: "Juniper Lane Dental Group",
                type: "Bill", subject: "Cleaning", heading: "Statement for your visit",
                body: ["Thank you for visiting us on November 12. Your plan paid", "its share; the balance below is yours."],
                rows: [("Cleaning and exam", "$185.00"), ("Plan paid", "$140.00"), ("You owe", "$45.00")],
                accent: dental, amount: dollars(4_500), dueDate: day(2026, 12, 20), toDo: "Pay Juniper Lane Dental $45.00",
                payment: .toPay, labels: ["Dentist"]
            ),
            Letter(
                folder: "Inbox", date: day(2026, 11, 28), sender: "Linden Falls Elementary", senderFull: "Linden Falls Elementary School",
                type: "School letter", subject: "Field trip", heading: "Field trip to the science museum",
                body: ["Grade 3 visits the science museum on December 11.", "Please sign and return the permission form by December 8."],
                rows: [("Date", "December 11, 2026"), ("Form due", "December 8, 2026")],
                accent: school, dueDate: day(2026, 12, 8), toDo: "Sign the field trip form", labels: ["School"]
            ),
            Letter(
                folder: "Inbox", date: day(2026, 11, 29), sender: "Willowmere Apartments", senderFull: "Willowmere Apartments",
                type: "Lease renewal", subject: "Apt 3B", heading: "Time to renew your lease",
                body: ["Your lease for Apt 3B ends on February 28. Let us know", "by December 31 whether you would like to renew."],
                rows: [("New rent", "$1,895.00 a month"), ("Reply by", "December 31, 2026")],
                accent: landlord, dueDate: day(2026, 12, 31), toDo: "Answer the lease renewal", labels: ["Lease"]
            ),
            Letter(
                folder: "Car/Insurance", date: day(2025, 12, 2), sender: "Bramblewood Auto", senderFull: "Bramblewood Auto Insurance",
                type: "Insurance policy", subject: "Car", heading: "Your auto policy",
                body: ["Here is your policy for the Trailmark SUV.", "Keep your insurance card in the car."],
                rows: [("Policy", "BA-220417"), ("Coverage", "Jan 1 – Dec 31, 2026"), ("Premium", "$1,284.00")],
                accent: insurer, card: CardFill(card: "car", slot: "insurance", values: [
                    "insurer": "Bramblewood Auto", "covers": "car", "policyNumber": "BA-220417", "costPerYear": "1284.00 USD",
                    "start": "2026-01-01", "end": "2026-12-31", "noticePeriod": "30 days",
                ])
            ),
            Letter(
                folder: "Car/Repairs & Service", date: day(2026, 6, 14), sender: "Copperline Auto Care", senderFull: "Copperline Auto Care",
                type: "Emissions test", subject: "Trailmark SUV", heading: "Emissions test certificate",
                body: ["Your vehicle passed the emissions test.", "The next test is due in two years."],
                rows: [("Result", "Pass"), ("Next test", "June 2028")],
                accent: neutral, card: CardFill(card: "car", slot: "tuv", values: ["lastDone": "2026-06-14", "nextDue": "2028-06-14"])
            ),
            Letter(
                folder: "Car/Purchase & Leasing", date: day(2023, 4, 8), sender: "State Motor Vehicles", senderFull: "State Motor Vehicles Division",
                type: "Registration", subject: "Trailmark SUV", heading: "Vehicle registration",
                body: ["This registration is valid for the vehicle below.", "Keep it in the vehicle."],
                rows: [("Plate", "8LMN204"), ("Vehicle", "Trailmark SUV")],
                accent: county, card: CardFill(card: "car", slot: "vehicle", values: ["firstRegistration": "2023-04-08"], identity: car)
            ),
            Letter(
                folder: "Apartment/Rent", date: day(2025, 12, 15), sender: "Willowmere Apartments", senderFull: "Willowmere Apartments",
                type: "Lease", subject: "Apt 3B", heading: "Residential lease",
                body: ["Lease for Apt 3B, 418 Willowmere Ct, Linden Falls.", "Rent is due on the first of each month."],
                rows: [("Rent", "$1,850.00 a month"), ("Deposit", "$1,850.00"), ("Term", "Jan 1, 2026 – Feb 28, 2027")],
                accent: landlord, card: CardFill(card: "home", slot: "lease", values: [
                    "landlord": "Willowmere Apartments", "rent": "1850.00 USD", "deposit": "1850.00 USD", "start": "2026-01-01",
                    "noticePeriod": "60 days",
                ], identity: home)
            ),
            Letter(
                folder: "Apartment/Insurance", date: day(2026, 1, 5), sender: "Ashgrove Home", senderFull: "Ashgrove Home Insurance",
                type: "Insurance policy", subject: "Renters", heading: "Your renters policy",
                body: ["Your belongings at Apt 3B are covered.", "Your policy renews each January."],
                rows: [("Premium", "$168.00 a year"), ("Renews", "January 5, 2027")],
                accent: insurer, card: CardFill(card: "home", slot: "homeContents", values: [
                    "insurer": "Ashgrove Home", "covers": "renters", "costPerYear": "168.00 USD", "start": "2026-01-05", "end": "2027-01-04",
                ])
            ),
            Letter(
                folder: "Apartment/Internet & Phone", date: day(2026, 3, 2), sender: "Wrenfield Fiber", senderFull: "Wrenfield Fiber",
                type: "Contract", subject: "Internet", heading: "Welcome to Wrenfield Fiber",
                body: ["Your home internet is ready.", "Your plan and price are below."],
                rows: [("Plan", "Fiber 500"), ("Price", "$55.00 a month")],
                accent: dental, card: CardFill(card: "home", slot: "internet", values: [
                    "provider": "Wrenfield Fiber", "costPerMonth": "55.00 USD", "start": "2026-03-01", "minimumTermUntil": "2027-02-28",
                ])
            ),
            Letter(
                folder: "Bank & Tax/Bank", date: day(2026, 11, 5), sender: "Harborlight Card", senderFull: "Harborlight Card Services",
                type: "Statement", subject: "October", heading: "Your October statement",
                body: ["Your balance is paid in full by autopay", "on November 25."],
                rows: [("Statement balance", "$1,240.18"), ("Autopay", "November 25, 2026")],
                accent: bank, amount: dollars(124_018), payment: .paid
            ),
            Letter(
                folder: "Bank & Tax/Tax", date: day(2026, 4, 10), sender: "Linden County Tax Office", senderFull: "Linden County Tax Office",
                type: "Tax return", subject: "2025", heading: "We received your 2025 return",
                body: ["Thank you for filing on time.", "We will write again once it is processed."],
                accent: county, card: CardFill(card: "bank", slot: "tax", values: ["taxOffice": "Linden County Tax Office"], identity: me)
            ),
            Letter(
                folder: "Health/Insurance", date: day(2026, 1, 2), sender: "Tidewell Health", senderFull: "Tidewell Health Plan",
                type: "Insurance card", subject: "2026", heading: "Your 2026 member cards",
                body: ["Your new member cards are enclosed.", "Show them at every visit."],
                rows: [("Member", "Jordan Ellis"), ("Member ID", "TWH-5582-0193"), ("Monthly premium", "$412.00")],
                accent: dental, card: CardFill(card: "health", slot: "health", values: [
                    "insurer": "Tidewell Health", "memberNumber": "TWH-5582-0193", "costPerMonth": "412.00 USD",
                ], identity: me)
            ),
            Letter(
                folder: "Work/Northmere Labs/Payroll", date: day(2026, 10, 31), sender: "Northmere Labs", senderFull: "Northmere Labs",
                type: "Pay stub", subject: "October", heading: "Pay stub, October 2026",
                body: ["Pay period October 1 – October 31."],
                rows: [("Employee", "Jordan Ellis"), ("Employee since", "March 1, 2021")],
                accent: neutral, card: CardFill(card: "work", slot: "job", values: ["start": "2021-03-01"], identity: ["employer": "Northmere Labs"])
            ),
            Letter(
                folder: "Other", date: day(2026, 9, 2), sender: "Linden Falls Elementary", senderFull: "Linden Falls Elementary School",
                type: "School letter", subject: "Welcome back", heading: "Welcome back to school",
                body: ["We are happy to see everyone again.", "The school calendar for the year is enclosed."],
                accent: school
            ),
        ]
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["DOM_MAKE_SAMPLE_LETTERS"] == "1"))
    func write() throws {
        let root = URL(filePath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Samples/Dom", directoryHint: .isDirectory)
        let manager = FileManager.default
        if manager.fileExists(atPath: root.path(percentEncoded: false)) { try manager.removeItem(at: root) }
        let folder = DomFolder(root: root)
        for name in DomFolder.builtInFolders.map(\.name) + [DomFolder.inboxName] + Self.emptyFolders {
            let url = root.appending(path: name, directoryHint: .isDirectory)
            try manager.createDirectory(at: url, withIntermediateDirectories: true)
            try Data().write(to: url.appending(path: ".keep"))
        }
        let store = DetailsStore(folder: folder)
        var fills: [(CardLetter, CardFill)] = []
        for letter in Self.letters {
            let name = "\(letter.date) · \(letter.sender) · \(letter.type) · \(letter.subject).pdf"
            let directory = root.appending(path: letter.folder, directoryHint: .isDirectory)
            try manager.createDirectory(at: directory, withIntermediateDirectories: true)
            let url = directory.appending(path: name, directoryHint: .notDirectory)
            let pdf = Self.pdf(for: letter)
            try pdf.write(to: url)
            let id = try DocumentID.of(fileAt: url)
            let addedAt = ISO8601DateFormatter().date(from: "\(letter.date)T17:02:11Z")!
            var details = DocumentDetails(
                id: id, state: letter.inbox ? .ready : .filed, folder: letter.folder, fileName: name, fileSize: Int64(pdf.count),
                originalFileName: "Scan \(letter.date) at 18.02.11.pdf", addedAt: addedAt
            )
            details.done = letter.inbox ? Done(renamed: true, tagged: true) : Done(renamed: true, tagged: true, reminder: true, event: true)
            details.pageCount = 1
            details.readAt = addedAt.addingTimeInterval(90)
            details.sender = letter.sender
            details.senderFull = letter.senderFull
            details.type = letter.type
            details.subject = letter.subject
            details.documentDate = letter.date
            details.amount = letter.amount
            details.dueDate = letter.dueDate
            details.toDo = letter.toDo
            details.payment = letter.payment
            details.labels = letter.labels
            details.suggestedByRule = letter.rule
            details.suggestedFolder = letter.inbox ? Self.suggestion(for: letter) : letter.folder
            if !letter.inbox { details.cardsRead = addedAt.addingTimeInterval(120) }
            try store.write(details)
            if let fill = letter.card { fills.append((CardLetter(details: details), fill)) }
            #expect(try ThumbnailMaker.makeIfMissing(for: id, fromPDFAt: url, in: folder))
        }
        try writeUnreadableScan(in: folder, store: store)
        try writeRules(in: folder)
        try writeCards(in: folder, fills: fills)
    }

    /// Makes each card and fills it from its letters, oldest first, through the reader's own `CardStore` and
    /// `CardFiller`; then the owner's typed values. A car's file name drops the " · plate" so it stays plain ASCII.
    private func writeCards(in folder: DomFolder, fills: [(CardLetter, CardFill)]) throws {
        let store = CardStore(folder: folder)
        var ids: [String: CardID] = [:]
        for card in Self.cards {
            var made = try store.create(kind: card.kind, title: card.file, inTopFolder: card.folder)
            made.file.setTitle(card.title)
            ids[card.key] = try store.write(made).id
        }
        for (letter, fill) in fills.sorted(by: { $0.0 < $1.0 }) {
            let reading = CardReading(letter: letter, slot: fill.slot, values: fill.values, identity: fill.identity)
            try store.update(ids[fill.card]!) { CardFiller.fill($0, with: reading, now: letter.added.addingTimeInterval(120)) }
        }
        let now = ISO8601DateFormatter().date(from: "2026-11-30T18:00:00Z")!
        for typed in Self.typed {
            let card = try #require(store.cards().first { $0.id == ids[typed.card] })
            try store.write(CardEditor.setting(typed.values, slot: typed.slot, on: card, today: Self.day(2026, 11, 30), now: now))
        }
    }

    static func suggestion(for letter: Letter) -> String {
        if let rule = letter.rule, let found = rules.first(where: { $0.id == rule }) { return found.folder }
        switch letter.sender {
        case "Bramblewood Auto": return "Car/Insurance"
        case "Juniper Lane Dental": return "Health/Bills"
        case "Willowmere Apartments": return "Apartment/Rent"
        default: return "Other"
        }
    }

    /// A scan too faint to read: it waits in the Inbox for a look, with no picture.
    private func writeUnreadableScan(in folder: DomFolder, store: DetailsStore) throws {
        let name = "Scan 2026-11-30 at 09.12.44.pdf"
        let url = folder.inbox.appending(path: name, directoryHint: .notDirectory)
        let pdf = Self.render { context in
            context.setFillColor(CGColor(gray: 0.93, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: Self.page.width, height: Self.page.height))
            context.setFillColor(CGColor(gray: 0.86, alpha: 1))
            for row in 0..<14 { context.fill(CGRect(x: 80, y: 640 - row * 34, width: 300 + (row * 37) % 120, height: 8)) }
        }
        try pdf.write(to: url)
        var details = DocumentDetails(
            id: try DocumentID.of(fileAt: url), state: .needsLook, folder: DomFolder.inboxName, fileName: name,
            fileSize: Int64(pdf.count), originalFileName: name, addedAt: ISO8601DateFormatter().date(from: "2026-11-30T17:12:44Z")!
        )
        details.needsLookReason = .unreadable
        details.pageCount = 1
        try store.write(details)
    }

    private func writeRules(in folder: DomFolder) throws {
        let rules = Self.rules.map { ["folder": $0.folder, "id": $0.id, "kind": "from", "name": $0.name] }
        let data = try JSONSerialization.data(withJSONObject: ["rules": rules, "schema": 1], options: [.prettyPrinted, .sortedKeys])
        try data.write(to: folder.dataFolder.appending(path: "rules.json"))
    }

    // MARK: - The letter on paper

    static let page = CGSize(width: 612, height: 792)

    static func render(_ draw: (CGContext) -> Void) -> Data {
        let data = NSMutableData()
        var box = CGRect(origin: .zero, size: page)
        let consumer = CGDataConsumer(data: data as CFMutableData)!
        let context = CGContext(consumer: consumer, mediaBox: &box, nil)!
        context.beginPDFPage(nil)
        draw(context)
        context.endPDFPage()
        context.closePDF()
        return data as Data
    }

    static func pdf(for letter: Letter) -> Data {
        render { context in
            let (r, g, b) = letter.accent
            let accent = CGColor(red: r, green: g, blue: b, alpha: 1)
            let ink = CGColor(red: 0.12, green: 0.11, blue: 0.1, alpha: 1)
            let grey = CGColor(red: 0.45, green: 0.44, blue: 0.42, alpha: 1)
            context.setFillColor(accent)
            context.fill(CGRect(x: 0, y: page.height - 14, width: page.width, height: 14))
            context.fillEllipse(in: CGRect(x: 64, y: 700, width: 34, height: 34))
            text(letter.senderFull, at: CGPoint(x: 108, y: 718), size: 17, bold: true, color: ink, in: context)
            text("Made-up sender · 100 Example Way, Linden Falls, OR 97999", at: CGPoint(x: 108, y: 702), size: 8.5, color: grey, in: context)
            for (index, line) in household.enumerated() {
                text(line, at: CGPoint(x: 64, y: 630 - CGFloat(index) * 15), size: 10.5, color: ink, in: context)
            }
            text(letter.date.usLong, at: CGPoint(x: 400, y: 630), size: 10.5, color: grey, in: context)
            text(letter.heading, at: CGPoint(x: 64, y: 548), size: 19, bold: true, color: ink, in: context)
            var y: CGFloat = 520
            for line in letter.body {
                text(line, at: CGPoint(x: 64, y: y), size: 11, color: ink, in: context)
                y -= 17
            }
            if !letter.rows.isEmpty {
                y -= 18
                context.setFillColor(CGColor(red: r, green: g, blue: b, alpha: 0.08))
                let height = CGFloat(letter.rows.count) * 26 + 14
                context.fill(CGRect(x: 64, y: y - height + 18, width: page.width - 128, height: height))
                for (label, value) in letter.rows {
                    text(label, at: CGPoint(x: 80, y: y), size: 11, color: grey, in: context)
                    text(value, at: CGPoint(x: 360, y: y), size: 11, bold: true, color: ink, in: context)
                    y -= 26
                }
            }
            context.setFillColor(CGColor(gray: 0.9, alpha: 1))
            for row in 0..<5 { context.fill(CGRect(x: 64, y: y - 40 - CGFloat(row) * 16, width: 420 - CGFloat(row % 3) * 60, height: 6)) }
            text("This is a made-up letter for trying Dom.", at: CGPoint(x: 64, y: 60), size: 8.5, color: grey, in: context)
        }
    }

    static func text(_ string: String, at point: CGPoint, size: CGFloat, bold: Bool = false, color: CGColor, in context: CGContext) {
        let font = CTFontCreateWithName((bold ? "Helvetica-Bold" : "Helvetica") as CFString, size, nil)
        let attributed = NSAttributedString(string: string, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
        ])
        let line = CTLineCreateWithAttributedString(attributed)
        context.textPosition = point
        CTLineDraw(line, context)
    }
}

private extension Day {
    var usLong: String {
        let months = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
        return "\(months[month - 1]) \(day), \(year)"
    }
}
