import CoreGraphics
import DomCore
@testable import DomSorting
import Foundation
import ImageIO
import Synchronization
import Testing
import UniformTypeIdentifiers

final class FakeModel: DocumentReading {
    static let answer = """
    {"sender": "Lichtwerke", "senderFull": "Lichtwerke Europe Sales GmbH", "addressee": "Max Mustermann", "type": "Electricity bill", \
    "subject": "October", "documentDate": "2026-10-28", "amount": {"value": 84.2, "currency": "EUR"}, \
    "dueDate": "2026-11-15", "toDo": "Pay Lichtwerke €84.20", "suggestedFolder": "Apartment", \
    "newSubfolder": null, "payment": "toPay", "labels": ["Electricity", "apartment"], "keepTrack": "none"}
    """

    static let payslip = """
    {"sender": "Musterfirma", "senderFull": null, "addressee": null, "type": "Payslip", "subject": "October", \
    "documentDate": "2026-10-28", "amount": null, "dueDate": null, "toDo": null, "suggestedFolder": "Work/+ new employer", \
    "newSubfolder": "Musterfirma GmbH", "payment": "none", "labels": ["payroll", "Musterfirma GmbH"], "keepTrack": "none"}
    """

    /// A broker's car insurance letter: a list topic, To pay without a to-do.
    static let insurance = """
    {"sender": "Kestrel", "senderFull": "Kestrel Versicherungs-AG", "addressee": "Max Mustermann", "type": "Insurance premium", "subject": "Car", \
    "documentDate": "2026-10-28", "amount": {"value": 120, "currency": "EUR"}, "dueDate": "2026-11-20", "toDo": null, \
    "suggestedFolder": "Car/Insurance", "newSubfolder": null, "payment": "toPay", "labels": ["Car insurance"], "keepTrack": "none"}
    """

    /// A made-up car insurance policy: kept track of, so its facts are asked next.
    static let policy = """
    {"sender": "Kestrel", "senderFull": null, "addressee": null, "type": "Insurance policy", "subject": "Car", \
    "documentDate": "2026-10-28", "amount": null, "dueDate": null, "toDo": null, \
    "suggestedFolder": "Car/Insurance", "newSubfolder": null, "payment": "none", "labels": [], "keepTrack": "insurance"}
    """

    static let policyFacts = """
    {"thing": "VW Golf · K-AB 1234", "fields": {"insurer": "Kestrel", "covers": "car", "policyNumber": null, \
    "costPerYear": {"value": 612, "currency": "EUR"}, "start": "2026-01-01", "end": "2027-12-31", \
    "noticePeriod": {"count": 1, "unit": "month"}}, "extra": []}
    """

    /// A made-up tax letter to a company: its addressee is what a To rule matches.
    static let company = """
    {"sender": "Finanzamt", "senderFull": "Finanzamt Köln", "addressee": "Example Ventures GmbH", "type": "Tax assessment", \
    "subject": "VAT 2025", "documentDate": "2026-10-28", "amount": null, "dueDate": null, "toDo": null, \
    "suggestedFolder": "Bank & Tax/Tax", "newSubfolder": null, "payment": "none", "labels": ["VAT"], "keepTrack": "none"}
    """

    /// A made-up payslip from an employer folder on disk.
    static let norvik = """
    {"sender": "Norvik", "senderFull": "Norvik GmbH", "addressee": "Max Mustermann", "type": "Payslip", "subject": "October", \
    "documentDate": "2026-10-28", "amount": {"value": 3000, "currency": "EUR"}, "dueDate": null, "toDo": null, \
    "suggestedFolder": "Work/Norvik GmbH/Payroll", "newSubfolder": null, "payment": "toPay", "labels": ["Payroll"], "keepTrack": "none"}
    """

    private struct State {
        var reachable = true
        var installed = ["mistral:latest"]
        var topicAnswer = #"{"topic": "none"}"#
        var whileAnswering: (@Sendable () throws -> Void)?
        var factsAnswer = FakeModel.policyFacts
        var calls: [[ChatMessage]] = []
    }

    private let state = Mutex(State())

    var reachable: Bool {
        get { state.withLock { $0.reachable } }
        set { state.withLock { $0.reachable = newValue } }
    }

    var installed: [String] {
        get { state.withLock { $0.installed } }
        set { state.withLock { $0.installed = newValue } }
    }

    /// The answer to a rule's topic question; "slow" times out.
    var topicAnswer: String {
        get { state.withLock { $0.topicAnswer } }
        set { state.withLock { $0.topicAnswer = newValue } }
    }

    /// Runs while the model is "thinking", e.g. the owner renaming the file.
    var whileAnswering: (@Sendable () throws -> Void)? {
        get { state.withLock { $0.whileAnswering } }
        set { state.withLock { $0.whileAnswering = newValue } }
    }

