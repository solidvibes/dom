@testable import DomCore
import Foundation
import Testing

struct DetailsStoreTests {
    let id = DocumentID(hex: String(repeating: "1f", count: 32))!

    func sample() -> DocumentDetails {
        var details = DocumentDetails(
            id: id, state: .ready, folder: "Inbox", fileName: "2026-10-28 · Stadtwerke · Bill · October.pdf",
            fileSize: 182_344, originalFileName: "Scan 31 Oct 2026 at 21.14.pdf",
            addedAt: Date(timeIntervalSince1970: 1_793_481_243)
        )
        details.done = Done(renamed: true, tagged: false, reminder: true, event: false)
        details.pageCount = 2
        details.sender = "Stadtwerke"
        details.type = "Bill"
        details.subject = "October"
        details.documentDate = Day(year: 2026, month: 10, day: 28)
        details.dueDate = Day(year: 2026, month: 11, day: 15)
        details.amount = Amount(minor: 8420, currency: "EUR")
        details.toDo = "Pay Stadtwerke €84.20"
        details.suggestedFolder = "Apartment"
        details.reminder = ExternalItem(externalID: "made-up-reminder")
        return details
    }

    @Test func roundTrip() throws {
        let temp = try TempFolder()
        let store = DetailsStore(folder: DomFolder(root: temp.url))
        let details = sample()
        try store.write(details)
        #expect(try store.read(id) == details)
        let json = try String(contentsOf: store.folder.detailsURL(for: id), encoding: .utf8)
        #expect(json.contains("\"schema\" : 1"))
        #expect(json.contains("\"dueDate\" : \"2026-11-15\""))
        #expect(json.contains("\"minor\" : 8420"))
    }

    @Test func paperCopyAndLinkedEventsRoundTrip() throws {
        let temp = try TempFolder()
        let store = DetailsStore(folder: DomFolder(root: temp.url))
        var details = sample()
        details.paperCopy = PaperCopy(status: .kept, place: "  Blue binder ")
        details.linkedEvents = ["made-up-event"]
        try store.write(details)
        #expect(try store.read(id) == details)
        #expect(details.paperCopy?.place == "Blue binder")
        let fields = try JSONDecoder().decode(DetailsStore.Fields.self, from: Data(contentsOf: store.folder.detailsURL(for: id)))
        #expect(fields["paperCopy"] == .object(["status": .string("kept"), "place": .string("Blue binder")]))
        #expect(fields["linkedEvents"] == .array([.string("made-up-event")]))
        #expect(PaperCopy(status: .toPutAway, place: "Blue binder").place == nil)
    }

    @Test func addresseeAndSuggestedByRuleRoundTripAndARuleMarkIsRemoved() throws {
        let temp = try TempFolder()
        let store = DetailsStore(folder: DomFolder(root: temp.url))
        var details = sample()
        details.addressee = "Example Ventures GmbH"
        details.suggestedByRule = "made-up-rule"
        try store.write(details)
        #expect(try store.read(id) == details)
        details.suggestedByRule = nil
        try store.write(details)
        let fields = try JSONDecoder().decode(DetailsStore.Fields.self, from: Data(contentsOf: store.folder.detailsURL(for: id)))
        #expect(fields["suggestedByRule"] == nil)
        #expect(fields["addressee"] == .string("Example Ventures GmbH"))
        #expect(fields["schema"] == .integer(1))
    }

    @Test func fileWithoutTheNewFieldsDecodes() throws {
        let temp = try TempFolder()
        let store = DetailsStore(folder: DomFolder(root: temp.url))
        try store.write(sample())
        let fields = try JSONDecoder().decode(DetailsStore.Fields.self, from: Data(contentsOf: store.folder.detailsURL(for: id)))
        #expect(fields["paperCopy"] == nil)
        #expect(fields["linkedEvents"] == nil)
        let details = try #require(try store.read(id))
        #expect(details.paperCopy == nil)
        #expect(details.linkedEvents == nil)
    }

