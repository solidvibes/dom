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
    "dueDate": "2026-11-15", "dueWithin": null, "toDo": "Pay Lichtwerke €84.20", "suggestedFolder": "Apartment", \
    "newSubfolder": null, "payment": "toPay", "labels": ["Electricity", "apartment"]}
    """

    static let payslip = """
    {"sender": "Musterfirma", "senderFull": null, "addressee": null, "type": "Payslip", "subject": "October", \
    "documentDate": "2026-10-28", "amount": null, "dueDate": null, "dueWithin": null, "toDo": null, "suggestedFolder": "Work/+ new employer", \
    "newSubfolder": "Musterfirma GmbH", "payment": "none", "labels": ["payroll", "Musterfirma GmbH"]}
    """

    /// A broker's car insurance letter: a list topic, To pay without a to-do.
    static let insurance = """
    {"sender": "Kestrel", "senderFull": "Kestrel Versicherungs-AG", "addressee": "Max Mustermann", "type": "Insurance premium", "subject": "Car", \
    "documentDate": "2026-10-28", "amount": {"value": 120, "currency": "EUR"}, "dueDate": "2026-11-20", "dueWithin": null, "toDo": null, \
    "suggestedFolder": "Car/Insurance", "newSubfolder": null, "payment": "toPay", "labels": ["Car insurance"]}
    """

    /// A made-up car insurance policy: once filed, it fills a card.
    static let policy = """
    {"sender": "Kestrel", "senderFull": null, "addressee": null, "type": "Insurance policy", "subject": "Car", \
    "documentDate": "2026-10-28", "amount": null, "dueDate": null, "dueWithin": null, "toDo": null, \
    "suggestedFolder": "Car/Insurance", "newSubfolder": null, "payment": "none", "labels": []}
    """

    /// The Insurance section of a made-up car policy, with the car's identity.
    static let policyFields = """
    {"insurer": "Kestrel", "covers": "car", "policyNumber": null, "costPerYear": {"value": 612, "currency": "EUR"}, \
    "start": "2026-01-01", "end": "2027-12-31", "noticePeriod": {"count": 1, "unit": "month"}, \
    "makeAndModel": "VW Golf", "plate": "K-AB 1234", "vin": null}
    """

    /// A made-up tax letter to a company: its addressee is what a To rule matches.
    static let company = """
    {"sender": "Finanzamt", "senderFull": "Finanzamt Köln", "addressee": "Example Ventures GmbH", "type": "Tax assessment", \
    "subject": "VAT 2025", "documentDate": "2026-10-28", "amount": null, "dueDate": null, "dueWithin": null, "toDo": null, \
    "suggestedFolder": "Bank & Tax/Tax", "newSubfolder": null, "payment": "none", "labels": ["VAT"]}
    """

    /// A made-up payslip from an employer folder on disk.
    static let norvik = """
    {"sender": "Norvik", "senderFull": "Norvik GmbH", "addressee": "Max Mustermann", "type": "Payslip", "subject": "October", \
    "documentDate": "2026-10-28", "amount": {"value": 3000, "currency": "EUR"}, "dueDate": null, "dueWithin": null, "toDo": null, \
    "suggestedFolder": "Work/Norvik GmbH/Payroll", "newSubfolder": null, "payment": "toPay", "labels": ["Payroll"]}
    """

    /// A made-up chimney sweep notice to all residents: a day and a time window, nothing else to do.
    static let chimney = """
    {"sender": "Schornsteinfeger", "senderFull": null, "addressee": "An alle Bewohner", "type": "Notice", \
    "subject": "Chimney inspection", "documentDate": "2026-10-28", "amount": null, "dueDate": "2026-11-18", "dueWithin": null, \
    "toDo": null, "suggestedFolder": "Apartment", "newSubfolder": null, "payment": "none", \
    "appointmentStart": "08:00", "appointmentEnd": "12:00"}
    """

    private struct State {
        var reachable = true
        var installed = ["mistral:latest"]
        var topicAnswer = #"{"topic": "none"}"#
        var whileAnswering: (@Sendable () throws -> Void)?
        var pickAnswer: String?
        var fieldsAnswer = FakeModel.policyFields
        var fieldsForLetter: (@Sendable (String) -> String?)?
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

    /// The card question's answer; `nil` picks the first card (else "new") and Insurance for a policy, none for anything
    /// else. "slow" times out, "away" is Ollama not reachable.
    var pickAnswer: String? {
        get { state.withLock { $0.pickAnswer } }
        set { state.withLock { $0.pickAnswer = newValue } }
    }

    /// The section's values for a letter's text, before `fieldsAnswer`.
    var fieldsForLetter: (@Sendable (String) -> String?)? {
        get { state.withLock { $0.fieldsForLetter } }
        set { state.withLock { $0.fieldsForLetter = newValue } }
    }

    /// The section's values; "slow" times out, "away" is Ollama not reachable.
    var fieldsAnswer: String {
        get { state.withLock { $0.fieldsAnswer } }
        set { state.withLock { $0.fieldsAnswer = newValue } }
    }

    var calls: [[ChatMessage]] { state.withLock { $0.calls } }

    /// The card step's first question.
    var pickCalls: [[ChatMessage]] { calls.filter { $0[0].content.contains("Pick the card the letter is about") } }
    /// The card step's second question.
    var fieldsCalls: [[ChatMessage]] { calls.filter { $0[0].content.contains("write down what it says for the section") } }
    /// A rule's topic question.
    var topicCalls: [[ChatMessage]] { calls.filter { $0[0].content.contains("Pick the topic folder") } }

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
        let letter = messages[1].content
        if messages[0].content.contains("Pick the card the letter is about") {
            if let pickAnswer { return try Self.special(pickAnswer) }
            if letter.contains("slow") { throw OllamaError.timeout }
            if letter.contains("nonsense") { return "Sorry, I can't" }
            guard letter.contains("policy") else { return #"{"card": "none", "section": "none"}"# }
            let card = Self.choices("card", in: format).first { $0.first?.isNumber == true } ?? "new"
            return #"{"card": "\#(card)", "section": "Insurance"}"#
        }
        if messages[0].content.contains("write down what it says for the section") {
            if let answer = fieldsForLetter?(letter) { return answer }
            return try Self.special(fieldsAnswer)
        }
        if messages[0].content.contains("Pick the topic folder") {
            let topicAnswer = topicAnswer
            if topicAnswer == "slow" { throw OllamaError.timeout }
            return topicAnswer
        }
        if letter.contains("slow") { throw OllamaError.timeout }
        if letter.contains("nonsense") { return "{}" }
        if letter.contains("Norvik") { return Self.norvik }
        if letter.contains("chimney") { return Self.chimney }
        if letter.contains("company") { return Self.company }
        if letter.contains("payslip") { return Self.payslip }
        if letter.contains("policy") { return Self.policy }
        if letter.contains("insurance") { return Self.insurance }
        return Self.answer
    }

    private static func special(_ answer: String) throws -> String {
        if answer == "slow" { throw OllamaError.timeout }
        if answer == "away" { throw OllamaError.unreachable }
        return answer
    }

    /// A fixed list in the answer's schema.
    static func choices(_ property: String, in format: JSONValue) -> [String] {
        guard case .object(let schema) = format, case .object(let properties)? = schema["properties"],
              case .object(let field)? = properties[property], case .array(let values)? = field["enum"]
        else { return [] }
        return values.compactMap { if case .string(let value) = $0 { value } else { nil } }
    }
}

final class FakeToDo: ToDoWriting {
    enum DeadlineCall: Equatable {
        case save(DeadlineItem), update(DeadlineItem), complete(DeadlineItem)
    }

    private struct State {
        var access = ToDoAccess(reminders: true, calendar: true)
        var failing = false
        var reminders: [ToDoItem] = []
        var events: [ToDoItem] = []
        var deadlineCalls: [DeadlineCall] = []
    }

    private let state = Mutex(State())

    var access: ToDoAccess {
        get { state.withLock { $0.access } }
        set { state.withLock { $0.access = newValue } }
    }

    /// Reminders and events throw, as with no account on this Mac.
    var failing: Bool {
        get { state.withLock { $0.failing } }
        set { state.withLock { $0.failing = newValue } }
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
        try state.withLock { state in
            if state.failing { throw ToDoWriterError.noReminderAccount }
            guard state.access.reminders else { return nil }
            state.reminders.append(item)
            return ExternalItem(externalID: "reminder-\(state.reminders.count)")
        }
    }

    func saveEvent(_ item: ToDoItem) async throws -> ExternalItem? {
        try state.withLock { state in
            if state.failing { throw ToDoWriterError.noCalendarAccount }
            guard state.access.calendar else { return nil }
            state.events.append(item)
            return ExternalItem(externalID: "event-\(state.events.count)")
        }
    }
}

/// Returns the file's own bytes as the letter's text, so each made-up letter steers the fake model, and `second` as
/// its second reading (empty, as `TextReader` writes for a letter with nothing to add).
struct FakeTextReader: TextReading {
    var second = SecondReading()

    func read(pdfAt url: URL) async throws -> ReadText {
        let text = String(data: try Data(contentsOf: url), encoding: .utf8) ?? "A made-up photographed letter"
        return ReadText(text: text, pageCount: 1, usedOCR: false, second: second)
    }

    func layout(pdfAt url: URL) throws -> (pageCount: Int, needsOCR: Bool) {
        (1, false)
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
        currentSettings = Mutex(SorterSettings(folder: folder.root, model: "mistral", answerTimeout: 5, localModel: "mistral"))
    }

    func sorter(
        textReader: TextReading = FakeTextReader(), now: Date = Harness.today, reader: ReaderIdentity? = nil,
        oldSorterRunning: Bool = false
    ) -> Sorter {
        Sorter(
            settings: settings, documentReader: model, localReader: model, toDoWriter: toDo, textReader: textReader,
            readiness: FileReadiness(stabilityInterval: .zero), now: { now }, scope: reader.map { .namedReader($0) } ?? .everyLetter,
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
    @Test func aDayWithBothTimesMakesATimedEventAndAReminderTheEveningBefore() async throws {
        let h = try Harness()
        try h.inboxFile("Scan.pdf", "A made-up chimney notice to all residents\nMi 18.11., 8–12 Uhr")
        await h.sorter().sortInbox()

        let window = Appointment(start: TimeOfDay(hour: 8, minute: 0)!, end: TimeOfDay(hour: 12, minute: 0)!)
        let details = try #require(try h.details().first)
        #expect(details.appointment == window)
        #expect(details.forYou == nil)
        #expect(h.toDo.reminders.map(\.title) == ["Chimney inspection Wed 8:00–12:00"])
        #expect(h.toDo.reminders.map(\.appointment) == [window])
        #expect(h.toDo.events.map(\.appointment) == [window])
    }

    @Test func happyPath() async throws {
        let h = try Harness()
        try h.inboxFile("Scan 31 Oct.pdf", "Made-up electricity bill, €84.20 due 15.11.2026")
        let sorter = h.sorter()
        await sorter.sortInbox()

        #expect(try h.inboxNames() == [Harness.sortedName])
        let details = try #require(try h.details().first)
        #expect(details.state == .ready)
        #expect(details.done == Done(renamed: true, tagged: true, reminder: true, event: true))
        #expect(details.fileName == Harness.sortedName)
        #expect(details.originalFileName == "Scan 31 Oct.pdf")
        #expect(details.amount == Amount(minor: 8420, currency: "EUR"))
        #expect(details.readWith == ReadWith(model: "mistral", ocr: false, place: .mac))
        #expect(details.reminder == ExternalItem(externalID: "reminder-1"))
        #expect(details.calendarEvent == ExternalItem(externalID: "event-1"))
        #expect(details.labels == ["Lichtwerke"])
        #expect(details.labelTags == ["Lichtwerke"])
        #expect(details.payment == .toPay)
        #expect(details.paymentByOwner == nil)
        #expect(FileManager.default.fileExists(atPath: h.folder.textURL(for: details.id).path(percentEncoded: false)))
        #expect(try h.tags(Harness.sortedName) == ["Apartment", "Lichtwerke"])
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

    @Test func newSubfolderIsOnlySuggestedAndTheCompanyLabelReusesTheSpellingInUse() async throws {
        let h = try Harness()
        try FileManager.default.createDirectory(at: h.folder.root.appending(path: "Work/Norvik GmbH"), withIntermediateDirectories: true)
        try h.inboxFile("Scan 1.pdf", "Made-up electricity bill, due 15.11.2026")
        await h.sorter().sortInbox()
        let first = try #require(try h.details().first)
        var labelled = first
        labelled.labels = ["MUSTERFIRMA"]
        try DetailsStore(folder: h.folder).write(labelled)

        try h.inboxFile("Scan 2.pdf", "Made-up payslip")
        await h.sorter().sortInbox()

        let prompt = try #require(h.model.calls.last?.first?.content)
        #expect(prompt.contains("- Work/Norvik GmbH"))
        let payslip = try #require(try h.details().first { $0.type == "Payslip" })
        #expect(payslip.suggestedFolder == "Work/Musterfirma GmbH")
        #expect(payslip.labels == ["MUSTERFIRMA"])
        #expect(try h.tags(payslip.fileName) == ["Work › Musterfirma GmbH", "MUSTERFIRMA"])
        #expect(try h.folder.folderPaths().contains("Work/Musterfirma GmbH") == false)
        #expect(payslip.folder == "Inbox")
    }

    @Test func aListTopicToPayGetsAToDoAndNoFolderIsMade() async throws {
        let h = try Harness()
        let before = try h.folder.folderPaths()
        try h.inboxFile("Scan.pdf", "Made-up car insurance letter, €120.00 to pay")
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
        try h.inboxFile("Scan 1.pdf", "Made-up electricity bill, due 15.11.2026")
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
        try h.inboxFile("Scan.pdf", "Made-up electricity bill, due 15.11.2026")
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
        try h.inboxFile("Scan.pdf", "Made-up electricity bill, due 15.11.2026")
        let dueDay = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 11, day: 15, hour: 12))!
        await h.sorter(now: dueDay).sortInbox()
        #expect(h.toDo.reminders.count == 1)
        #expect(h.toDo.events.count == 1)
    }

    @Test func restartFinishesOnlyMissingFlags() async throws {
        let h = try Harness()
        try h.inboxFile("Scan.pdf", "Made-up electricity bill, due 15.11.2026")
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
        try h.inboxFile("Scan.pdf", "Made-up electricity bill, due 15.11.2026")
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
        try h.inboxFile("Scan.pdf", "Made-up electricity bill, due 15.11.2026")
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

        try h.inboxFile("Scanned Document.pdf", "Made-up electricity bill, due 15.11.2026")
        await sorter.sortInbox()
        #expect(try h.inboxNames() == [Harness.sortedName])
        #expect(try h.details().count == 2)
        #expect(try h.details().first { $0.fileName == Harness.sortedName }?.state == .ready)
        #expect(h.toDo.reminders.count == 1)
    }

    @Test func ownerRenameWhileReadingStands() async throws {
        let h = try Harness()
        try h.inboxFile("Scan.pdf", "Made-up electricity bill, due 15.11.2026")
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
        #expect(try h.tags("Power October.pdf") == ["Apartment", "Lichtwerke"])
        #expect(h.model.calls.count == 1)
        #expect(h.toDo.reminders.count == 1)
    }

    @Test func crashAfterDetailsFinishesWithoutReadingAgain() async throws {
        let h = try Harness()
        let url = try h.inboxFile("Scan.pdf", "Made-up electricity bill, due 15.11.2026")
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
        try h.inboxFile("B.pdf", "Made-up electricity bill, due 15.11.2026")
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
        try h.inboxFile("Scan.pdf", "Made-up electricity bill, due 15.11.2026")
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
        try h.inboxFile("Scan.pdf", "Made-up electricity bill, due 15.11.2026")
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
        try h.inboxFile("A.pdf", "Made-up electricity bill, due 15.11.2026")
        try h.inboxFile("B.pdf", "Made-up electricity bill, due 15.11.2026")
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
        try h.inboxFile("Scan.pdf", "Made-up electricity bill, due 15.11.2026")
        let sorter = h.sorter()
        await sorter.pause(.paused)

        await sorter.sortInbox()
        #expect(await sorter.status.activity == .paused)
        #expect(try h.inboxNames() == ["Scan.pdf"])
    }
}

struct SorterCardTests {
    static let policyName = "2026-10-28 · Kestrel · Insurance policy · Car.pdf"
    static let golf = "VW Golf · K-AB 1234"
    static let insuranceDeadline = Day(year: 2027, month: 11, day: 30)!

    /// A filed letter in `folderName` with its text kept, brought in at `addedAt`.
    @discardableResult
    static func filedLetter(
        _ h: Harness, in folderName: String = "Car/Insurance", text: String = "Made-up car insurance policy",
        date: Day = Day(year: 2026, month: 10, day: 28)!, addedAt: Date = Harness.today
    ) throws -> DocumentDetails {
        let directory = h.folder.root.appending(path: folderName, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let name = "\(date) · Kestrel · Insurance policy · \(text.count).pdf"
        let url = directory.appending(path: name, directoryHint: .notDirectory)
        try Data(text.utf8).write(to: url)
        var details = DocumentDetails(
            id: try DocumentID.of(fileAt: url), state: .filed, folder: folderName, fileName: name,
            fileSize: Int64(text.utf8.count), originalFileName: "Scan.pdf", addedAt: addedAt
        )
        details.done = Done(renamed: true, tagged: true, reminder: true, event: true)
        details.documentDate = date
        let store = DetailsStore(folder: h.folder)
        try store.write(details)
        try store.writeText(text, for: details.id)
        return details
    }

    /// A car card in Car whose plate the owner typed.
    @discardableResult
    static func car(_ h: Harness, title: String = golf, plate: String = "K-AB 1234") throws -> Card {
        let store = CardStore(folder: h.folder)
        var card = try store.create(kind: .car, title: title, inTopFolder: "Car")
        card.file.setValue(plate, atLine: try #require(card.slot("vehicle")?.field("plate")).line)
        return try store.write(card)
    }

    static func card(_ h: Harness, _ id: CardID) throws -> Card {
        try #require(CardStore(folder: h.folder).cards().first { $0.id == id })
    }

    static func details(_ h: Harness, _ id: DocumentID) throws -> DocumentDetails {
        try #require(try DetailsStore(folder: h.folder).read(id))
    }

    @Test func aLetterInInboxIsNotReadForCards() async throws {
        let h = try Harness()
        try h.inboxFile("Scan 1.pdf", "Made-up car insurance policy")
        await h.sorter().sortInbox()
        let details = try #require(try h.details().first)
        #expect(h.model.calls.count == 1)
        #expect(details.cardsRead == nil)
        #expect(details.state == .ready)
    }

    @Test func aFiledLetterFillsItsSection() async throws {
        let h = try Harness()
        let made = try Self.car(h)
        let letter = try Self.filedLetter(h)
        await h.sorter().sortInbox()

        let card = try Self.card(h, made.id)
        let insurer = try #require(card.slot("insurance")?.field("insurer"))
        #expect(insurer.text == "Kestrel")
        #expect(insurer.origin == .letter(CardLetter(details: letter)))
        #expect(card.slot("insurance")?.field("costPerYear")?.text == "612.00 EUR")
        #expect(card.slot("insurance")?.field("noticePeriod")?.text == "1 month")
        #expect(card.slot("vehicle")?.field("makeAndModel")?.text == "VW Golf")
        #expect(h.model.pickCalls.count == 1)
        #expect(h.model.fieldsCalls.count == 1)
        #expect(h.model.pickCalls[0][0].content.contains("\"1 \(Self.golf)\""))
        let details = try Self.details(h, letter.id)
        #expect(details.cardsRead == Harness.today)
        #expect(details.cardQuestion == nil)
        #expect(details.folder == "Car/Insurance")
        #expect(details.fileName == letter.fileName)
    }

    @Test func aBankStatementCostsOneCallAndNoQuestion() async throws {
        let h = try Harness()
        let made = try Self.car(h)
        let letter = try Self.filedLetter(h, in: "Car", text: "Made-up bank statement")
        await h.sorter().sortInbox()
        #expect(h.model.calls.count == 1)
        #expect(h.model.pickCalls.count == 1)
        let details = try Self.details(h, letter.id)
        #expect(details.cardsRead == Harness.today)
        #expect(details.cardQuestion == nil)
        #expect(try Self.card(h, made.id).file == made.file)

        await h.sorter().sortInbox()
        #expect(h.model.calls.count == 1, "A letter read for cards isn't read again")
    }

    @Test func anUnknownPlateAsksOnceAndACardMadeByHandTakesIt() async throws {
        let h = try Harness()
        let golf = try Self.car(h)
        h.model.fieldsAnswer = #"{"insurer": "Allianz", "costPerYear": {"value": 800, "currency": "EUR"}, "makeAndModel": "BMW 320d", "plate": "B-CD 567"}"#
        let letter = try Self.filedLetter(h)
        await h.sorter().sortInbox()

        let question = try #require(try Self.details(h, letter.id).cardQuestion)
        #expect(question.title == "BMW 320d · B-CD 567")
        #expect(question.slot == "insurance")
        #expect(question.picked == golf.id)
        #expect(question.values["insurer"] == "Allianz")
        #expect(CardStore(folder: h.folder).cards().count == 1)
        #expect(try Self.card(h, golf.id).slot("insurance")?.field("insurer")?.text == nil)

        let bmw = try Self.car(h, title: "BMW", plate: "b-cd567")
        await h.sorter().sortInbox()
        #expect(try Self.details(h, letter.id).cardQuestion == nil)
        #expect(try Self.card(h, bmw.id).slot("insurance")?.field("insurer")?.text == "Allianz")
        #expect(h.model.pickCalls.count == 1)
    }

    @Test func aPersonFolderMakesMeWithoutAsking() async throws {
        let h = try Harness()
        h.model.pickAnswer = #"{"card": "new", "section": "Health insurance"}"#
        h.model.fieldsAnswer = #"{"insurer": "Techniker Krankenkasse", "memberNumber": "K123", "costPerMonth": null, "name": null}"#
        let letter = try Self.filedLetter(h, in: "Health", text: "Made-up health insurance letter")
        await h.sorter().sortInbox()

        let me = try #require(CardStore(folder: h.folder).cards(inTopFolder: "Health").first)
        #expect(me.path == "Health/Me.md")
        #expect(me.slot("health")?.field("insurer")?.text == "Techniker Krankenkasse")
        #expect(try Self.details(h, letter.id).cardQuestion == nil)
    }

    @Test func theOwnersValueIsNeverOverwritten() async throws {
        let h = try Harness()
        let store = CardStore(folder: h.folder)
        var made = try Self.car(h)
        made.file.setValue("My broker", atLine: try #require(made.slot("insurance")?.field("insurer")).line)
        made = try store.write(made)
        let letter = try Self.filedLetter(h)
        await h.sorter().sortInbox()

        let card = try Self.card(h, made.id)
        #expect(card.slot("insurance")?.field("insurer")?.text == "My broker")
        #expect(card.slot("insurance")?.field("insurer")?.origin == .owner)
        #expect(card.sources.slots["insurance"]?.letterSays["insurer"] == CardSources.LetterSays(value: "Kestrel", letter: CardLetter(details: letter)))
        #expect(card.slot("insurance")?.field("costPerYear")?.text == "612.00 EUR")
    }

    @Test func aCardStillOnItsWayFromICloudHoldsTheFolderBack() async throws {
        let h = try Harness()
        let made = try Self.car(h)
        let placeholder = h.folder.root.appending(path: "Car/.\(Self.golf).md.icloud", directoryHint: .notDirectory)
        try FileManager.default.moveItem(at: h.folder.root.appending(path: made.path, directoryHint: .notDirectory), to: placeholder)
        let letter = try Self.filedLetter(h)
        await h.sorter().sortInbox()
        #expect(h.model.calls.isEmpty)
        #expect(try Self.details(h, letter.id).cardsRead == nil)

        try FileManager.default.moveItem(at: placeholder, to: h.folder.root.appending(path: made.path, directoryHint: .notDirectory))
        await h.sorter().sortInbox()
        #expect(try Self.card(h, made.id).slot("insurance")?.field("insurer")?.text == "Kestrel")
    }

    @Test func aCardThisDomCantWriteEndsTheLetterInsteadOfAskingEveryPass() async throws {
        let h = try Harness()
        let made = try Self.car(h)
        let companion = h.folder.cardSourcesURL(for: made.id)
        try Data(#"{"schema": 2, "id": "\#(made.id.hex)"}"#.utf8).write(to: companion)
        let letter = try Self.filedLetter(h)
        await h.sorter().sortInbox()
        #expect(h.model.calls.count == 2)
        #expect(try Self.details(h, letter.id).cardsRead == Harness.today)
        #expect(try Data(contentsOf: companion) == Data(#"{"schema": 2, "id": "\#(made.id.hex)"}"#.utf8))

        await h.sorter().sortInbox()
        #expect(h.model.calls.count == 2)
    }

    @Test func aLetterFromBeforeTheUpdateWaitsForReadFolderAgain() async throws {
        let h = try Harness()
        try Self.car(h)
        let old = try Self.filedLetter(h, addedAt: Harness.today.addingTimeInterval(-86_400))
        await h.sorter().sortInbox()
        #expect(h.model.calls.isEmpty)
        #expect(try Self.details(h, old.id).cardsRead == nil)
        #expect(ReaderHeartbeat.read(in: h.folder)?.cardsSince == Harness.today)
    }

    @Test func cardsSinceStartsAtTheOldestLetterStillInInbox() async throws {
        let h = try Harness()
        try h.inboxFile("Scan 1.pdf", "Made-up electricity bill, due 15.11.2026")
        let earlier = Harness.today.addingTimeInterval(-3600)
        await h.sorter(now: earlier).sortInbox()
        try Self.car(h)
        let filedLater = try Self.filedLetter(h, addedAt: earlier)
        await h.sorter().sortInbox()
        #expect(ReaderHeartbeat.read(in: h.folder)?.cardsSince == earlier)
        #expect(try Self.details(h, filedLater.id).cardsRead != nil)
    }

    @Test func ollamaAwayLeavesTheLetterForALaterPass() async throws {
        let h = try Harness()
        let made = try Self.car(h)
        let letter = try Self.filedLetter(h)
        h.model.fieldsAnswer = "away"
        let first = h.sorter()
        await first.sortInbox()
        #expect(await first.status.activity == .waitingForOllama)
        #expect(try Self.details(h, letter.id).cardsRead == nil)

        h.model.fieldsAnswer = FakeModel.policyFields
        await h.sorter().sortInbox()
        #expect(try Self.details(h, letter.id).cardsRead != nil)
        #expect(try Self.card(h, made.id).slot("insurance")?.field("insurer")?.text == "Kestrel")
    }

    @Test func factsTheOwnerFixedAreUsedInsteadOfTheSecondQuestion() async throws {
        let h = try Harness()
        let made = try Self.car(h)
        var letter = try Self.filedLetter(h)
        var mine = Facts(kind: .insurance, thing: "VW Golf")
        mine["insurer"] = .text("HUK")
        mine["end"] = .day(Day(year: 2028, month: 12, day: 31)!)
        mine["policyNumber"] = .text("H-1")
        letter.facts = mine
        letter.factsEdited = true
        try DetailsStore(folder: h.folder).write(letter)
        await h.sorter().sortInbox()

        #expect(h.model.fieldsCalls.isEmpty)
        let insurance = try #require(try Self.card(h, made.id).slot("insurance"))
        #expect(insurance.field("insurer")?.text == "HUK")
        #expect(insurance.field("end")?.text == "2028-12-31")
        #expect(insurance.field("policyNumber")?.text == "H-1")
    }

    @Test func aSectionGetsOneDeadlineReminderByItsCardLink() async throws {
        let h = try Harness()
        let made = try Self.car(h)
        try Self.filedLetter(h)
        await h.sorter().sortInbox()

        let link = DomLink.cardURL(for: made.id, slot: "insurance")
        #expect(h.toDo.deadlineCalls == [.save(DeadlineItem(
            link: link, title: "Last day to cancel Kestrel insurance (VW Golf): 30 Nov 2027",
            dueDay: Day(year: 2027, month: 11, day: 2)!, label: Self.golf, existing: nil
        ))])
        let card = try Self.card(h, made.id)
        #expect(card.sources.slots["insurance"]?.reminders["end"] == CardSources.SlotReminder(deadline: Self.insuranceDeadline, externalID: "deadline-1"))

        await h.sorter().sortInbox()
        #expect(h.toDo.deadlineCalls.count == 1)
    }

    @Test func oldLetterRemindersAreTickedDoneBeforeTheCardsMakeTheirs() async throws {
        let h = try Harness()
        let made = try Self.car(h)
        var old = try Self.filedLetter(h, text: "Made-up car insurance policy 2025", addedAt: Harness.today.addingTimeInterval(-86_400))
        old.deadlineReminder = DeadlineReminder(deadline: Self.insuranceDeadline, externalID: "old")
        try DetailsStore(folder: h.folder).write(old)
        var unread = try Self.filedLetter(h, in: "Car", text: "Made-up TÜV report", addedAt: Harness.today.addingTimeInterval(-86_400))
        unread.deadlineReminder = DeadlineReminder(deadline: Day(year: 2027, month: 3, day: 1)!, externalID: "tuv")
        try DetailsStore(folder: h.folder).write(unread)
        try Self.filedLetter(h, text: "Made-up car insurance policy 2026")
        await h.sorter().sortInbox()
        #expect(h.toDo.deadlineCalls.isEmpty, "Frozen while letters in Car haven't been read for cards")
        #expect(try Self.card(h, made.id).slot("insurance")?.field("insurer")?.text == "Kestrel")

        for id in [old.id, unread.id] {
            var asked = try Self.details(h, id)
            asked.readCardsAgain = Harness.today
            try DetailsStore(folder: h.folder).write(asked)
        }
        await h.sorter().sortInbox()
        #expect(h.toDo.deadlineCalls.map(\.kindName) == ["complete", "save"])
        guard case .complete(let item)? = h.toDo.deadlineCalls.first else { Issue.record("not ticked"); return }
        #expect(item.link == DomLink.deadlineURL(for: old.id), "The card's reminder takes its place, same day")
        #expect(try Self.details(h, old.id).deadlineReminder?.completed == true)
        #expect(try Self.details(h, unread.id).deadlineReminder?.completed == nil, "Read, but no card reminder takes its place: it stays")

        await h.sorter().sortInbox()
        #expect(h.toDo.deadlineCalls.count == 2, "Ticked once, never deleted")
    }

    @Test func fiveYearsOfOneCarSpelledFiveWaysMakeOneCardWithItsHistory() async throws {
        let h = try Harness()
        let made = try Self.car(h, title: "VW Golf · K-JW 4821", plate: "K-JW 4821")
        let letters = FixtureLetters.yearlyInsurance
        h.model.fieldsForLetter = { text in letters.first { text.contains($0.lines[7]) }?.answer }
        for letter in letters.reversed() {
            var details = try Self.filedLetter(
                h, text: "Made-up policy\n" + letter.lines.joined(separator: "\n"), date: Day(year: letter.year, month: 11, day: 10)!,
                addedAt: Harness.today.addingTimeInterval(-86_400)
            )
            details.readCardsAgain = Harness.today
            try DetailsStore(folder: h.folder).write(details)
        }
        await h.sorter().sortInbox()
        await h.sorter().sortInbox()

        #expect(h.model.pickCalls.count == 5)
        #expect(try h.details().allSatisfy { $0.cardQuestion == nil && $0.readCardsAgain == nil })
        let cards = CardStore(folder: h.folder).cards()
        #expect(cards.map(\.id) == [made.id])
        let insurance = try #require(cards.first?.slot("insurance"))
        #expect(insurance.field("insurer")?.text == "Allianz Versicherungs-AG")
        #expect(insurance.field("policyNumber")?.text == "AS-123-456")
        #expect(insurance.field("costPerYear")?.text == "1212.00 EUR")
        #expect(insurance.sources?.history.count == 4)
        #expect(insurance.sources?.history.first?.fields["costPerYear"] == "980.00 EUR")
        #expect(cards.first?.slot("vehicle")?.field("plate")?.text == "K-JW 4821")
        #expect(h.toDo.deadlineCalls.map(\.kindName) == ["save"])
    }
}

/// "Not for you?": made-up people only. The owner is Alex Example; the bills are addressed to Max Mustermann.
struct NotForYouSorterTests {
    /// Other's Me card with the owner's name typed.
    static func me(_ h: Harness, name: String = "Alex Example") throws {
        let store = CardStore(folder: h.folder)
        var card = try store.create(kind: .person, title: CardKind.meTitle, inTopFolder: "Other")
        card.file.setValue(name, atLine: try #require(card.slot("person")?.field("name")).line)
        try store.write(card)
    }

    @Test func aLetterToSomeoneElseAsksAndGetsNoReminderOrEvent() async throws {
        let h = try Harness()
        try Self.me(h)
        try h.inboxFile("Scan.pdf", "Made-up electricity bill, due 15.11.2026")
        await h.sorter().sortInbox()

        let details = try #require(try h.details().first)
        #expect(details.forYou == .asking)
        #expect(details.done == Done(renamed: true, tagged: true, reminder: true, event: true))
        #expect(details.reminder == nil && details.calendarEvent == nil)
        #expect(h.toDo.reminders.isEmpty && h.toDo.events.isEmpty)
        #expect(try h.inboxNames() == [Harness.sortedName])
    }

    @Test func withNoNameKnownNothingIsHeld() async throws {
        let h = try Harness()
        try h.inboxFile("Scan.pdf", "Made-up electricity bill, due 15.11.2026")
        await h.sorter().sortInbox()
        #expect(try h.details().first?.forYou == nil)
        #expect(h.toDo.reminders.count == 1)
    }

    @Test func aLetterToTheOwnerIsNotHeld() async throws {
        let h = try Harness()
        try Self.me(h, name: "Max Mustermann")
        try h.inboxFile("Scan.pdf", "Made-up electricity bill, due 15.11.2026")
        await h.sorter().sortInbox()
        #expect(try h.details().first?.forYou == nil)
        #expect(h.toDo.reminders.count == 1)
    }

    @Test func anAddresseeTheOwnerSaidIsHisIsNotHeld() async throws {
        let h = try Harness()
        try Self.me(h)
        var earlier = try SorterCardTests.filedLetter(h, in: "Apartment", text: "Made-up earlier letter")
        earlier.addressee = "Max Mustermann"
        earlier.forYou = .yes
        try DetailsStore(folder: h.folder).write(earlier)
        try h.inboxFile("Scan.pdf", "Made-up electricity bill, due 15.11.2026")
        await h.sorter().sortInbox()
        #expect(try h.details().first { $0.folder == DomFolder.inboxName }?.forYou == nil)
    }

    @Test func aHeldLetterIsStillFiledByRequest() async throws {
        let h = try Harness()
        try Self.me(h)
        try FileManager.default.createDirectory(at: h.folder.root.appending(path: "Apartment"), withIntermediateDirectories: true)
        let id = try DocumentID.of(fileAt: try h.inboxFile("Scan.pdf", "Made-up electricity bill, due 15.11.2026"))
        try FileRequestStore(folder: h.folder).write(FileRequest(folder: "Apartment", asked: FileRequestSorterTests.asked), for: id)
        await h.sorter().sortInbox()

        let details = try #require(try DetailsStore(folder: h.folder).read(id))
        #expect(details.forYou == .asking)
        #expect(details.folder == "Apartment" && details.state == .filed)
        #expect(h.toDo.reminders.isEmpty)
    }

    @Test func aHeldFiledLetterIsReadForCardsOnlyOnceItIsYours() async throws {
        let h = try Harness()
        let made = try SorterCardTests.car(h)
        var letter = try SorterCardTests.filedLetter(h)
        letter.forYou = .asking
        try DetailsStore(folder: h.folder).write(letter)
        await h.sorter().sortInbox()
        #expect(h.model.pickCalls.isEmpty)
        #expect(try SorterCardTests.details(h, letter.id).cardsRead == nil)
        #expect(try SorterCardTests.details(h, letter.id).cardQuestion == nil)

        letter.forYou = .no
        try DetailsStore(folder: h.folder).write(letter)
        await h.sorter().sortInbox()
        #expect(h.model.pickCalls.isEmpty)

        letter.forYou = .yes
        try DetailsStore(folder: h.folder).write(letter)
        await h.sorter().sortInbox()
        #expect(h.model.pickCalls.count == 1)
        #expect(try SorterCardTests.details(h, letter.id).cardsRead == Harness.today)
        #expect(try SorterCardTests.card(h, made.id).slot("insurance")?.field("insurer")?.text == "Kestrel")
    }
}