    /// The facts answer; "slow" times out, "away" is Ollama not reachable.
    var factsAnswer: String {
        get { state.withLock { $0.factsAnswer } }
        set { state.withLock { $0.factsAnswer = newValue } }
    }

    var calls: [[ChatMessage]] { state.withLock { $0.calls } }

    var factsCalls: [[ChatMessage]] { calls.filter { $0[0].content.contains("write down the facts") } }
    /// A rule's topic question.
    var topicCalls: [[ChatMessage]] { calls.filter { $0[0].content.contains("Pick the topic folder") } }
    /// Read folder again's kind-only question.
    var kindCalls: [[ChatMessage]] { calls.filter { $0[0].content.contains("say what the owner keeps track of") } }

    func installedModels() async throws -> [String] {
        guard reachable else { throw OllamaError.unreachable }
        return installed
    }

    /// The made-up letter's text decides the answer: "slow" times out, "nonsense" gives an invalid answer.
    func answer(model: String, messages: [ChatMessage], format: JSONValue, timeout: TimeInterval) async throws -> String {
        let whileAnswering = try state.withLock { state throws(OllamaError) in
            guard state.reachable else { throw OllamaError.unreachable }
            state.calls.append(messages)
            return state.whileAnswering
        }
        try whileAnswering?()
        if messages[0].content.contains("write down the facts") {
            let factsAnswer = factsAnswer
            if factsAnswer == "slow" { throw OllamaError.timeout }
            if factsAnswer == "away" { throw OllamaError.unreachable }
            return factsAnswer
        }
        if messages[0].content.contains("Pick the topic folder") {
            let topicAnswer = topicAnswer
            if topicAnswer == "slow" { throw OllamaError.timeout }
            return topicAnswer
        }
        let letter = messages[1].content
        if messages[0].content.contains("say what the owner keeps track of") {
            if letter.contains("slow") { throw OllamaError.timeout }
            if letter.contains("nonsense") { return "{}" }
            return letter.contains("policy") ? #"{"keepTrack": "insurance"}"# : #"{"keepTrack": "none"}"#
        }
        if letter.contains("slow") { throw OllamaError.timeout }
        if letter.contains("nonsense") { return "{}" }
        if letter.contains("Norvik") { return Self.norvik }
        if letter.contains("company") { return Self.company }
        if letter.contains("payslip") { return Self.payslip }
        if letter.contains("policy") { return Self.policy }
        if letter.contains("insurance") { return Self.insurance }
        return Self.answer
    }
}

final class FakeToDo: ToDoWriting {
    enum DeadlineCall: Equatable {
        case save(DeadlineItem), update(DeadlineItem), complete(DeadlineItem)
    }

    private struct State {
        var access = ToDoAccess(reminders: true, calendar: true)
        var reminders: [ToDoItem] = []
        var events: [ToDoItem] = []
        var deadlineCalls: [DeadlineCall] = []
    }

    private let state = Mutex(State())

    var access: ToDoAccess {
        get { state.withLock { $0.access } }
        set { state.withLock { $0.access = newValue } }
    }

    var reminders: [ToDoItem] { state.withLock { $0.reminders } }
    var events: [ToDoItem] { state.withLock { $0.events } }
    var deadlineCalls: [DeadlineCall] { state.withLock { $0.deadlineCalls } }

    func saveDeadlineReminder(_ item: DeadlineItem, now: Date) async throws -> ExternalItem? {
        state.withLock { state in
            guard state.access.reminders else { return nil }
            state.deadlineCalls.append(.save(item))
            return ExternalItem(externalID: "deadline-\(state.deadlineCalls.count)")
        }
    }

    func updateDeadlineReminder(_ item: DeadlineItem, now: Date) async throws -> ExternalItem? {
        state.withLock { state in
            guard state.access.reminders else { return nil }
            state.deadlineCalls.append(.update(item))
            return item.existing
        }
    }

    func completeDeadlineReminder(_ item: DeadlineItem) async throws -> Bool {
        state.withLock { state in
            guard state.access.reminders else { return false }
            state.deadlineCalls.append(.complete(item))
            return true
        }
    }

    func saveReminder(_ item: ToDoItem, now: Date) async throws -> ExternalItem? {
        state.withLock { state in
            guard state.access.reminders else { return nil }
            state.reminders.append(item)
            return ExternalItem(externalID: "reminder-\(state.reminders.count)")
        }
    }

    func saveEvent(_ item: ToDoItem) async throws -> ExternalItem? {
        state.withLock { state in
            guard state.access.calendar else { return nil }
            state.events.append(item)
            return ExternalItem(externalID: "event-\(state.events.count)")
        }
    }
}

/// Returns the file's own bytes as the letter's text, so each made-up letter steers the fake model.
struct FakeTextReader: TextReading {
    func read(pdfAt url: URL) async throws -> ReadText {
        let text = String(data: try Data(contentsOf: url), encoding: .utf8) ?? "A made-up photographed letter"
        return ReadText(text: text, pageCount: 1, usedOCR: false)
    }
}