    @Test func labelsAndAFolderPathRoundTrip() throws {
        let temp = try TempFolder()
        let store = DetailsStore(folder: DomFolder(root: temp.url))
        var details = sample()
        details.folder = "Work/Norvik GmbH"
        details.suggestedFolder = "Work/Norvik GmbH/Payroll"
        details.labels = ["Payroll", "Norvik GmbH"]
        details.labelTags = ["Payroll"]
        try store.write(details)
        #expect(try store.read(id) == details)
        let fields = try JSONDecoder().decode(DetailsStore.Fields.self, from: Data(contentsOf: store.folder.detailsURL(for: id)))
        #expect(fields["folder"] == .string("Work/Norvik GmbH"))
        #expect(fields["labels"] == .array([.string("Payroll"), .string("Norvik GmbH")]))
        #expect(fields["labelTags"] == .array([.string("Payroll")]))
        #expect(fields["schema"] == .integer(1))
    }

    @Test func oldDetailsWithoutLabelsDecode() throws {
        let temp = try TempFolder()
        let store = DetailsStore(folder: DomFolder(root: temp.url))
        var details = sample()
        details.suggestedFolder = "Work/Norvik GmbH"
        try store.write(details)
        let fields = try JSONDecoder().decode(DetailsStore.Fields.self, from: Data(contentsOf: store.folder.detailsURL(for: id)))
        #expect(fields["labels"] == nil)
        #expect(fields["labelTags"] == nil)
        let read = try #require(try store.read(id))
        #expect(read.labels == nil)
        #expect(read.labelTags == nil)
        #expect(read.suggestedFolder == "Work/Norvik GmbH")
    }

    @Test func paymentRoundTripsAndAnOldFileWithoutItDecodes() throws {
        let temp = try TempFolder()
        let store = DetailsStore(folder: DomFolder(root: temp.url))
        try store.write(sample())
        let old = try #require(try store.read(id))
        #expect(old.payment == nil && old.paymentByOwner == nil)

        var details = sample()
        details.payment = .toPay
        details.paymentByOwner = true
        try store.write(details)
        #expect(try store.read(id) == details)
        let fields = try JSONDecoder().decode(DetailsStore.Fields.self, from: Data(contentsOf: store.folder.detailsURL(for: id)))
        #expect(fields["payment"] == .string("toPay"))
        #expect(fields["paymentByOwner"] == .bool(true))
    }

    /// An odd value (from a newer app) reads as not set and stays in the file, like a key Dom doesn't know.
    @Test func anUnknownPaymentValueIsKeptOnWrite() throws {
        let temp = try TempFolder()
        let store = DetailsStore(folder: DomFolder(root: temp.url))
        try store.write(sample())
        let url = store.folder.detailsURL(for: id)
        var fields = try JSONDecoder().decode(DetailsStore.Fields.self, from: Data(contentsOf: url))
        fields["payment"] = .string("partly")
        try DetailsStore.encode(fields).write(to: url)

        var details = try #require(try store.read(id))
        #expect(details.payment == nil)
        details.state = .filed
        try store.write(details)

        let written = try JSONDecoder().decode(DetailsStore.Fields.self, from: Data(contentsOf: url))
        #expect(written["payment"] == .string("partly"))
        #expect(written["state"] == .string("filed"))
    }

    @Test func forYouRoundTripsAndAnOddValueReadsAsMissingAndStays() throws {
        let temp = try TempFolder()
        let store = DetailsStore(folder: DomFolder(root: temp.url))
        var details = sample()
        details.forYou = .asking
        try store.write(details)
        #expect(try store.read(id)?.forYou == .asking)
        #expect(try store.read(id)?.isHeld == true)

        let url = store.folder.detailsURL(for: id)
        var fields = try JSONDecoder().decode(DetailsStore.Fields.self, from: Data(contentsOf: url))
        fields["forYou"] = .string("maybe")
        try DetailsStore.encode(fields).write(to: url)
        var read = try #require(try store.read(id))
        #expect(read.forYou == nil && !read.isHeld)
        read.state = .filed
        try store.write(read)
        let written = try JSONDecoder().decode(DetailsStore.Fields.self, from: Data(contentsOf: url))
        #expect(written["forYou"] == .string("maybe"))
    }

