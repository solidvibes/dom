@testable import DomCore
import Foundation
import Synchronization
import Testing

struct DetailsEditorTests {
    @Test func previewNameFollowsTheEdit() throws {
        let f = try DomFixture()
        let details = try f.document("Inbox", DomFixture.billName)
        var edit = DetailsEdit(details)
        #expect(DetailsEditor.previewName(edit, addedAt: details.addedAt) == DomFixture.billName)
        edit.subject = "  November "
        #expect(DetailsEditor.previewName(edit, addedAt: details.addedAt) == "2026-10-28 · Lichtwerke · Electricity bill · November.pdf")
        edit.documentDate = nil
        edit.sender = " "
        #expect(DetailsEditor.previewName(edit, addedAt: details.addedAt) == "\(Day(date: details.addedAt)) · Unknown · Electricity bill · November.pdf")
    }

    @Test func editingTheSubjectRenamesTheFile() throws {
        let f = try DomFixture()
        let details = try f.document("Inbox", DomFixture.billName)
        let item = try #require(try f.library().inbox.first)
        var edit = DetailsEdit(details)
        edit.subject = "November"
        edit.amount = Amount(minor: 8420, currency: "EUR")

        let saved = try DetailsEditor(folder: f.folder).save(edit, for: item)
        let renamed = "2026-10-28 · Lichtwerke · Electricity bill · November.pdf"
        #expect(saved.fileName == renamed)
        #expect(try f.names(in: "Inbox") == [renamed])
        let stored = try #require(try f.store.read(details.id))
        #expect(stored == saved)
        #expect(stored.amount == Amount(minor: 8420, currency: "EUR"))
    }

    @Test func editingOnlyTheToDoKeepsTheName() throws {
        let f = try DomFixture()
        try f.document("Inbox", "Power October.pdf")
        let item = try #require(try f.library().inbox.first)
        var edit = DetailsEdit(try #require(item.details))
        edit.toDo = "Pay Lichtwerke €84.20"
        edit.dueDate = Day(year: 2026, month: 11, day: 15)

        let saved = try DetailsEditor(folder: f.folder).save(edit, for: item)
        #expect(saved.fileName == "Power October.pdf")
        #expect(try f.names(in: "Inbox") == ["Power October.pdf"])
        #expect(try f.store.read(saved.id)?.toDo == "Pay Lichtwerke €84.20")
    }

    @Test func renameOnEditNeverReplaces() throws {
        let f = try DomFixture()
        let details = try f.document("Apartment", DomFixture.billName, state: .filed)
        let taken = "2026-10-28 · Lichtwerke · Electricity bill · November.pdf"
        try f.file("Apartment", taken, "The owner's own made-up file")
        let item = try #require(try f.library().items(in: "Apartment").first { $0.details != nil })
        var edit = DetailsEdit(details)
        edit.subject = "November"

        let saved = try DetailsEditor(folder: f.folder).save(edit, for: item)
        #expect(saved.fileName == "2026-10-28 · Lichtwerke · Electricity bill · November (2).pdf")
        #expect(try String(contentsOf: f.url("Apartment", taken), encoding: .utf8) == "The owner's own made-up file")
    }

    @Test func ownFilesCannotBeEdited() throws {
        let f = try DomFixture()
        try f.file("Car", "My own notes.pdf")
        let item = try #require(try f.library().items(in: "Car").first)
        let details = DocumentDetails(
            id: DocumentID(hex: String(repeating: "0e", count: 32))!, state: .ready, folder: "Car", fileName: "x.pdf",
            fileSize: 1, originalFileName: "x.pdf", addedAt: .now
        )
        #expect(throws: FilerError.notADomDocument) { try DetailsEditor(folder: f.folder).save(DetailsEdit(details), for: item) }
        #expect(try f.names(in: "Car") == ["My own notes.pdf"])
    }

    @Test func paperCopy() throws {
        let f = try DomFixture()
        let details = try f.document("Apartment", DomFixture.billName, state: .filed)
        let editor = DetailsEditor(folder: f.folder)
        try editor.setPaperCopy(PaperCopy(status: .kept, place: "Blue binder"), for: details.id)
        #expect(try f.store.read(details.id)?.paperCopy == PaperCopy(status: .kept, place: "Blue binder"))
        try editor.setPaperCopy(PaperCopy(status: .none), for: details.id)
        #expect(try f.store.read(details.id)?.paperCopy == PaperCopy(status: .none))
        #expect(try f.names(in: "Apartment") == [DomFixture.billName])
    }

    @Test func removingALabelSavesAtOnceAndTakesOnlyDomsTag() throws {
        let f = try DomFixture()
        var details = try f.document("Apartment", DomFixture.billName, state: .filed)
        details.labels = ["Lichtwerke", "Electricity"]
        details.labelTags = ["Lichtwerke"]
        try f.store.write(details)
        let url = f.url("Apartment", DomFixture.billName)
        #if os(macOS)
        try (url as NSURL).setResourceValue(["Lichtwerke", "Electricity"], forKey: .tagNamesKey)
        #endif
        let item = try #require(try f.library().items(in: "Apartment").first)
        let editor = DetailsEditor(folder: f.folder)

        try editor.removeLabel("lichtwerke", from: item)
        var saved = try #require(try f.store.read(details.id))
        #expect(saved.labels == ["Electricity"])
        #if os(macOS)
        #expect(saved.labelTags == nil)
        #expect(try SuggestionTag.tags(of: url) == ["Electricity"])
        #endif

        try editor.removeLabel("Electricity", from: item)
        saved = try #require(try f.store.read(details.id))
        #expect(saved.labels == nil)
        #if os(macOS)
        #expect(try SuggestionTag.tags(of: url) == ["Electricity"])
        #endif
        #expect(try f.names(in: "Apartment") == [DomFixture.billName])
    }
}

final class FakeToDoWriter: ToDoSyncing {
    private struct State {
        var access = true
        var failing = false
        var calls: [String] = []
    }