final class Harness: Sendable {
    static let sortedName = "2026-10-28 · Lichtwerke · Electricity bill · October.pdf"
    static let today = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 10, day: 31, hour: 12))!

    let temp: TempFolder
    let folder: DomFolder
    let model = FakeModel()
    let toDo = FakeToDo()
    private let currentSettings: Mutex<SorterSettings>

    var settings: SorterSettings {
        get { currentSettings.withLock { $0 } }
        set { currentSettings.withLock { $0 = newValue } }
    }

    init() throws {
        temp = try TempFolder()
        folder = DomFolder(root: temp.url.appending(path: "Dom", directoryHint: .isDirectory))
        try folder.setUp()
        currentSettings = Mutex(SorterSettings(folder: folder.root, model: "mistral", answerTimeout: 5))
    }

    func sorter(
        textReader: TextReading = FakeTextReader(), now: Date = Harness.today, reader: ReaderIdentity? = nil,
        oldSorterRunning: Bool = false
    ) -> Sorter {
        Sorter(
            settings: settings, documentReader: model, toDoWriter: toDo, textReader: textReader,
            readiness: FileReadiness(stabilityInterval: .zero), now: { now }, reader: reader,
            oldSorterRunning: { oldSorterRunning }
        )
    }

    var inbox: URL { folder.inbox }

    func inboxURL(_ name: String) -> URL { inbox.appending(path: name, directoryHint: .notDirectory) }

    @discardableResult
    func inboxFile(_ name: String, _ text: String) throws -> URL {
        let url = inboxURL(name)
        try Data(text.utf8).write(to: url)
        return url
    }

    func inboxNames() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: inbox.path(percentEncoded: false))
            .filter { !$0.hasPrefix(".") }.sorted()
    }

    func originals() throws -> [String] {
        let path = folder.originalsFolder.path(percentEncoded: false)
        guard FileManager.default.fileExists(atPath: path) else { return [] }
        return try FileManager.default.contentsOfDirectory(atPath: path).sorted()
    }

    func details() throws -> [DocumentDetails] {
        try DetailsStore(folder: folder).all()
    }

    func tags(_ name: String) throws -> [String] {
        try inboxURL(name).resourceValues(forKeys: [.tagNamesKey]).tagNames ?? []
    }

    func makeJPEG(_ name: String) throws -> URL {
        let url = inboxURL(name)
        let context = try #require(CGContext(
            data: nil, width: 600, height: 800, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 600, height: 800))
        context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 50, y: 600, width: 400, height: 20))
        let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try #require(context.makeImage()), nil)
        #expect(CGImageDestinationFinalize(destination))
        return url
    }
}

struct SorterTests {
    @Test func happyPath() async throws {
        let h = try Harness()
        try h.inboxFile("Scan 31 Oct.pdf", "Made-up electricity bill")
        let sorter = h.sorter()
        await sorter.sortInbox()

        #expect(try h.inboxNames() == [Harness.sortedName])
        let details = try #require(try h.details().first)
        #expect(details.state == .ready)
        #expect(details.done == Done(renamed: true, tagged: true, reminder: true, event: true))
        #expect(details.fileName == Harness.sortedName)
        #expect(details.originalFileName == "Scan 31 Oct.pdf")
        #expect(details.amount == Amount(minor: 8420, currency: "EUR"))
        #expect(details.readWith == ReadWith(model: "mistral", ocr: false))
        #expect(details.reminder == ExternalItem(externalID: "reminder-1"))
        #expect(details.calendarEvent == ExternalItem(externalID: "event-1"))
        #expect(details.labels == ["Lichtwerke", "Electricity"])
        #expect(details.labelTags == ["Lichtwerke", "Electricity"])
        #expect(details.payment == .toPay)
        #expect(details.paymentByOwner == nil)
        #expect(FileManager.default.fileExists(atPath: h.folder.textURL(for: details.id).path(percentEncoded: false)))
        #expect(try h.tags(Harness.sortedName) == ["Apartment", "Lichtwerke", "Electricity"])
        #expect(h.toDo.reminders.map(\.notes) == ["\(Harness.sortedName)\ndom://document/\(details.id.hex)"])
        #expect(h.toDo.events.count == 1)
        #expect(h.model.calls.count == 1)
        #expect(await sorter.status.activity == .allSorted)
        #expect(await sorter.status.needsLook.isEmpty)
    }

    @Test func readingALetterMakesItsThumbnail() async throws {
        let h = try Harness()
        let scan = h.inboxURL("Scan 31 Oct.pdf")
        try TextReaderTests.makePDF([.text(TextReaderTests.germanLetter)], at: scan)
        let bytes = try Data(contentsOf: scan)
        await h.sorter().sortInbox()

        let details = try #require(try h.details().first)
        #expect(details.done.tagged)
        #expect(FileManager.default.fileExists(atPath: h.folder.thumbnailURL(for: details.id).path(percentEncoded: false)))
        #expect(try Data(contentsOf: h.inboxURL(details.fileName)) == bytes)
    }