    @Test func objectByAndSummaryRoundTripAndAnOddValueReadsAsMissingAndStays() throws {
        let temp = try TempFolder()
        let store = DetailsStore(folder: DomFolder(root: temp.url))
        try store.write(sample())
        #expect(try store.read(id)?.objectBy == nil && store.read(id)?.summary == nil)

        var details = sample()
        details.objectBy = Day(year: 2027, month: 1, day: 7)
        details.summary = "Register fees, 49.15 EUR."
        try store.write(details)
        #expect(try store.read(id)?.objectBy == Day(year: 2027, month: 1, day: 7))
        #expect(try store.read(id)?.summary == "Register fees, 49.15 EUR.")

        let url = store.folder.detailsURL(for: id)
        var fields = try JSONDecoder().decode(DetailsStore.Fields.self, from: Data(contentsOf: url))
        fields["objectBy"] = .string("soon")
        try DetailsStore.encode(fields).write(to: url)
        var read = try #require(try store.read(id))
        #expect(read.objectBy == nil && read.summary == "Register fees, 49.15 EUR.")
        read.state = .filed
        try store.write(read)
        let written = try JSONDecoder().decode(DetailsStore.Fields.self, from: Data(contentsOf: url))
        #expect(written["objectBy"] == .string("soon"))
    }

    @Test func missingIsNil() throws {
        let temp = try TempFolder()
        #expect(try DetailsStore(folder: DomFolder(root: temp.url)).read(id) == nil)
    }

    @Test func unknownKeysAreKept() throws {
        let temp = try TempFolder()
        let store = DetailsStore(folder: DomFolder(root: temp.url))
        try store.write(sample())
        var fields = try JSONDecoder().decode(DetailsStore.Fields.self, from: Data(contentsOf: store.folder.detailsURL(for: id)))
        fields["shelf"] = .object(["kept": .string("Drawer 2")])
        try DetailsStore.encode(fields).write(to: store.folder.detailsURL(for: id))

        var details = try #require(try store.read(id))
        details.toDo = nil
        details.state = .filed
        try store.write(details)

        let written = try JSONDecoder().decode(DetailsStore.Fields.self, from: Data(contentsOf: store.folder.detailsURL(for: id)))
        #expect(written["shelf"] == .object(["kept": .string("Drawer 2")]))
        #expect(written["toDo"] == nil)
        #expect(try store.read(id) == details)
    }

    @Test func unknownKeysInsideKnownObjectsAreKept() throws {
        let temp = try TempFolder()
        let store = DetailsStore(folder: DomFolder(root: temp.url))
        try store.write(sample())
        var fields = try JSONDecoder().decode(DetailsStore.Fields.self, from: Data(contentsOf: store.folder.detailsURL(for: id)))
        guard case .object(var done)? = fields["done"] else { Issue.record("done is not an object"); return }
        done["paperCopy"] = .bool(true)
        fields["done"] = .object(done)
        try DetailsStore.encode(fields).write(to: store.folder.detailsURL(for: id))

        var details = try #require(try store.read(id))
        details.done.tagged = true
        try store.write(details)

        let written = try JSONDecoder().decode(DetailsStore.Fields.self, from: Data(contentsOf: store.folder.detailsURL(for: id)))
        guard case .object(let writtenDone)? = written["done"] else { Issue.record("done is not an object"); return }
        #expect(writtenDone["paperCopy"] == .bool(true))
        #expect(writtenDone["tagged"] == .bool(true))
    }

    @Test func newerSchemaIsLeftAlone() throws {
        let temp = try TempFolder()
        let store = DetailsStore(folder: DomFolder(root: temp.url))
        try store.write(sample())
        let url = store.folder.detailsURL(for: id)
        var fields = try JSONDecoder().decode(DetailsStore.Fields.self, from: Data(contentsOf: url))
        fields["schema"] = .integer(2)
        let newer = try DetailsStore.encode(fields)
        try newer.write(to: url)

        #expect(throws: (any Error).self) { try store.read(id) }
        #expect(try store.all().isEmpty)
        #expect(throws: (any Error).self) { try store.write(sample()) }
        #expect(try Data(contentsOf: url) == newer)
    }

    @Test func writeIsAtomicAndLeavesNoTempFiles() throws {
        let temp = try TempFolder()
        let store = DetailsStore(folder: DomFolder(root: temp.url))
        var details = sample()
        try store.write(details)
        details.state = .needsLook
        details.needsLookReason = .modelTimeout
        try store.write(details)
        #expect(try temp.names(in: store.folder.dataFolder) == ["\(id.hex).json"])
        #expect(try store.read(id)?.needsLookReason == .modelTimeout)
    }