    private let state = Mutex(State())

    var access: Bool {
        get { state.withLock { $0.access } }
        set { state.withLock { $0.access = newValue } }
    }

    var failing: Bool {
        get { state.withLock { $0.failing } }
        set { state.withLock { $0.failing = newValue } }
    }

    var calls: [String] {
        get { state.withLock { $0.calls } }
        set { state.withLock { $0.calls = newValue } }
    }

    func updateReminder(_ item: ToDoItem, now: Date) async throws -> ExternalItem? {
        let (access, failing) = state.withLock {
            $0.calls.append("updateReminder \(item.title) \(item.dueDate.map(String.init(describing:)) ?? "-")")
            return ($0.access, $0.failing)
        }
        if failing { throw ToDoWriterError.noReminderAccount }
        return access ? ExternalItem(externalID: "rem-1") : nil
    }

    func updateEvent(_ item: ToDoItem) async throws -> ExternalItem? {
        let access = record("updateEvent \(item.title)")
        return access ? ExternalItem(externalID: "evt-1") : nil
    }

    func removeReminder(_ item: ToDoItem) async throws -> Bool {
        record("removeReminder \(item.existing?.externalID ?? "-")")
    }

    func removeEvent(_ item: ToDoItem) async throws -> Bool {
        record("removeEvent \(item.existing?.externalID ?? "-")")
    }

    private func record(_ call: String) -> Bool {
        state.withLock {
            $0.calls.append(call)
            return $0.access
        }
    }
}

struct DetailsEditorToDoSyncTests {
    static func item(_ f: DomFixture, toDo: String? = nil, dueDate: Day? = nil, reminder: Bool = false) throws -> LibraryItem {
        var details = try f.document("Inbox", "Power October.pdf")
        details.toDo = toDo
        details.dueDate = dueDate
        if reminder {
            details.reminder = ExternalItem(externalID: "rem-1")
            details.calendarEvent = ExternalItem(externalID: "evt-1")
        }
        try f.store.write(details)
        return try #require(try f.library().inbox.first)
    }

