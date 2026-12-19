import DomCore
@testable import DomSorting
import Foundation
import Synchronization
import Testing

/// Reads the saved text's layout as three pages, one needing recognition, and counts the PDFs it reads.
final class CountingTextReader: TextReading {
    private let count = Mutex(0)
    private let second: SecondReading

    init(second: SecondReading = SecondReading()) {
        self.second = second
    }

    var reads: Int { count.withLock { $0 } }

    func read(pdfAt url: URL) async throws -> ReadText {
        count.withLock { $0 += 1 }
        return try await FakeTextReader(second: second).read(pdfAt: url)
    }

    func layout(pdfAt url: URL) throws -> (pageCount: Int, needsOCR: Bool) {
        (3, true)
    }
}

/// The Mac reader with the iPhone's saved text, the first step and the owner's filing requests.
struct FileRequestSorterTests {
    static let bill = "Made-up electricity bill, due 15.11.2026"
    static let asked = Date(timeIntervalSince1970: 1_793_000_000)

    let h: Harness
    let store: DetailsStore
    let requests: FileRequestStore

    init() throws {
        h = try Harness()
        store = DetailsStore(folder: h.folder)
        requests = FileRequestStore(folder: h.folder)
        for name in ["Apartment", "Bank & Tax"] {
            try FileManager.default.createDirectory(at: h.folder.root.appending(path: name), withIntermediateDirectories: true)
        }
    }

    @discardableResult
    func scan(_ text: String = bill) throws -> DocumentID {
        try DocumentID.of(fileAt: try h.inboxFile("Scan.pdf", text))
    }

    func only() throws -> DocumentDetails {
        try #require(try h.details().first)
    }