    @Test func findByInboxNameAndImageHash() throws {
        let temp = try TempFolder()
        let store = DetailsStore(folder: DomFolder(root: temp.url))
        var details = sample()
        let imageHash = DocumentID(hex: String(repeating: "c0", count: 32))!
        details.originalImage = OriginalImage(file: "originals/\(id.hex).heic", sha256: imageHash)
        try store.write(details)
        try Data("not json".utf8).write(to: store.folder.dataFolder.appending(path: "broken.json"))

        #expect(try store.find(inboxFileName: details.fileName)?.id == id)
        #expect(try store.find(inboxFileName: "Other.pdf") == nil)
        #expect(try store.find(originalImageHash: imageHash).map(\.id) == [id])
    }

    @Test func textFile() throws {
        let temp = try TempFolder()
        let store = DetailsStore(folder: DomFolder(root: temp.url))
        try store.writeText("Sehr geehrte Damen und Herren", for: id)
        #expect(try String(contentsOf: store.folder.textURL(for: id), encoding: .utf8) == "Sehr geehrte Damen und Herren")
    }

    @Test func addTextWritesWhenMissing() throws {
        let temp = try TempFolder()
        let store = DetailsStore(folder: DomFolder(root: temp.url))
        #expect(try store.addText("First", for: id))
        #expect(try String(contentsOf: store.folder.textURL(for: id), encoding: .utf8) == "First")
    }

    @Test func addTextNeverReplacesAText() throws {
        let temp = try TempFolder()
        let store = DetailsStore(folder: DomFolder(root: temp.url))
        try store.writeText("Mac text", for: id)
        #expect(try store.addText("iPhone text", for: id) == false)
        #expect(try String(contentsOf: store.folder.textURL(for: id), encoding: .utf8) == "Mac text")
    }

    @Test func addTextWaitsForAPlaceholder() throws {
        let temp = try TempFolder()
        let store = DetailsStore(folder: DomFolder(root: temp.url))
        try FileManager.default.createDirectory(at: store.folder.textFolder, withIntermediateDirectories: true)
        try Data().write(to: CloudPlaceholder.placeholderURL(for: store.folder.textURL(for: id)))
        #expect(try store.addText("iPhone text", for: id) == false)
        #expect(!FileManager.default.fileExists(atPath: store.folder.textURL(for: id).path(percentEncoded: false)))
    }

    @Test func addTextWritesAnEmptyText() throws {
        let temp = try TempFolder()
        let store = DetailsStore(folder: DomFolder(root: temp.url))
        #expect(try store.addText("", for: id))
        #expect(try store.addText("later", for: id) == false)
    }

    @Test func savedTextIsTheTextAPlaceholderOrNone() throws {
        let temp = try TempFolder()
        let store = DetailsStore(folder: DomFolder(root: temp.url))
        #expect(store.savedText(for: id) == .none)
        try FileManager.default.createDirectory(at: store.folder.textFolder, withIntermediateDirectories: true)
        try Data().write(to: CloudPlaceholder.placeholderURL(for: store.folder.textURL(for: id)))
        #expect(store.savedText(for: id) == .downloading)
        try store.writeText("", for: id)
        #expect(store.savedText(for: id) == .text(""), "An empty text is a text: the letter isn't read again")
        try store.writeText("Policy number 40-112-993", for: id)
        #expect(store.savedText(for: id) == .text("Policy number 40-112-993"))
    }

    @Test func secondReadingIsWrittenOnceAndReadBack() throws {
        let temp = try TempFolder()
        let store = DetailsStore(folder: DomFolder(root: temp.url))
        let first = SecondReading(vision: "IBAN DE89 3704 0044 0532 0130 00", runnerUps: ["DE89 3704 0044 0532 0130 00"])
        #expect(store.savedSecondText(for: id) == .none)
        #expect(try store.addSecondText(first, for: id))
        #expect(store.folder.secondTextURL(for: id).lastPathComponent == "\(id.hex).second.json")
        #expect(store.savedSecondText(for: id) == .reading(first))
        #expect(try store.addSecondText(SecondReading(vision: "other"), for: id) == false)
        #expect(store.savedSecondText(for: id) == .reading(first), "Never replaced")
        #expect(store.savedText(for: id) == .none, "The text is its own file")
    }

    @Test func secondReadingWaitsForAPlaceholder() throws {
        let temp = try TempFolder()
        let store = DetailsStore(folder: DomFolder(root: temp.url))
        try FileManager.default.createDirectory(at: store.folder.textFolder, withIntermediateDirectories: true)
        try Data().write(to: CloudPlaceholder.placeholderURL(for: store.folder.secondTextURL(for: id)))
        #expect(store.savedSecondText(for: id) == .downloading)
        #expect(try store.addSecondText(SecondReading(), for: id) == false)
        #expect(!FileManager.default.fileExists(atPath: store.folder.secondTextURL(for: id).path(percentEncoded: false)))
    }