    @Test func newSubfolderIsOnlySuggestedAndLabelsReuseTheSpellingInUse() async throws {
        let h = try Harness()
        try FileManager.default.createDirectory(at: h.folder.root.appending(path: "Work/Norvik GmbH"), withIntermediateDirectories: true)
        try h.inboxFile("Scan 1.pdf", "Made-up electricity bill")
        await h.sorter().sortInbox()
        let first = try #require(try h.details().first)
        var labelled = first
        labelled.labels = ["Payroll"]
        try DetailsStore(folder: h.folder).write(labelled)

        try h.inboxFile("Scan 2.pdf", "Made-up payslip")
        await h.sorter().sortInbox()

        let prompt = try #require(h.model.calls.last?.first?.content)
        #expect(prompt.contains("- Work/Norvik GmbH"))
        #expect(prompt.contains("Reuse a label from this list when one fits: Payroll."))
        let payslip = try #require(try h.details().first { $0.type == "Payslip" })
        #expect(payslip.suggestedFolder == "Work/Musterfirma GmbH")
        #expect(payslip.labels == ["Musterfirma", "Payroll"])
        #expect(try h.tags(payslip.fileName) == ["Work › Musterfirma GmbH", "Musterfirma", "Payroll"])
        #expect(try h.folder.folderPaths().contains("Work/Musterfirma GmbH") == false)
        #expect(payslip.folder == "Inbox")
    }

    @Test func aListTopicToPayGetsAToDoAndNoFolderIsMade() async throws {
        let h = try Harness()
        let before = try h.folder.folderPaths()
        try h.inboxFile("Scan.pdf", "Made-up car insurance letter")
        await h.sorter().sortInbox()

        let details = try #require(try h.details().first)
        #expect(details.suggestedFolder == "Car/Insurance")
        #expect(details.labels?.first == "Kestrel")
        #expect(details.payment == .toPay)
        #expect(details.toDo == "Pay Kestrel €120.00")
        #expect(h.toDo.reminders.map(\.title) == ["Pay Kestrel €120.00"])
        #expect(try h.folder.folderPaths() == before)
        let prompt = try #require(h.model.calls.last?.first?.content)
        #expect(prompt.contains("- Car/Insurance\n"))
    }

    @Test func aTopicConfirmedElsewhereIsOfferedOnTheNextLetter() async throws {
        let h = try Harness()
        try FileManager.default.createDirectory(at: h.folder.root.appending(path: "Car/Kestrel"), withIntermediateDirectories: true)
        try h.inboxFile("Scan 1.pdf", "Made-up electricity bill")
        await h.sorter().sortInbox()
        let first = try #require(h.model.calls.last?.first?.content)
        #expect(!first.contains("Car/Parking"))
        #expect(!first.contains("Car/Kestrel"))

        try TopicStore(folder: h.folder).add(FolderPath(path: "Car/Parking")!)
        try h.inboxFile("Scan 2.pdf", "Made-up payslip")
        await h.sorter().sortInbox()
        let second = try #require(h.model.calls.last?.first?.content)
        #expect(second.contains("- Car/Parking\n"))
    }