    func names(in folderName: String) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: h.folder.root.appending(path: folderName).path(percentEncoded: false))
            .filter { !$0.hasPrefix(".") }.sorted()
    }

    func tags(_ name: String, in folderName: String) throws -> [String] {
        try h.folder.root.appending(path: folderName).appending(path: name).resourceValues(forKeys: [.tagNamesKey]).tagNames ?? []
    }

    @discardableResult
    func addRule(_ name: String, _ folder: String) throws -> SortingRule {
        let rule = SortingRule(kind: .from, name: name, folder: FolderPath(path: folder)!)
        try RuleStore(folder: h.folder).add(rule)
        return rule
    }

    /// The flat with its home contents policy from a made-up insurer.
    @discardableResult
    func flat() throws -> Card {
        let cards = CardStore(folder: h.folder)
        var card = try cards.create(kind: .home, title: "Flat Lindenstraße", inTopFolder: "Apartment")
        card.file.setValue("Heimschutz", atLine: try #require(card.slot("homeContents")?.field("insurer")).line)
        card.file.setValue(NumberReaderTests.policy, atLine: try #require(card.slot("homeContents")?.field("policyNumber")).line)
        return try cards.write(card)
    }

    // MARK: Saved text

    @Test func theSavedTextIsReadAndThePDFIsNot() async throws {
        let id = try scan()
        try store.addText("\(Self.bill)\nRead on the iPhone", for: id)
        let reader = CountingTextReader()
        await h.sorter(textReader: reader).sortInbox()

        let details = try only()
        #expect(details.state == .ready)
        #expect(reader.reads == 0)
        #expect(details.pageCount == 3)
        #expect(details.readWith == ReadWith(model: "mistral", ocr: true, place: .mac))
        #expect(h.model.calls.first?[1].content.contains("Read on the iPhone") == true)
    }

    @Test func aTextStillInICloudWaitsAPassAndNothingIsRead() async throws {
        let id = try scan()
        try FileManager.default.createDirectory(at: h.folder.textFolder, withIntermediateDirectories: true)
        try Data().write(to: CloudPlaceholder.placeholderURL(for: h.folder.textURL(for: id)))
        let reader = CountingTextReader()
        await h.sorter(textReader: reader).sortInbox()

        #expect(reader.reads == 0)
        #expect(h.model.calls.isEmpty)
        #expect(try h.details().isEmpty)
        #expect(try h.inboxNames() == ["Scan.pdf"])
    }

    @Test func withoutASavedTextThePDFIsReadAndItsTextAdded() async throws {
        let id = try scan()
        let reader = CountingTextReader()
        await h.sorter(textReader: reader).sortInbox()

        #expect(reader.reads == 1)
        #expect(store.savedText(for: id) == .text(Self.bill))
        #expect(try only().pageCount == 1)
    }

    @Test func aLetterTheMacReadsGetsItsTextAndSecondReadingFromTheSameRead() async throws {
        let id = try scan()
        let vision = SecondReading(vision: "Made-up electricity bill, 84,20 € due 15.11.2026", runnerUps: ["DE89 3704 0044 0532 0130 00"])
        await h.sorter(textReader: CountingTextReader(second: vision)).sortInbox()

        #expect(store.savedText(for: id) == .text(Self.bill))
        #expect(store.savedSecondText(for: id) == .reading(vision))
        #expect(try only().amount == Amount(minor: 8_420, currency: "EUR"), "Vision's lines confirm the amount")
        #expect(h.model.calls.first?[1].content.contains("84,20") == false, "The model gets only the text")
    }

    @Test func aSavedTextWithoutASecondReadingNeverGetsOne() async throws {
        let id = try scan()
        try store.addText(Self.bill, for: id)
        await h.sorter(textReader: CountingTextReader(second: SecondReading(vision: "Made-up"))).sortInbox()

        #expect(try only().state == .ready)
        #expect(store.savedSecondText(for: id) == .none)
        #expect(try only().amount == nil, "The amount is not in the text")
    }

    @Test func aSavedSecondReadingIsUsedWithTheSavedText() async throws {
        let id = try scan()
        try store.addText(Self.bill, for: id)
        try store.addSecondText(SecondReading(vision: "Rechnung 84,20 €"), for: id)
        await h.sorter(textReader: CountingTextReader()).sortInbox()

        #expect(try only().amount == Amount(minor: 8_420, currency: "EUR"))
        #expect(h.model.calls.first?[1].content.contains("84,20") == false)
    }

    @Test func aSecondReadingStillInICloudWaitsAPass() async throws {
        let id = try scan()
        try store.addText(Self.bill, for: id)
        try Data().write(to: CloudPlaceholder.placeholderURL(for: h.folder.secondTextURL(for: id)))
        let reader = CountingTextReader()
        await h.sorter(textReader: reader).sortInbox()

        #expect(reader.reads == 0)
        #expect(h.model.calls.isEmpty)
        #expect(try h.details().isEmpty)
    }

    // MARK: Scan day

    /// A made-up tax decision to a company (`FakeModel.company`, dated 28 Oct 2026), read on 31 Oct (`Harness.today`):
    /// a month to object, from the file's creation day only when it is recent and not before the letter's date.
    @Test(arguments: [
        (Day(year: 2026, month: 10, day: 29)!, Day(year: 2026, month: 11, day: 29)!),
        (Day(year: 2026, month: 10, day: 27)!, Day(year: 2026, month: 11, day: 30)!),
        (Day(year: 2026, month: 1, day: 5)!, Day(year: 2026, month: 11, day: 30)!),
    ])
    func theScanDayIsTheFilesCreationDayWhenItIsRecentAndNotBeforeTheLetter(created: Day, due: Day) async throws {
        var url = try h.inboxFile("Scan.pdf", """
            Finanzamt Köln, 28.10.2026. Bescheid für 2025 über Umsatzsteuer, company Example Ventures GmbH.
            Rechtsbehelfsbelehrung: Gegen diesen Bescheid kann innerhalb eines Monats nach Bekanntgabe Einspruch eingelegt werden.
            """)
        var values = URLResourceValues()
        values.creationDate = Calendar.current.date(from: DateComponents(year: created.year, month: created.month, day: created.day, hour: 9))
        try url.setResourceValues(values)
        await h.sorter().sortInbox()

        #expect(try only().dueDate == due)
        #expect(try only().toDo == LetterObjection.toDo)
    }

    // MARK: First step

    @Test func aRuleAtTheTopOfTheLetterIsIgnoredAndTheSendersRuleWorksAsBefore() async throws {
        try addRule("Stadtwerke Example", "Bank & Tax")
        try scan("Stadtwerke Example\n\(Self.bill)")
        let sorter = h.sorter()
        await sorter.sortInbox()
        #expect(try only().suggestedFolder == "Apartment")
        #expect(try only().suggestedByRule == nil)

        let byName = try addRule("Lichtwerke", "Bank & Tax")
        try h.inboxFile("Second.pdf", "\(Self.bill)\nSecond made-up bill")
        await sorter.sortInbox()
        let second = try #require(try h.details().first { $0.originalFileName == "Second.pdf" })
        #expect(second.suggestedFolder == "Bank & Tax")
        #expect(second.suggestedByRule == byName.id)
    }

    // MARK: Filing requests

    @Test func aRequestIsCarriedOutOnceAfterTheOneRename() async throws {
        let rule = try addRule("Stadtwerke Example", "Bank & Tax")
        let id = try scan()
        try requests.write(FileRequest(folder: "Bank & Tax", rule: rule.id, asked: Self.asked), for: id)
        let sorter = h.sorter()
        await sorter.sortInbox()

        #expect(try h.inboxNames().isEmpty)
        #expect(try names(in: "Bank & Tax") == [Harness.sortedName])
        let details = try only()
        #expect(details.state == .filed)
        #expect(details.folder == "Bank & Tax")
        #expect(details.fileName == Harness.sortedName)
        #expect(details.originalFileName == "Scan.pdf")
        #expect(details.suggestedFolder == "Bank & Tax")
        #expect(details.suggestedByRule == rule.id)
        #expect(details.fileRequestDone == Self.asked)
        #expect(details.done == Done(renamed: true, tagged: true, reminder: true, event: true))
        #expect(try tags(Harness.sortedName, in: "Bank & Tax") == ["Lichtwerke"])
        #expect(h.toDo.reminders.count == 1)

        // Moved back to Inbox by the owner: the same request is never carried out again.
        try FileManager.default.moveItem(
            at: h.folder.root.appending(path: "Bank & Tax/\(Harness.sortedName)"), to: h.inboxURL(Harness.sortedName)
        )
        var back = details
        back.state = .ready
        back.folder = DomFolder.inboxName
        try store.write(back)
        await sorter.sortInbox()
        #expect(try h.inboxNames() == [Harness.sortedName])
        #expect(try only().state == .ready)
    }

    @Test func aRequestWhoseRuleWasDeletedStillFilesWithoutTheRuleMark() async throws {
        let id = try scan()
        try requests.write(FileRequest(folder: "Bank & Tax", rule: "gone", asked: Self.asked), for: id)
        await h.sorter().sortInbox()

        let details = try only()
        #expect(details.folder == "Bank & Tax")
        #expect(details.suggestedByRule == nil)
    }

    @Test func aCancelledRequestFilesNothing() async throws {
        let id = try scan()
        try requests.write(FileRequest(folder: "Bank & Tax", asked: Self.asked), for: id)
        try requests.cancel(id)
        await h.sorter().sortInbox()

        let details = try only()
        #expect(details.state == .ready)
        #expect(details.suggestedFolder == "Apartment")
        #expect(try h.inboxNames() == [Harness.sortedName])
        #expect(try h.tags(Harness.sortedName) == ["Apartment", "Lichtwerke"])
    }

    @Test(arguments: [("Apartment/Garden", "Apartment › Garden"), ("Boat/Insurance", "Boat › Insurance")])
    func aNewTopicOrAMissingTopFolderStaysReadyWithThatSuggestion(folder: String, tag: String) async throws {
        let id = try scan()
        let folders = try h.folder.folderPaths()
        try requests.write(FileRequest(folder: folder, asked: Self.asked), for: id)
        await h.sorter().sortInbox()

        let details = try only()
        #expect(details.state == .ready)
        #expect(details.suggestedFolder == folder)
        #expect(details.fileRequestDone == Self.asked)
        #expect(try h.inboxNames() == [Harness.sortedName])
        #expect(try h.tags(Harness.sortedName) == [tag, "Lichtwerke"])
        #expect(try h.folder.folderPaths() == folders, "No folder is made")
    }

    @Test func aListTopicsFolderIsMadeAndATakenNameGetsTwo() async throws {
        try FileManager.default.createDirectory(at: h.folder.root.appending(path: "Apartment/Energy"), withIntermediateDirectories: true)
        let taken = h.folder.root.appending(path: "Apartment/Energy/\(Harness.sortedName)")
        try Data("The owner's own file".utf8).write(to: taken)
        let id = try scan()
        try requests.write(FileRequest(folder: "apartment/energy", asked: Self.asked), for: id)
        await h.sorter().sortInbox()

        let details = try only()
        #expect(details.folder == "Apartment/Energy")
        #expect(details.fileName == "2026-10-28 · Lichtwerke · Electricity bill · October (2).pdf")
        #expect(try String(contentsOf: taken, encoding: .utf8) == "The owner's own file")

        let other = try DocumentID.of(fileAt: try h.inboxFile("Other.pdf", "Made-up rent letter"))
        try requests.write(FileRequest(folder: "Apartment/Rent", asked: Self.asked), for: other)
        await h.sorter().sortInbox()
        #expect(try store.read(other)?.folder == "Apartment/Rent")
    }

    @Test func aRequestAfterTheReadIsCarriedOutNextPassWithoutARename() async throws {
        let id = try scan()
        let sorter = h.sorter()
        await sorter.sortInbox()
        #expect(try h.tags(Harness.sortedName) == ["Apartment", "Lichtwerke"])

        try requests.write(FileRequest(folder: "Bank & Tax", asked: Self.asked), for: id)
        await sorter.sortInbox()

        let details = try only()
        #expect(details.state == .filed)
        #expect(details.fileName == Harness.sortedName)
        #expect(try tags(Harness.sortedName, in: "Bank & Tax") == ["Lichtwerke"])
        #expect(h.model.calls.count - h.model.pickCalls.count - h.model.fieldsCalls.count == 1, "Read once")
    }

    @Test func aRequestStillInICloudWaitsAndIsCarriedOutOnceItIsHere() async throws {
        let id = try scan()
        try FileManager.default.createDirectory(at: h.folder.fileRequestsFolder, withIntermediateDirectories: true)
        let placeholder = CloudPlaceholder.placeholderURL(for: h.folder.fileRequestURL(for: id))
        try Data().write(to: placeholder)
        let sorter = h.sorter()
        await sorter.sortInbox()
        #expect(try only().state == .ready)
        #expect(try only().fileRequestDone == nil)

        try FileManager.default.removeItem(at: placeholder)
        try requests.write(FileRequest(folder: "Bank & Tax", asked: Self.asked), for: id)
        await sorter.sortInbox()
        #expect(try only().folder == "Bank & Tax")
    }

    @Test func anOrphanRequestMovesNothing() async throws {
        let id = try scan()
        let sorter = h.sorter()
        await sorter.sortInbox()
        try FileManager.default.createDirectory(at: h.folder.root.appending(path: "Apartment/Energy"), withIntermediateDirectories: true)
        let filed = h.folder.root.appending(path: "Apartment/Energy/\(Harness.sortedName)")
        try FileManager.default.moveItem(at: h.inboxURL(Harness.sortedName), to: filed)
        var details = try only()
        details.state = .filed
        details.folder = "Apartment/Energy"
        try store.write(details)
        try requests.write(FileRequest(folder: "Bank & Tax", asked: Self.asked), for: id)
        try requests.write(FileRequest(folder: "Bank & Tax", asked: Self.asked), for: DocumentID(hex: String(repeating: "3f", count: 32))!)
        await sorter.sortInbox()

        #expect(try only().folder == "Apartment/Energy")
        #expect(try only().fileRequestDone == nil)
        #expect(FileManager.default.fileExists(atPath: filed.path(percentEncoded: false)))
        #expect(try names(in: "Bank & Tax").isEmpty)
    }

    @Test func aCopyOfALetterIsNeverFiledByItsRequest() async throws {
        let id = try scan()
        try FileManager.default.copyItem(at: h.inboxURL("Scan.pdf"), to: h.inboxURL("Scan copy.pdf"))
        try requests.write(FileRequest(folder: "Bank & Tax", asked: Self.asked), for: id)
        let sorter = h.sorter()
        await sorter.sortInbox()
        await sorter.sortInbox()

        #expect(try names(in: "Bank & Tax") == [Harness.sortedName])
        #expect(try h.inboxNames().count == 1, "The copy read second is a duplicate and stays in Inbox")
        #expect(try h.details().count == 1)
    }

    @Test func aNumberRequestLinksItsSection() async throws {
        let flat = try flat()
        let id = try scan(FixtureLetters.Numbered.homeContents.text)
        try requests.write(
            FileRequest(folder: "Apartment/Insurance", card: flat.id, slot: "homeContents", asked: Self.asked), for: id
        )
        await h.sorter().sortInbox()

        let details = try only()
        #expect(details.folder == "Apartment/Insurance")
        #expect(details.accountNumber == AccountNumber(
            shown: NumberReaderTests.policy, field: "policyNumber", card: flat.id, slot: "homeContents"
        ))
        #expect(details.labels == ["Home contents insurance", "Flat Lindenstraße", "Lichtwerke"])
    }

    @Test func aNumberRequestWhoseCardIsGoneStaysReadyWithTheTappedFolderAsItsSuggestion() async throws {
        let id = try scan()
        try requests.write(
            FileRequest(folder: "Bank & Tax", card: CardID(hex: "0123456789abcdef")!, slot: "homeContents", asked: Self.asked), for: id
        )
        await h.sorter().sortInbox()

        let details = try only()
        #expect(details.state == .ready)
        #expect(details.suggestedFolder == "Bank & Tax")
        #expect(details.accountNumber?.card == nil)
        #expect(details.fileRequestDone == Self.asked)
        #expect(try h.inboxNames() == [Harness.sortedName])
        #expect(try names(in: "Bank & Tax").isEmpty)
    }

    @Test func aRequestWaitsInInboxUntilItsToDosAreSaved() async throws {
        let id = try scan()
        try requests.write(FileRequest(folder: "Bank & Tax", asked: Self.asked), for: id)
        h.toDo.failing = true
        let sorter = h.sorter()
        await sorter.sortInbox()

        let waiting = try only()
        #expect(waiting.state == .ready)
        #expect(waiting.done.renamed)
        #expect(!waiting.done.reminder)
        #expect(waiting.fileRequestDone == nil)
        #expect(try h.inboxNames() == [Harness.sortedName])
        #expect(try names(in: "Bank & Tax").isEmpty)

        h.toDo.failing = false
        await sorter.sortInbox()

        let details = try only()
        #expect(details.state == .filed)
        #expect(details.folder == "Bank & Tax")
        #expect(details.fileName == Harness.sortedName)
        #expect(details.done == Done(renamed: true, tagged: true, reminder: true, event: true))
        #expect(h.toDo.reminders.count == 1)
        #expect(h.toDo.events.count == 1)
    }

    @Test func aRuleRequestIgnoresTheLettersNumberLinkedElsewhere() async throws {
        try flat()
        let id = try scan(FixtureLetters.Numbered.homeContents.text)
        try requests.write(FileRequest(folder: "Bank & Tax", asked: Self.asked), for: id)
        await h.sorter().sortInbox()

        let details = try only()
        #expect(details.folder == "Bank & Tax")
        #expect(details.accountNumber == AccountNumber(shown: NumberReaderTests.policy, field: "policyNumber", ignored: true))
        #expect(details.labels == ["Lichtwerke"])
    }

    @Test func readAgainNeverActsOnARequest() async throws {
        let letter = try ReadAgainTests().letter(h, in: DomFolder.inboxName, state: .needsLook)
        try requests.write(FileRequest(folder: "Bank & Tax", asked: Self.asked), for: letter.id)
        await h.sorter().sortInbox()

        let details = try only()
        #expect(details.state == .ready)
        #expect(details.fileRequestDone == nil)
        #expect(try h.inboxNames() == [Harness.sortedName])
    }
}