    @Test func secondReadingReadsUnknownAndMissingKeys() throws {
        let temp = try TempFolder()
        let store = DetailsStore(folder: DomFolder(root: temp.url))
        try FileManager.default.createDirectory(at: store.folder.textFolder, withIntermediateDirectories: true)
        try Data(#"{"vision":"Rechnung","pages":3}"#.utf8).write(to: store.folder.secondTextURL(for: id))
        #expect(store.savedSecondText(for: id) == .reading(SecondReading(vision: "Rechnung")))
        try Data("not json".utf8).write(to: store.folder.secondTextURL(for: id))
        #expect(store.savedSecondText(for: id) == .none)
        #expect(try store.addSecondText(SecondReading(), for: id) == false, "A file it can't read is still never replaced")
    }

    @Test func fileRequestDoneRoundTripsAndMergesPerKey() throws {
        let temp = try TempFolder()
        let store = DetailsStore(folder: DomFolder(root: temp.url))
        var details = sample()
        details.fileRequestDone = Date(timeIntervalSince1970: 1_793_481_243)
        try store.write(details)
        #expect(try store.read(id)?.fileRequestDone == details.fileRequestDone)
        let fields = try JSONDecoder().decode(DetailsStore.Fields.self, from: Data(contentsOf: store.folder.detailsURL(for: id)))
        #expect(fields["fileRequestDone"] != nil)

        var older = sample()
        older.state = .filed
        let merged = DetailsStore.merge([
            (fields: try DetailsStore.fields(of: details), modified: Date(timeIntervalSince1970: 200)),
            (fields: try DetailsStore.fields(of: older), modified: Date(timeIntervalSince1970: 100)),
        ])
        #expect(try DetailsStore.decode(merged).fileRequestDone == details.fileRequestDone)
    }

    @Test func conflictMergeFieldByFieldNewestWins() throws {
        var older = sample()
        older.state = .filed
        older.folder = "Apartment"
        var newer = sample()
        newer.done.tagged = true
        newer.calendarEvent = ExternalItem(externalID: "made-up-event")
        var olderFields = try DetailsStore.fields(of: older)
        olderFields["shelf"] = .string("Drawer 2")

        let merged = DetailsStore.merge([
            (fields: try DetailsStore.fields(of: newer), modified: Date(timeIntervalSince1970: 200)),
            (fields: olderFields, modified: Date(timeIntervalSince1970: 100)),
        ])
        let result = try DetailsStore.decode(merged)
        #expect(result.done.tagged)
        #expect(result.calendarEvent == ExternalItem(externalID: "made-up-event"))
        #expect(result.state == .ready)
        #expect(result.folder == "Inbox")
        #expect(merged["shelf"] == .string("Drawer 2"))
    }

    @Test func conflictMergeOfLabels() throws {
        var older = sample()
        older.labels = ["Payroll", "Norvik GmbH"]
        older.labelTags = ["Payroll", "Norvik GmbH"]
        var newer = sample()
        newer.labels = ["Payroll"]

        let merged = DetailsStore.merge([
            (fields: try DetailsStore.fields(of: older), modified: Date(timeIntervalSince1970: 100)),
            (fields: try DetailsStore.fields(of: newer), modified: Date(timeIntervalSince1970: 200)),
        ])
        let result = try DetailsStore.decode(merged)
        #expect(result.labels == ["Payroll"])
        #expect(result.labelTags == ["Payroll", "Norvik GmbH"])
    }

    func withFacts() -> DocumentDetails {
        var details = sample()
        details.facts = FactsSample.insurance()
        details.facts?.extra = [ExtraFact(label: "Parking space", value: "no. 14")]
        details.factsEdited = true
        details.deadlineReminder = DeadlineReminder(deadline: Day(year: 2027, month: 11, day: 30)!, externalID: "made-up-deadline")
        return details
    }

    func rawFields(_ store: DetailsStore) throws -> DetailsStore.Fields {
        try JSONDecoder().decode(DetailsStore.Fields.self, from: Data(contentsOf: store.folder.detailsURL(for: id)))
    }

    @Test func factsRoundTripAndAnOldFileDecodes() throws {
        let temp = try TempFolder()
        let store = DetailsStore(folder: DomFolder(root: temp.url))
        try store.write(sample())
        let old = try #require(try store.read(id))
        #expect(old.facts == nil && old.factsEdited == nil && old.deadlineReminder == nil)

        let details = withFacts()
        try store.write(details)
        #expect(try store.read(id) == details)
        let fields = try rawFields(store)
        #expect(fields["schema"] == .integer(1))
        #expect(fields["deadlineReminder"] == .object(["deadline": .string("2027-11-30"), "externalID": .string("made-up-deadline")]))
        guard case .object(let facts)? = fields["facts"] else { Issue.record("facts is not an object"); return }
        #expect(facts["kind"] == .string("insurance"))
        #expect(facts["thing"] == .string("VW Golf · K-AB 1234"))
        #expect(facts["extra"] == .array([.object(["label": .string("Parking space"), "value": .string("no. 14")])]))
    }

    @Test func cardFieldsRoundTripAndAClearedPickStaysCleared() throws {
        let temp = try TempFolder()
        let store = DetailsStore(folder: DomFolder(root: temp.url))
        var details = sample()
        details.cardsRead = Date(timeIntervalSince1970: 1_793_500_000)
        details.readCardsAgain = Date(timeIntervalSince1970: 1_793_600_000)
        details.cardQuestion = CardQuestion(
            kind: .car, title: "BMW 320d · B-CD 567", slot: "insurance", identity: ["plate": "B-CD 567"],
            values: ["insurer": "Allianz"], picked: CardID(hex: "5f2c9e1a7b3d4e60")
        )
        try store.write(details)
        #expect(try store.read(id) == details)
        guard case .object(let question)? = try rawFields(store)["cardQuestion"] else { Issue.record("cardQuestion is not an object"); return }
        #expect(question["kind"] == .string("car"))
        #expect(question["picked"] == .string("5f2c9e1a7b3d4e60"))

        details.cardQuestion?.picked = nil
        try store.write(details)
        #expect(try store.read(id)?.cardQuestion?.picked == nil)
        details.cardQuestion = nil
        try store.write(details)
        #expect(try rawFields(store)["cardQuestion"] == nil)
    }

    @Test func anAccountNumberRoundTripsAndClearedPartsStayCleared() throws {
        let temp = try TempFolder()
        let store = DetailsStore(folder: DomFolder(root: temp.url))
        let card = CardID(hex: "5f2c9e1a7b3d4e60")!
        var details = sample()
        details.accountNumber = AccountNumber(shown: "40-112-993", field: "policyNumber", guess: .init(card: card, slot: "homeContents"))
        try store.write(details)
        #expect(try store.read(id) == details)
        guard case .object(let number)? = try rawFields(store)["accountNumber"] else { Issue.record("accountNumber is not an object"); return }
        #expect(number["shown"] == .string("40-112-993") && number["ignored"] == nil && number["card"] == nil)

        details.accountNumber = AccountNumber(shown: "40-112-993", field: "policyNumber", card: card, slot: "homeContents")
        try store.write(details)
        guard case .object(let linked)? = try rawFields(store)["accountNumber"] else { Issue.record("accountNumber is not an object"); return }
        #expect(linked["guess"] == nil && linked["card"] == .string("5f2c9e1a7b3d4e60") && linked["slot"] == .string("homeContents"))
        #expect(try store.read(id)?.schema == 1)
    }

    @Test func anAccountNumberFieldThatDoesntReadCountsAsNotSet() throws {
        let temp = try TempFolder()
        let store = DetailsStore(folder: DomFolder(root: temp.url))
        try store.write(sample())
        var fields = try rawFields(store)
        fields["accountNumber"] = .object([
            "shown": .string("40-112-993"), "field": .string("policyNumber"), "card": .string("not a card id"),
            "slot": .integer(3), "guess": .string("x"), "ignored": .string("yes"),
        ])
        try DetailsStore.encode(fields).write(to: store.folder.detailsURL(for: id))

        let number = try #require(try store.read(id)?.accountNumber)
        #expect(number == AccountNumber(shown: "40-112-993", field: "policyNumber"))
        #expect(number.isOpen)
    }

    @Test func anAccountNumberWithoutItsNumberReadsAsNone() throws {
        let temp = try TempFolder()
        let store = DetailsStore(folder: DomFolder(root: temp.url))
        try store.write(sample())
        var fields = try rawFields(store)
        fields["accountNumber"] = .object(["field": .string("policyNumber")])
        try DetailsStore.encode(fields).write(to: store.folder.detailsURL(for: id))
        #expect(try store.read(id)?.accountNumber == nil)
    }

    @Test func factsWithAnUnknownKindAreKeptAsTheyWere() throws {
        let temp = try TempFolder()
        let store = DetailsStore(folder: DomFolder(root: temp.url))
        try store.write(sample())
        var fields = try rawFields(store)
        let newer: JSONValue = .object(["kind": .string("pet"), "thing": .string("Bello"), "fields": .object(["chip": .string("123")])])
        fields["facts"] = newer
        try DetailsStore.encode(fields).write(to: store.folder.detailsURL(for: id))

        var details = try #require(try store.read(id))
        #expect(details.facts == nil)
        details.state = .filed
        try store.write(details)
        #expect(try rawFields(store)["facts"] == newer)
    }

    @Test func unknownFieldsInsideAndBesideFactsAreKept() throws {
        let temp = try TempFolder()
        let store = DetailsStore(folder: DomFolder(root: temp.url))
        try store.write(withFacts())
        var fields = try rawFields(store)
        guard case .object(var facts)? = fields["facts"], case .object(var inner)? = facts["fields"] else { Issue.record("no facts"); return }
        inner["roadsideAssistance"] = .bool(true)
        facts["fields"] = .object(inner)
        facts["source"] = .string("page 2")
        fields["facts"] = .object(facts)
        try DetailsStore.encode(fields).write(to: store.folder.detailsURL(for: id))

        var details = try #require(try store.read(id))
        details.facts?["insurer"] = .text("Kestrel Versicherungs-AG")
        try store.write(details)

        guard case .object(let written)? = try rawFields(store)["facts"], case .object(let writtenInner)? = written["fields"] else {
            Issue.record("no facts"); return
        }
        #expect(writtenInner["roadsideAssistance"] == .bool(true))
        #expect(writtenInner["insurer"] == .string("Kestrel Versicherungs-AG"))
        #expect(written["source"] == .string("page 2"))
    }

    @Test func clearedFactsPartsStayCleared() throws {
        let temp = try TempFolder()
        let store = DetailsStore(folder: DomFolder(root: temp.url))
        try store.write(withFacts())
        var details = try #require(try store.read(id))
        details.facts?.thing = nil
        details.facts?.extra = []
        details.deadlineReminder?.completed = true
        try store.write(details)
        guard case .object(let facts)? = try rawFields(store)["facts"] else { Issue.record("no facts"); return }
        #expect(facts["thing"] == nil)
        #expect(facts["extra"] == nil)
        #expect(try store.read(id)?.deadlineReminder?.completed == true)
    }

    @Test func oldLetterKeysDomNoLongerReadsAreKept() throws {
        let temp = try TempFolder()
        let store = DetailsStore(folder: DomFolder(root: temp.url))
        try store.write(sample())
        var fields = try rawFields(store)
        fields["replaces"] = .string(String(repeating: "2a", count: 32))
        fields["keepsBoth"] = .array([.string(String(repeating: "3b", count: 32))])
        fields["factsPending"] = .string("insurance")
        fields["readFactsAgain"] = .string("2026-11-29T10:00:00Z")
        try DetailsStore.encode(fields).write(to: store.folder.detailsURL(for: id))

        var details = try #require(try store.read(id))
        details.state = .filed
        try store.write(details)
        let written = try rawFields(store)
        for key in ["replaces", "keepsBoth", "factsPending", "readFactsAgain"] { #expect(written[key] == fields[key]) }
    }

    @Test func conflictMergeOfFactsIsByNewestVersion() throws {
        let older = withFacts()
        var newer = sample()
        newer.facts = FactsSample.insurance(end: Day(year: 2028, month: 12, day: 31))

        let merged = DetailsStore.merge([
            (fields: try DetailsStore.fields(of: older), modified: Date(timeIntervalSince1970: 100)),
            (fields: try DetailsStore.fields(of: newer), modified: Date(timeIntervalSince1970: 200)),
        ])
        let result = try DetailsStore.decode(merged)
        #expect(result.facts == newer.facts)
        #expect(result.factsEdited == true)
        #expect(result.deadlineReminder == older.deadlineReminder)
    }
}