    @Test func pastDueDateMakesNoReminderOrEvent() async throws {
        let h = try Harness()
        try h.inboxFile("Scan.pdf", "Made-up electricity bill")
        let afterDue = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 12))!
        await h.sorter(now: afterDue).sortInbox()

        let details = try #require(try h.details().first)
        #expect(details.done == Done(renamed: true, tagged: true, reminder: true, event: true))
        #expect(details.dueDate == Day(year: 2026, month: 11, day: 15))
        #expect(details.reminder == nil)
        #expect(details.calendarEvent == nil)
        #expect(h.toDo.reminders.isEmpty)
        #expect(h.toDo.events.isEmpty)
    }

    @Test func dueTodayStillMakesReminderAndEvent() async throws {
        let h = try Harness()
        try h.inboxFile("Scan.pdf", "Made-up electricity bill")
        let dueDay = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 11, day: 15, hour: 12))!
        await h.sorter(now: dueDay).sortInbox()
        #expect(h.toDo.reminders.count == 1)
        #expect(h.toDo.events.count == 1)
    }

    @Test func restartFinishesOnlyMissingFlags() async throws {
        let h = try Harness()
        try h.inboxFile("Scan.pdf", "Made-up electricity bill")
        h.toDo.access.reminders = false
        await h.sorter().sortInbox()
        #expect(try h.details().first?.done == Done(renamed: true, tagged: true, reminder: false, event: true))

        h.toDo.access.reminders = true
        await h.sorter().sortInbox()
        #expect(try h.details().first?.done == Done(renamed: true, tagged: true, reminder: true, event: true))
        #expect(h.toDo.reminders.count == 1)
        #expect(h.toDo.events.count == 1)
        #expect(h.model.calls.count == 1)
        #expect(try h.inboxNames() == [Harness.sortedName])
    }

    @Test func ownerRenameIsNotUndone() async throws {
        let h = try Harness()
        try h.inboxFile("Scan.pdf", "Made-up electricity bill")
        await h.sorter().sortInbox()
        try FileManager.default.moveItem(at: h.inboxURL(Harness.sortedName), to: h.inboxURL("Power October.pdf"))

        await h.sorter().sortInbox()
        #expect(try h.inboxNames() == ["Power October.pdf"])
        #expect(try h.details().map(\.fileName) == ["Power October.pdf"])
        #expect(h.model.calls.count == 1)
        #expect(h.toDo.reminders.count == 1)
    }

    @Test func markedUpFileIsNotReadAgain() async throws {
        let h = try Harness()
        try h.inboxFile("Scan.pdf", "Made-up electricity bill")
        await h.sorter().sortInbox()
        let handle = try FileHandle(forWritingTo: h.inboxURL(Harness.sortedName))
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(" with a handwritten note".utf8))
        try handle.close()

        await h.sorter().sortInbox()
        #expect(try h.inboxNames() == [Harness.sortedName])
        #expect(try h.details().count == 1)
        #expect(h.model.calls.count == 1)
    }

    @Test func newFileReusingTheNameOfOneTakenOutIsReadAsNew() async throws {
        let h = try Harness()
        try h.inboxFile("Scanned Document.pdf", "A made-up slow letter")
        let sorter = h.sorter()
        await sorter.sortInbox()
        await sorter.sortInbox()
        #expect(try h.details().first?.state == .needsLook)
        try FileManager.default.moveItem(
            at: h.inboxURL("Scanned Document.pdf"), to: h.folder.root.appending(path: "Other/Slow.pdf")
        )

        try h.inboxFile("Scanned Document.pdf", "Made-up electricity bill")
        await sorter.sortInbox()
        #expect(try h.inboxNames() == [Harness.sortedName])
        #expect(try h.details().count == 2)
        #expect(try h.details().first { $0.fileName == Harness.sortedName }?.state == .ready)
        #expect(h.toDo.reminders.count == 1)
    }

    @Test func ownerRenameWhileReadingStands() async throws {
        let h = try Harness()
        try h.inboxFile("Scan.pdf", "Made-up electricity bill")
        h.model.whileAnswering = { [h] in
            try FileManager.default.moveItem(at: h.inboxURL("Scan.pdf"), to: h.inboxURL("Power October.pdf"))
            h.model.whileAnswering = nil
        }
        let sorter = h.sorter()
        await sorter.sortInbox()
        await sorter.sortInbox()

        #expect(try h.inboxNames() == ["Power October.pdf"])
        let details = try #require(try h.details().first)
        #expect(details.fileName == "Power October.pdf")
        #expect(details.done == Done(renamed: true, tagged: true, reminder: true, event: true))
        #expect(try h.tags("Power October.pdf") == ["Apartment", "Lichtwerke", "Electricity"])
        #expect(h.model.calls.count == 1)
        #expect(h.toDo.reminders.count == 1)
    }

    @Test func crashAfterDetailsFinishesWithoutReadingAgain() async throws {
        let h = try Harness()
        let url = try h.inboxFile("Scan.pdf", "Made-up electricity bill")
        var details = DocumentDetails(
            id: try DocumentID.of(fileAt: url), state: .ready, folder: "Inbox", fileName: "Scan.pdf", fileSize: 24,
            originalFileName: "Scan.pdf", addedAt: Harness.today
        )
        details.sender = "Lichtwerke"
        details.type = "Electricity bill"
        details.subject = "October"
        details.documentDate = Day(year: 2026, month: 10, day: 28)
        details.dueDate = Day(year: 2026, month: 11, day: 15)
        details.toDo = "Pay Lichtwerke €84.20"
        details.suggestedFolder = "Apartment"
        try DetailsStore(folder: h.folder).write(details)

        await h.sorter().sortInbox()
        #expect(h.model.calls.isEmpty)
        #expect(try h.inboxNames() == [Harness.sortedName])
        #expect(try h.details().first?.done == Done(renamed: true, tagged: true, reminder: true, event: true))
        #expect(h.toDo.reminders.count == 1)
        #expect(try h.tags(Harness.sortedName) == ["Apartment"])
    }

    @Test func photoBecomesAPDFNextToAnUnrelatedPDFOfTheSameName() async throws {
        let h = try Harness()
        let photo = try h.makeJPEG("Scan.jpg")
        let photoBytes = try Data(contentsOf: photo)
        let photoHash = try DocumentID.of(fileAt: photo)
        try h.inboxFile("Scan.pdf", "The owner's own made-up letter")

        await h.sorter().sortInbox()
        #expect(try h.inboxNames() == [
            "2026-10-28 · Lichtwerke · Electricity bill · October (2).pdf", Harness.sortedName,
        ])
        let all = try h.details()
        #expect(all.count == 2)
        let fromPhoto = try #require(all.first { $0.originalImage != nil })
        #expect(fromPhoto.originalImage == OriginalImage(file: "originals/\(fromPhoto.id.hex).jpg", sha256: photoHash))
        #expect(fromPhoto.originalFileName == "Scan.jpg")
        #expect(all.first { $0.originalImage == nil }?.originalFileName == "Scan.pdf")
        #expect(try h.originals() == ["\(fromPhoto.id.hex).jpg"])
        #expect(try Data(contentsOf: h.folder.originalURL(for: fromPhoto.id, pathExtension: "jpg")) == photoBytes)
        #expect(h.model.calls.count == 2)
    }

    @Test func photoRecoveryAfterThePDFWasMoved() async throws {
        let h = try Harness()
        let photo = try h.makeJPEG("Scan.jpg")
        try h.inboxFile("Scan.pdf", "The owner's own made-up letter")
        let pdf = h.inboxURL("Scan (2).pdf")
        try ImageToPDF.makePDF(from: [photo], to: pdf)
        let id = try DocumentID.of(fileAt: pdf)
        var details = DocumentDetails(
            id: id, state: .reading, folder: "Inbox", fileName: "Scan (2).pdf", fileSize: 1,
            originalFileName: "Scan.jpg", addedAt: Harness.today
        )
        details.originalImage = OriginalImage(file: "originals/\(id.hex).jpg", sha256: try DocumentID.of(fileAt: photo))
        try DetailsStore(folder: h.folder).write(details)

        await h.sorter().sortInbox()
        #expect(try h.originals() == ["\(id.hex).jpg"])
        #expect(try h.inboxNames().count == 2)
        #expect(!(try h.inboxNames().contains("Scan.jpg")))
        #expect(try h.details().count == 2)
        #expect(try h.details().first { $0.id == id }?.state == .ready)
        #expect(h.model.calls.count == 2)
    }

    @Test func photoRecoveryWhenThePDFWasLost() async throws {
        let h = try Harness()
        let photo = try h.makeJPEG("Scan.jpg")
        let photoHash = try DocumentID.of(fileAt: photo)
        let lost = DocumentID(hex: String(repeating: "0f", count: 32))!
        var stale = DocumentDetails(
            id: lost, state: .reading, folder: "Inbox", fileName: "Scan.pdf", fileSize: 1,
            originalFileName: "Scan.jpg", addedAt: Harness.today
        )
        stale.originalImage = OriginalImage(file: "originals/\(lost.hex).jpg", sha256: photoHash)
        try DetailsStore(folder: h.folder).write(stale)

        await h.sorter().sortInbox()
        let all = try h.details()
        #expect(all.count == 1)
        #expect(all.first?.id != lost)
        #expect(all.first?.originalImage?.sha256 == photoHash)
        #expect(try h.inboxNames() == [Harness.sortedName])
        #expect(try h.originals().count == 1)
    }

    @Test func lockedPDFNeedsALookAndTheNextFileIsRead() async throws {
        let h = try Harness()
        try TextReaderTests.makePDF([.text(TextReaderTests.englishLetter)], at: h.inboxURL("Locked.pdf"), password: "made-up")
        try TextReaderTests.makePDF([.text(TextReaderTests.germanLetter)], at: h.inboxURL("Rechnung.pdf"))
        let sorter = h.sorter(textReader: TextReader())

        await sorter.sortInbox()
        #expect(try h.inboxNames() == [Harness.sortedName, "Locked.pdf"])
        let locked = try #require(try h.details().first { $0.fileName == "Locked.pdf" })
        #expect(locked.state == .needsLook)
        #expect(locked.needsLookReason == .locked)
        #expect(await sorter.status.needsLook.map(\.cause) == [.details(.locked)])
        #expect(await sorter.status.needsLook.first?.url.lastPathComponent == "Locked.pdf")
        #expect(h.model.calls.count == 1)
    }

    @Test func twoTimeoutsNeedALookWhileOtherFilesAreRead() async throws {
        let h = try Harness()
        try h.inboxFile("A.pdf", "A slow made-up letter")
        try h.inboxFile("B.pdf", "Made-up electricity bill")
        let sorter = h.sorter()

        await sorter.sortInbox()
        #expect(try h.inboxNames() == [Harness.sortedName, "A.pdf"])
        #expect(try h.details().count == 1)

        await sorter.sortInbox()
        #expect(try h.inboxNames() == [Harness.sortedName, "A.pdf"])
        #expect(try h.details().first { $0.fileName == "A.pdf" }?.needsLookReason == .modelTimeout)
        #expect(await sorter.status.needsLook.map(\.cause) == [.details(.modelTimeout)])
        #expect(h.model.calls.count == 3)
    }

    @Test func invalidAnswerIsRetriedOnceThenNeedsALook() async throws {
        let h = try Harness()
        try h.inboxFile("A.pdf", "A nonsense made-up letter")
        await h.sorter().sortInbox()

        #expect(try h.inboxNames() == ["A.pdf"])
        #expect(try h.details().first?.needsLookReason == .modelAnswer)
        #expect(h.model.calls.count == 2)
        #expect(h.model.calls[1].count == 4)
        #expect(h.model.calls[1][3].content.contains("the field sender is missing"))
    }

    @Test func ollamaDownLeavesFilesUntouched() async throws {
        let h = try Harness()
        try h.inboxFile("Scan.pdf", "Made-up electricity bill")
        _ = try h.makeJPEG("Photo.jpg")
        h.model.reachable = false
        let sorter = h.sorter()

        await sorter.sortInbox()
        #expect(await sorter.status.activity == .waitingForOllama)
        #expect(try h.inboxNames() == ["Photo.jpg", "Scan.pdf"])
        #expect(try h.details().isEmpty)
        #expect(try h.originals().isEmpty)

        h.model.reachable = true
        await sorter.sortInbox()
        #expect(await sorter.status.activity == .allSorted)
        #expect(try h.details().count == 2)
        #expect(try h.originals().count == 1)
    }

    @Test func modelMustBeChosenAndInstalled() async throws {
        let h = try Harness()
        try h.inboxFile("Scan.pdf", "Made-up electricity bill")
        h.settings.model = nil
        let unchosen = h.sorter()
        await unchosen.sortInbox()
        #expect(await unchosen.status.activity == .chooseModel)

        h.settings.model = "llama3.2"
        let missing = h.sorter()
        await missing.sortInbox()
        #expect(await missing.status.activity == .modelNotInstalled("llama3.2"))
        #expect(try h.inboxNames() == ["Scan.pdf"])
        #expect(h.model.calls.isEmpty)
    }

    @Test func duplicateIsLeftForTheOwner() async throws {
        let h = try Harness()
        try h.inboxFile("A.pdf", "Made-up electricity bill")
        try h.inboxFile("B.pdf", "Made-up electricity bill")
        let sorter = h.sorter()

        await sorter.sortInbox()
        #expect(try h.inboxNames() == [Harness.sortedName, "B.pdf"])
        #expect(try h.details().count == 1)
        #expect(await sorter.status.needsLook.map(\.cause) == [.duplicate])
        #expect(h.model.calls.count == 1)
        #expect(h.toDo.reminders.count == 1)
    }

    @Test func unsupportedFileNeedsALook() async throws {
        let h = try Harness()
        try h.inboxFile("Notes.docx", "Made-up notes")
        let sorter = h.sorter()

        await sorter.sortInbox()
        #expect(try h.inboxNames() == ["Notes.docx"])
        #expect(try h.details().first?.needsLookReason == .unsupported)
        #expect(await sorter.status.needsLook.map(\.cause) == [.details(.unsupported)])
        #expect(h.model.calls.isEmpty)
    }

    @Test func pausedSortsNothing() async throws {
        let h = try Harness()
        try h.inboxFile("Scan.pdf", "Made-up electricity bill")
        let sorter = h.sorter()
        await sorter.pause()

        await sorter.sortInbox()
        #expect(await sorter.status.activity == .paused)
        #expect(try h.inboxNames() == ["Scan.pdf"])
    }
}