    @Test func changingTheToDoUpdatesBothAndStoresTheIDs() async throws {
        let f = try DomFixture()
        let item = try Self.item(f)
        var edit = DetailsEdit(try #require(item.details))
        edit.toDo = "Pay Lichtwerke"
        edit.dueDate = Day(year: 2026, month: 11, day: 15)
        let writer = FakeToDoWriter()

        let saved = try await DetailsEditor(folder: f.folder).save(edit, for: item, syncing: writer)
        #expect(writer.calls == ["updateReminder Pay Lichtwerke 2026-11-15", "updateEvent Pay Lichtwerke"])
        #expect(!saved.toDoFailed)
        let stored = try #require(try f.store.read(saved.details.id))
        #expect(stored.reminder == ExternalItem(externalID: "rem-1"))
        #expect(stored.calendarEvent == ExternalItem(externalID: "evt-1"))
        #expect(stored.done.reminder && stored.done.event)
        #expect(stored.toDo == "Pay Lichtwerke")
    }

    @Test func clearingRemovesOnlyWhatDomMade() async throws {
        let f = try DomFixture()
        let item = try Self.item(f, toDo: "Pay Lichtwerke", dueDate: Day(year: 2026, month: 11, day: 15), reminder: true)
        var edit = DetailsEdit(try #require(item.details))
        edit.toDo = nil
        edit.dueDate = nil
        let writer = FakeToDoWriter()

        let saved = try await DetailsEditor(folder: f.folder).save(edit, for: item, syncing: writer)
        #expect(writer.calls == ["removeReminder rem-1", "removeEvent evt-1"])
        let stored = try #require(try f.store.read(saved.details.id))
        #expect(stored.reminder == nil && stored.calendarEvent == nil)
    }

    @Test func otherEditsTouchNothing() async throws {
        let f = try DomFixture()
        let item = try Self.item(f, toDo: "Pay Lichtwerke", dueDate: Day(year: 2026, month: 11, day: 15), reminder: true)
        var edit = DetailsEdit(try #require(item.details))
        edit.amount = Amount(minor: 8420, currency: "EUR")
        let writer = FakeToDoWriter()

        _ = try await DetailsEditor(folder: f.folder).save(edit, for: item, syncing: writer)
        #expect(writer.calls.isEmpty)
    }

    @Test func accessOffKeepsTheIDs() async throws {
        let f = try DomFixture()
        let item = try Self.item(f, toDo: "Pay Lichtwerke", reminder: true)
        var edit = DetailsEdit(try #require(item.details))
        edit.toDo = nil
        let writer = FakeToDoWriter()
        writer.access = false

        let saved = try await DetailsEditor(folder: f.folder).save(edit, for: item, syncing: writer)
        #expect(try f.store.read(saved.details.id)?.reminder == ExternalItem(externalID: "rem-1"))
    }

    @Test func aFailureStillSavesTheEdit() async throws {
        let f = try DomFixture()
        let item = try Self.item(f)
        var edit = DetailsEdit(try #require(item.details))
        edit.toDo = "Pay Lichtwerke"
        let writer = FakeToDoWriter()
        writer.failing = true

        let saved = try await DetailsEditor(folder: f.folder).save(edit, for: item, syncing: writer)
        #expect(saved.toDoFailed)
        #expect(try f.store.read(saved.details.id)?.toDo == "Pay Lichtwerke")
    }

    @Test func turningTheReminderOffRemovesItAndAnEditDoesNotBringItBack() async throws {
        let f = try DomFixture()
        let item = try Self.item(f, toDo: "Pay Lichtwerke", dueDate: Day(year: 2026, month: 11, day: 15), reminder: true)
        let editor = DetailsEditor(folder: f.folder)
        let writer = FakeToDoWriter()

        let off = try #require(try await editor.setReminder(false, for: item.details!.id, syncing: writer))
        #expect(writer.calls == ["removeReminder rem-1"])
        #expect(off.reminder == nil && off.reminderOff == true && off.done.reminder)
        #expect(off.calendarEvent == ExternalItem(externalID: "evt-1"))

        writer.calls = []
        let current = try #require(try f.library().inbox.first)
        var edit = DetailsEdit(try #require(current.details))
        edit.dueDate = Day(year: 2026, month: 11, day: 20)
        edit.toDo = "Pay Lichtwerke soon"
        _ = try await editor.save(edit, for: current, syncing: writer)
        #expect(writer.calls == ["updateEvent Pay Lichtwerke soon"])
        #expect(try f.store.read(off.id)?.reminder == nil)

        writer.calls = []
        let on = try #require(try await editor.setReminder(true, for: off.id, syncing: writer))
        #expect(writer.calls == ["updateReminder Pay Lichtwerke soon 2026-11-20"])
        #expect(on.reminder == ExternalItem(externalID: "rem-1") && on.reminderOff == nil)
        #expect(try f.store.read(on.id)?.reminderOff == nil)
    }

    @Test func turningTheEventOffIsRemembered() async throws {
        let f = try DomFixture()
        let item = try Self.item(f, toDo: "Pay Lichtwerke", dueDate: Day(year: 2026, month: 11, day: 15), reminder: true)
        let editor = DetailsEditor(folder: f.folder)
        let writer = FakeToDoWriter()

        let off = try #require(try await editor.setEvent(false, for: item.details!.id, syncing: writer))
        #expect(writer.calls == ["removeEvent evt-1"])
        #expect(off.calendarEvent == nil && off.eventOff == true && off.done.event)

        writer.calls = []
        let current = try #require(try f.library().inbox.first)
        var edit = DetailsEdit(try #require(current.details))
        edit.dueDate = Day(year: 2026, month: 11, day: 20)
        _ = try await editor.save(edit, for: current, syncing: writer)
        #expect(writer.calls == ["updateReminder Pay Lichtwerke 2026-11-20"])
        #expect(try f.store.read(off.id)?.calendarEvent == nil)
    }

    @Test func switchesWithAccessOffChangeNothing() async throws {
        let f = try DomFixture()
        let item = try Self.item(f, toDo: "Pay Lichtwerke", dueDate: Day(year: 2026, month: 11, day: 15), reminder: true)
        let writer = FakeToDoWriter()
        writer.access = false

        let editor = DetailsEditor(folder: f.folder)
        #expect(try await editor.setReminder(false, for: item.details!.id, syncing: writer) == nil)
        #expect(try await editor.setEvent(false, for: item.details!.id, syncing: writer) == nil)
        let stored = try #require(try f.store.read(item.details!.id))
        #expect(stored.reminder == ExternalItem(externalID: "rem-1") && stored.reminderOff == nil)
        #expect(stored.calendarEvent == ExternalItem(externalID: "evt-1") && stored.eventOff == nil)
    }
}

struct PaymentMarkTests {
    /// 31 Oct 2026, before the made-up due dates.
    let now = Date(timeIntervalSince1970: 1_793_481_243)
    let due = Day(year: 2026, month: 11, day: 15)

    func item(_ f: DomFixture, toDo: String? = nil, dueDate: Day? = nil, reminder: Bool = false, amount: Bool = true) throws -> LibraryItem {
        let item = try DetailsEditorToDoSyncTests.item(f, toDo: toDo, dueDate: dueDate, reminder: reminder)
        guard amount else { return item }
        var details = try #require(item.details)
        details.amount = Amount(minor: 8420, currency: "EUR")
        try f.store.write(details)
        return try #require(try f.library().inbox.first)
    }

    @Test func toPayWithoutAToDoWritesOneWithAReminder() async throws {
        let f = try DomFixture()
        let item = try item(f, dueDate: due)
        let writer = FakeToDoWriter()

        let saved = try await DetailsEditor(folder: f.folder).setPayment(.toPay, for: item, syncing: writer, now: now)
        #expect(writer.calls == ["updateReminder Pay Lichtwerke €84.20 2026-11-15", "updateEvent Pay Lichtwerke €84.20"])
        let stored = try #require(try f.store.read(saved.details.id))
        #expect(stored.payment == .toPay && stored.paymentByOwner == true)
        #expect(stored.toDo == "Pay Lichtwerke €84.20")
        #expect(stored.reminder == ExternalItem(externalID: "rem-1"))
        #expect(stored.fileName == "Power October.pdf")
    }

    @Test func toPayWithoutASenderOrAmount() {
        #expect(PaymentMark.toDo(sender: nil, amount: nil) == "Pay this letter")
        #expect(PaymentMark.toDo(sender: "Lichtwerke", amount: nil) == "Pay Lichtwerke")
    }

    @Test func toPayKeepsAnExistingToDo() async throws {
        let f = try DomFixture()
        let item = try item(f, toDo: "Transfer the rent", dueDate: due, reminder: true)
        let writer = FakeToDoWriter()

        let saved = try await DetailsEditor(folder: f.folder).setPayment(.toPay, for: item, syncing: writer, now: now)
        #expect(writer.calls.isEmpty)
        #expect(saved.details.toDo == "Transfer the rent")
        #expect(try f.store.read(saved.details.id)?.payment == .toPay)
    }

    @Test func paidTurnsDomsReminderOffAndKeepsTheEvent() async throws {
        let f = try DomFixture()
        let item = try item(f, toDo: "Pay Lichtwerke", dueDate: due, reminder: true)
        let writer = FakeToDoWriter()

        let saved = try await DetailsEditor(folder: f.folder).setPayment(.paid, for: item, syncing: writer, now: now)
        #expect(writer.calls == ["removeReminder rem-1"])
        let stored = try #require(try f.store.read(saved.details.id))
        #expect(stored.payment == .paid && stored.paymentByOwner == true)
        #expect(stored.reminder == nil && stored.reminderOff == true)
        #expect(stored.calendarEvent == ExternalItem(externalID: "evt-1"))
        #expect(stored.toDo == "Pay Lichtwerke")
    }

    @Test func toPayTurnsATurnedOffReminderBackOn() async throws {
        let f = try DomFixture()
        let item = try item(f, toDo: "Pay Lichtwerke", dueDate: due, reminder: true)
        let editor = DetailsEditor(folder: f.folder)
        let writer = FakeToDoWriter()
        _ = try await editor.setPayment(.paid, for: item, syncing: writer, now: now)
        writer.calls = []

        let saved = try await editor.setPayment(.toPay, for: try #require(try f.library().inbox.first), syncing: writer, now: now)
        #expect(writer.calls == ["updateReminder Pay Lichtwerke 2026-11-15"])
        let stored = try #require(try f.store.read(saved.details.id))
        #expect(stored.reminder == ExternalItem(externalID: "rem-1") && stored.reminderOff == nil)
        #expect(stored.payment == .toPay)
    }

    @Test func aPastDueDateGetsTheToDoButNoReminder() async throws {
        let f = try DomFixture()
        let item = try item(f, dueDate: Day(year: 2026, month: 10, day: 1))
        let writer = FakeToDoWriter()

        let saved = try await DetailsEditor(folder: f.folder).setPayment(.toPay, for: item, syncing: writer, now: now)
        #expect(writer.calls.isEmpty)
        let stored = try #require(try f.store.read(saved.details.id))
        #expect(stored.toDo == "Pay Lichtwerke €84.20")
        #expect(stored.reminder == nil)
    }

    @Test func withAccessOffTheMarkIsSavedAndTheReminderStays() async throws {
        let f = try DomFixture()
        let item = try item(f, toDo: "Pay Lichtwerke", dueDate: due, reminder: true)
        let writer = FakeToDoWriter()
        writer.access = false

        let saved = try await DetailsEditor(folder: f.folder).setPayment(.paid, for: item, syncing: writer, now: now)
        let stored = try #require(try f.store.read(saved.details.id))
        #expect(stored.payment == .paid)
        #expect(stored.reminder == ExternalItem(externalID: "rem-1") && stored.reminderOff == nil)
    }

    @Test func noPaymentChangesOnlyTheMark() async throws {
        let f = try DomFixture()
        let item = try item(f, toDo: "Pay Lichtwerke", dueDate: due, reminder: true)
        let writer = FakeToDoWriter()

        let saved = try await DetailsEditor(folder: f.folder).setPayment(nil, for: item, syncing: writer, now: now)
        #expect(writer.calls.isEmpty)
        let stored = try #require(try f.store.read(saved.details.id))
        #expect(stored.payment == nil && stored.paymentByOwner == true)
        #expect(stored.reminder == ExternalItem(externalID: "rem-1") && stored.toDo == "Pay Lichtwerke")
    }
}

struct DetailsEditorCardTests {
    let now = Date(timeIntervalSince1970: 1_795_000_000)

    @Test func readFolderAgainAsksOnlyFiledLettersWithoutAFullReadAgain() throws {
        let f = try DomFixture()
        let a = try f.document("Car", "A.pdf", state: .filed, text: "Made-up 2025 policy")
        let b = try f.document("Car", "B.pdf", state: .filed, text: "Made-up 2026 policy")
        var full = try f.document("Car", "C.pdf", state: .filed, text: "Made-up TÜV report")
        full.readAgain = Date(timeIntervalSince1970: 1_793_000_000)
        try f.store.write(full)
        let inbox = try f.document("Inbox", "D.pdf", text: "Made-up scan")
        let asked = Date(timeIntervalSince1970: 1_793_500_000)

        let count = try DetailsEditor(folder: f.folder).requestCardsReadAgain(for: [a.id, b.id, full.id, inbox.id], now: asked)
        #expect(count == 2)
        #expect(try f.store.read(a.id)?.readCardsAgain == asked)
        #expect(try f.store.read(b.id)?.readCardsAgain == asked)
        #expect(try f.store.read(full.id)?.readCardsAgain == nil)
        #expect(try f.store.read(inbox.id)?.readCardsAgain == nil, "An Inbox letter would hold its folder's reminders back")
        var unchanged = try #require(try f.store.read(a.id))
        unchanged.readCardsAgain = nil
        #expect(unchanged == a)
    }

    func asking(_ f: DomFixture, _ name: String, plate: String, cost: String, day: Int) throws -> DocumentDetails {
        var details = try f.document("Car", name, state: .filed, text: "Made-up policy \(name)")
        details.documentDate = Day(year: 2026, month: 11, day: day)
        details.cardQuestion = CardQuestion(
            kind: .car, title: "BMW 320d · \(plate)", slot: "insurance", identity: ["makeAndModel": "BMW 320d", "plate": plate],
            values: ["insurer": "Allianz", "costPerYear": cost]
        )
        try f.store.write(details)
        return details
    }

    @Test func addMakesTheCardAndFillsItFromEveryLetterInTheGroup() throws {
        let f = try DomFixture()
        let older = try asking(f, "A.pdf", plate: "B-CD 567", cost: "900.00 EUR", day: 1)
        let newer = try asking(f, "B.pdf", plate: "B CD567", cost: "950.00 EUR", day: 20)
        let group = try #require(older.cardQuestion?.group)
        #expect(newer.cardQuestion?.group == group)

        let id = try #require(try DetailsEditor(folder: f.folder).answerCardQuestion(group: group, letters: [older.id, newer.id], choice: .add, now: now))
        let card = try #require(CardStore(folder: f.folder).cards(inTopFolder: "Car").first { $0.id == id })
        #expect(card.title == "BMW 320d · B-CD 567")
        #expect(card.slot("insurance")?.field("costPerYear")?.text == "950.00 EUR")
        #expect(card.slot("insurance")?.sources?.history.count == 1)
        #expect(try f.store.read(older.id)?.cardQuestion == nil)
        #expect(try f.store.read(newer.id)?.cardQuestion == nil)
    }

    @Test func itsTheCardFillsThatCardAndNothingIsMade() throws {
        let f = try DomFixture()
        let golf = try CardStore(folder: f.folder).create(kind: .car, title: "VW Golf · K-AB 1234", inTopFolder: "Car")
        let letter = try asking(f, "A.pdf", plate: "B-CD 567", cost: "900.00 EUR", day: 1)

        let id = try DetailsEditor(folder: f.folder)
            .answerCardQuestion(group: try #require(letter.cardQuestion?.group), letters: [letter.id], choice: .card(golf.id), now: now)
        #expect(id == golf.id)
        let cards = CardStore(folder: f.folder).cards(inTopFolder: "Car")
        #expect(cards.count == 1)
        #expect(cards[0].slot("insurance")?.field("insurer")?.text == "Allianz")
        #expect(try f.store.read(letter.id)?.cardQuestion == nil)
    }

    @Test func anAnswerToAQuestionNoLetterAsksAnyMoreDoesNothing() throws {
        let f = try DomFixture()
        var letter = try asking(f, "A.pdf", plate: "B-CD 567", cost: "900.00 EUR", day: 1)
        let group = try #require(letter.cardQuestion?.group)
        letter.cardQuestion = nil
        try f.store.write(letter)
        #expect(try DetailsEditor(folder: f.folder).answerCardQuestion(group: group, letters: [letter.id], choice: .add, now: now) == nil)
        #expect(CardStore(folder: f.folder).cards().isEmpty)
    }
}