struct SorterFactsTests {
    static let policyName = "2026-10-28 · Kestrel · Insurance policy · Car.pdf"

    /// A filed letter in `folderName` whose facts are still to be asked, with its text kept.
    @discardableResult
    func pendingLetter(_ h: Harness, in folderName: String = "Car/Insurance", edited: Facts? = nil) throws -> DocumentDetails {
        let directory = h.folder.root.appending(path: folderName, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appending(path: Self.policyName, directoryHint: .notDirectory)
        try Data("Made-up car insurance policy".utf8).write(to: url)
        var details = DocumentDetails(
            id: try DocumentID.of(fileAt: url), state: .filed, folder: folderName, fileName: Self.policyName,
            fileSize: 28, originalFileName: "Scan.pdf", addedAt: Harness.today
        )
        details.done = Done(renamed: true, tagged: true, reminder: true, event: true)
        details.factsPending = .insurance
        details.facts = edited
        details.factsEdited = edited == nil ? nil : true
        let store = DetailsStore(folder: h.folder)
        try store.write(details)
        try store.writeText("Made-up car insurance policy", for: details.id)
        return details
    }

    @Test func aPayslipMakesExactlyOneModelCall() async throws {
        let h = try Harness()
        try h.inboxFile("Scan 1.pdf", "Made-up payslip")
        await h.sorter().sortInbox()
        let details = try #require(try h.details().first)
        #expect(h.model.calls.count == 1)
        #expect(details.factsPending == nil)
        #expect(details.facts == nil)
    }

    @Test func aPolicyGetsItsFactsInTheSamePass() async throws {
        let h = try Harness()
        try h.inboxFile("Scan 1.pdf", "Made-up car insurance policy")
        await h.sorter().sortInbox()
        let details = try #require(try h.details().first)
        #expect(h.model.calls.count == 2)
        #expect(h.model.factsCalls.count == 1)
        #expect(details.state == .ready)
        #expect(details.factsPending == nil)
        #expect(details.facts?.kind == .insurance)
        #expect(details.facts?.thing == "VW Golf · K-AB 1234")
        #expect(details.facts?.day("end") == Day(year: 2027, month: 12, day: 31))
        #expect(details.factsEdited == nil)
        #expect(try h.inboxNames() == [Self.policyName])
    }

    @Test func ollamaAwayKeepsFactsPendingAndARestartAsks() async throws {
        let h = try Harness()
        try h.inboxFile("Scan 1.pdf", "Made-up car insurance policy")
        h.model.factsAnswer = "away"
        let first = h.sorter()
        await first.sortInbox()
        let pending = try #require(try h.details().first)
        #expect(pending.factsPending == .insurance)
        #expect(pending.facts == nil)
        #expect(pending.state == .ready)
        #expect(pending.needsLookReason == nil)
        #expect(await first.status.activity == .waitingForOllama)

        h.model.factsAnswer = FakeModel.policyFacts
        await h.sorter().sortInbox()
        let details = try #require(try h.details().first)
        #expect(details.factsPending == nil)
        #expect(details.facts?.text("insurer") == "Kestrel")
        #expect(h.model.calls.count - h.model.factsCalls.count == 1)
    }

    @Test func aFiledLetterWithFactsPendingGetsItsFacts() async throws {
        let h = try Harness()
        let letter = try pendingLetter(h)
        await h.sorter().sortInbox()
        let details = try #require(try DetailsStore(folder: h.folder).read(letter.id))
        #expect(details.factsPending == nil)
        #expect(details.facts?.amount("costPerYear") == Amount(minor: 61200, currency: "EUR"))
        #expect(details.folder == "Car/Insurance")
        #expect(details.fileName == Self.policyName)
        #expect(h.model.calls.count == 1)
    }

    @Test func theOwnersFactsAreNeverOverwritten() async throws {
        let h = try Harness()
        let mine = Facts(kind: .insurance, thing: "Fiat 500")
        let letter = try pendingLetter(h, edited: mine)
        await h.sorter().sortInbox()
        let details = try #require(try DetailsStore(folder: h.folder).read(letter.id))
        #expect(details.facts == mine)
        #expect(details.factsPending == nil)
        #expect(h.model.calls.isEmpty)
    }

    @Test func twoBadAnswersEndTheStepWithoutFacts() async throws {
        let h = try Harness()
        var earlier = Facts(kind: .insurance, thing: "VW Golf")
        earlier["insurer"] = .text("Kestrel")
        var letter = try pendingLetter(h)
        letter.facts = earlier
        try DetailsStore(folder: h.folder).write(letter)
        h.model.factsAnswer = "Sorry, I can't"
        await h.sorter().sortInbox()
        let details = try #require(try DetailsStore(folder: h.folder).read(letter.id))
        #expect(h.model.factsCalls.count == 2)
        #expect(h.model.factsCalls[1].last?.content.contains("the answer is not a JSON object") == true)
        #expect(details.factsPending == nil)
        #expect(details.facts == earlier)
        #expect(details.state == .filed)
    }

    @Test func aTimeoutEndsTheStep() async throws {
        let h = try Harness()
        let letter = try pendingLetter(h)
        h.model.factsAnswer = "slow"
        await h.sorter().sortInbox()
        let details = try #require(try DetailsStore(folder: h.folder).read(letter.id))
        #expect(h.model.factsCalls.count == 1)
        #expect(details.factsPending == nil)
        #expect(details.facts == nil)
    }

    @Test func aPolicyGetsOneDeadlineReminder() async throws {
        let h = try Harness()
        try h.inboxFile("Scan 1.pdf", "Made-up car insurance policy")
        await h.sorter().sortInbox()
        let details = try #require(try h.details().first)
        #expect(h.toDo.deadlineCalls == [.save(DeadlineItem(
            id: details.id, title: "Last day to cancel Kestrel car insurance: 30 Nov 2027",
            dueDay: Day(year: 2027, month: 11, day: 2)!, fileName: Self.policyName, existing: nil
        ))])
        #expect(details.deadlineReminder == DeadlineReminder(deadline: Day(year: 2027, month: 11, day: 30)!, externalID: "deadline-1"))
        #expect(h.toDo.reminders.isEmpty)

        await h.sorter().sortInbox()
        #expect(h.toDo.deadlineCalls.count == 1)
    }
}
