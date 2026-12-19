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
        var unsigned = details
        unsigned.sender = nil
        var blank = DetailsEdit(unsigned)
        blank.subject = "November"
        blank.documentDate = nil
        #expect(DetailsEditor.previewName(blank, addedAt: details.addedAt) == "\(Day(date: details.addedAt)) · Unknown · Electricity bill · November.pdf")
    }

    @Test func editingTheSubjectRenamesTheFile() throws {
        let f = try DomFixture()
        let details = try f.document("Inbox", DomFixture.billName)
        let item = try #require(try f.library().inbox.first)
        var edit = DetailsEdit(details)
        edit.subject = "November"

        let saved = try DetailsEditor(folder: f.folder).save(edit, for: item)
        let renamed = "2026-10-28 · Lichtwerke · Electricity bill · November.pdf"
        #expect(saved.fileName == renamed)
        #expect(try f.names(in: "Inbox") == [renamed])
        let stored = try #require(try f.store.read(details.id))
        #expect(stored == saved)
    }

    @Test func editingOnlyTheToDoKeepsTheName() throws {
        let f = try DomFixture()
        try f.document("Inbox", "Power October.pdf")
        let item = try #require(try f.library().inbox.first)
        var edit = DetailsEdit(try #require(item.details))
        edit.toDo = "Pay Lichtwerke €84.20"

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
        var items: [ToDoItem] = []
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

    /// Every item given to an update, in order.
    var items: [ToDoItem] { state.withLock { $0.items } }

    func updateReminder(_ item: ToDoItem, now: Date) async throws -> ExternalItem? {
        let (access, failing) = state.withLock {
            $0.calls.append("updateReminder \(item.title) \(item.dueDate.map(String.init(describing:)) ?? "-")")
            $0.items.append(item)
            return ($0.access, $0.failing)
        }
        if failing { throw ToDoWriterError.noReminderAccount }
        return access ? ExternalItem(externalID: "rem-1") : nil
    }

    func updateEvent(_ item: ToDoItem) async throws -> ExternalItem? {
        state.withLock { $0.items.append(item) }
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
        let item = try Self.item(f, dueDate: Day(year: 2026, month: 11, day: 15))
        var edit = DetailsEdit(try #require(item.details))
        edit.toDo = "Pay Lichtwerke"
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

    @Test func clearingTheToDoRemovesOnlyTheReminderDomMade() async throws {
        let f = try DomFixture()
        let item = try Self.item(f, toDo: "Pay Lichtwerke", dueDate: Day(year: 2026, month: 11, day: 15), reminder: true)
        var edit = DetailsEdit(try #require(item.details))
        edit.toDo = nil
        let writer = FakeToDoWriter()

        let saved = try await DetailsEditor(folder: f.folder).save(edit, for: item, syncing: writer)
        #expect(writer.calls == ["removeReminder rem-1", "updateEvent Due: Electricity bill from Lichtwerke"])
        let stored = try #require(try f.store.read(saved.details.id))
        #expect(stored.reminder == nil)
    }

    @Test func removingThePayByDayRemovesOnlyTheEventDomMade() async throws {
        let f = try DomFixture()
        let item = try Self.item(f, toDo: "Pay Lichtwerke", dueDate: Day(year: 2026, month: 11, day: 15), reminder: true)
        let writer = FakeToDoWriter()

        let saved = try await DetailsEditor(folder: f.folder).correct(.dueDate(nil), for: item, syncing: writer)
        #expect(writer.calls == ["updateReminder Pay Lichtwerke -", "removeEvent evt-1"])
        let stored = try #require(try f.store.read(saved.details.id))
        #expect(stored.dueDate == nil && stored.calendarEvent == nil)
        #expect(CorrectionStore(folder: f.folder).read(stored.id).day(.dueDate) == .removed)
    }

    @Test func otherEditsTouchNothing() async throws {
        let f = try DomFixture()
        let item = try Self.item(f, toDo: "Pay Lichtwerke", dueDate: Day(year: 2026, month: 11, day: 15), reminder: true)
        var edit = DetailsEdit(try #require(item.details))
        edit.subject = "November"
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
        edit.toDo = "Pay Lichtwerke soon"
        _ = try await editor.save(edit, for: current, syncing: writer)
        #expect(writer.calls == ["updateEvent Pay Lichtwerke soon"])
        _ = try await editor.correct(.dueDate(Day(year: 2026, month: 11, day: 20)), for: try #require(try f.library().inbox.first), syncing: writer)
        #expect(writer.calls == ["updateEvent Pay Lichtwerke soon", "updateEvent Pay Lichtwerke soon"])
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
        _ = try await editor.correct(.dueDate(Day(year: 2026, month: 11, day: 20)), for: current, syncing: writer)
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

struct ForYouAnswerTests {
    /// 31 Oct 2026, before the made-up due date.
    let now = Date(timeIntervalSince1970: 1_793_481_243)

    func asking(_ f: DomFixture, toDo: String? = "Pay Lichtwerke", dueDate: Day? = Day(year: 2026, month: 11, day: 15)) throws -> DocumentID {
        var details = try #require(try DetailsEditorToDoSyncTests.item(f, toDo: toDo, dueDate: dueDate).details)
        details.forYou = .asking
        details.done = Done(renamed: true, tagged: true, reminder: true, event: true)
        try f.store.write(details)
        return details.id
    }

    @Test func itsForMeTurnsTheReminderAndEventOnAndUndoTakesThemBack() async throws {
        let f = try DomFixture()
        let id = try asking(f)
        let editor = DetailsEditor(folder: f.folder)
        let writer = FakeToDoWriter()

        let answered = try await editor.setForYou(.yes, for: id, syncing: writer, now: now)
        let undo = try #require(answered?.undo)
        #expect(answered?.toDoFailed == false)
        #expect(writer.calls == ["updateReminder Pay Lichtwerke 2026-11-15", "updateEvent Pay Lichtwerke"])
        let yes = try #require(try f.store.read(id))
        #expect(yes.forYou == .yes && yes.reminder != nil && yes.calendarEvent != nil)

        writer.calls = []
        #expect(try await editor.undoForYou(undo, syncing: writer))
        #expect(writer.calls == ["removeReminder rem-1", "removeEvent evt-1"])
        let back = try #require(try f.store.read(id))
        #expect(back.forYou == .asking && back.reminder == nil && back.calendarEvent == nil)
        #expect(back.reminderOff == nil && back.eventOff == nil, "Undo leaves the switches as they were")
    }

    @Test func nothingIsMadeWithoutAToDoOrDueDateOrWhenItHasPassed() async throws {
        let f = try DomFixture()
        let editor = DetailsEditor(folder: f.folder)
        let writer = FakeToDoWriter()

        let none = try asking(f, toDo: nil, dueDate: nil)
        _ = try await editor.setForYou(.yes, for: none, syncing: writer, now: now)
        #expect(writer.calls.isEmpty)
        #expect(try f.store.read(none)?.forYou == .yes)

        let g = try DomFixture()
        let past = try asking(g, dueDate: Day(year: 2026, month: 10, day: 1))
        _ = try await DetailsEditor(folder: g.folder).setForYou(.yes, for: past, syncing: writer, now: now)
        #expect(writer.calls.isEmpty)
        #expect(try g.store.read(past)?.reminder == nil)
    }

    @Test func notMineOnlyWritesTheAnswer() async throws {
        let f = try DomFixture()
        let id = try asking(f)
        let writer = FakeToDoWriter()
        _ = try await DetailsEditor(folder: f.folder).setForYou(.no, for: id, syncing: writer, now: now)
        #expect(writer.calls.isEmpty)
        let stored = try #require(try f.store.read(id))
        #expect(stored.forYou == .no && stored.reminder == nil)
    }

    @Test func undoAfterAnotherAnswerDoesNothing() async throws {
        let f = try DomFixture()
        let id = try asking(f)
        let editor = DetailsEditor(folder: f.folder)
        let writer = FakeToDoWriter()
        let undo = try #require(try await editor.setForYou(.yes, for: id, syncing: writer, now: now)?.undo)
        _ = try await editor.setForYou(.no, for: id, syncing: writer, now: now)

        writer.calls = []
        #expect(try await !editor.undoForYou(undo, syncing: writer))
        #expect(writer.calls.isEmpty)
        #expect(try f.store.read(id)?.forYou == .no)
    }

    @Test func withAccessOffTheAnswerIsSavedAndNothingIsMade() async throws {
        let f = try DomFixture()
        let id = try asking(f)
        let writer = FakeToDoWriter()
        writer.access = false
        let answered = try await DetailsEditor(folder: f.folder).setForYou(.yes, for: id, syncing: writer, now: now)
        #expect(answered?.undo.madeReminder == false && answered?.undo.madeEvent == false)
        #expect(try f.store.read(id)?.forYou == .yes)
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

struct DetailsEditorNumberTests {
    let now = Date(timeIntervalSince1970: 1_795_000_000)
    let today = Day(year: 2026, month: 12, day: 2)!

    func flat(_ f: DomFixture) throws -> Card {
        try CardStore(folder: f.folder).create(kind: .home, title: "Flat Lindenstraße", inTopFolder: "Apartment")
    }

    func asking(_ f: DomFixture, _ name: String, shown: String, day: Int = 9, folder: String = DomFolder.inboxName, linked: Card? = nil) throws -> DocumentDetails {
        var details = try f.document(folder, name, state: folder == DomFolder.inboxName ? .ready : .filed, text: "Made-up policy \(name)")
        details.sender = "Kestrel"
        details.documentDate = Day(year: 2026, month: 11, day: day)
        details.accountNumber = AccountNumber(shown: shown, field: "policyNumber", card: linked?.id, slot: linked == nil ? nil : "homeContents")
        try f.store.write(details)
        return details
    }

    func policy(_ f: DomFixture, _ card: Card) throws -> CardField? {
        try CardStore(folder: f.folder).read(card.path)?.slot("homeContents")?.field("policyNumber")
    }

    @Test func anAnswerFillsTheLineAndLinksEveryLetterWithThatNumber() throws {
        let f = try DomFixture()
        let card = try flat(f)
        let a = try asking(f, "A.pdf", shown: "40-112-993", day: 9)
        let b = try asking(f, "B.pdf", shown: "40 112 993", day: 20)
        let other = try asking(f, "C.pdf", shown: "55-666-777")
        let filed = try asking(f, "D.pdf", shown: "40-112-993", folder: "Car")

        let undo = try DetailsEditor(folder: f.folder).answerNumber(
            letters: [a.id, b.id, other.id, filed.id], number: "40112993", choice: .slot(card: card.id, slot: "homeContents"), now: now
        )
        #expect(undo != nil)
        #expect(try policy(f, card)?.text == "40 112 993", "The newest letter is the source")
        #expect(try policy(f, card)?.origin == .letter(CardLetter(details: b)))

        for id in [a.id, b.id] {
            let stored = try #require(try f.store.read(id))
            #expect(stored.accountNumber?.card == card.id && stored.accountNumber?.slot == "homeContents")
            #expect(stored.accountNumber?.field == "policyNumber" && stored.accountNumber?.guess == nil)
            #expect(stored.suggestedFolder == "Apartment/Insurance" && stored.suggestedByRule == nil)
            #expect(stored.labels == ["Home contents insurance", "Flat Lindenstraße", "Kestrel"])
        }
        #expect(try f.store.read(other.id)?.accountNumber?.card == nil, "Another number")
        #expect(try f.store.read(filed.id)?.accountNumber?.card == nil, "Not in Inbox")
    }

    @Test func aGuessAndARuleSuggestionAreReplaced() throws {
        let f = try DomFixture()
        let card = try flat(f)
        var letter = try asking(f, "A.pdf", shown: "40-112-993")
        letter.accountNumber?.guess = AccountNumber.Guess(card: card.id, slot: "liability")
        letter.suggestedByRule = "r1"
        letter.suggestedFolder = "Bank & Tax"
        try f.store.write(letter)

        try DetailsEditor(folder: f.folder).answerNumber(letters: [letter.id], number: "40112993", choice: .slot(card: card.id, slot: "homeContents"), now: now)
        let stored = try #require(try f.store.read(letter.id))
        #expect(stored.accountNumber?.guess == nil && stored.suggestedByRule == nil && stored.suggestedFolder == "Apartment/Insurance")
    }

    @Test func anOlderNumberOnTheLineGoesToHistory() throws {
        let f = try DomFixture()
        let card = try flat(f)
        try CardStore(folder: f.folder).update(card.id) {
            CardFiller.fill($0, with: CardReading(letter: CardSample.letter(1, 2025), slot: "homeContents", values: ["policyNumber": "11-222-333"]), now: now)
        }
        let letter = try asking(f, "A.pdf", shown: "40-112-993")

        try DetailsEditor(folder: f.folder).answerNumber(letters: [letter.id], number: "40112993", choice: .slot(card: card.id, slot: "homeContents"), now: now)
        #expect(try policy(f, card)?.text == "40-112-993")
        let stored = try #require(try CardStore(folder: f.folder).read(card.path))
        #expect(stored.slot("homeContents")?.sources?.history.first?.fields["policyNumber"] == "11-222-333")
        let numbers = CardNumbers(cards: [stored], letters: [])
        #expect(numbers.isKnown("11222333") && numbers.isKnown("40112993"))
    }

    @Test func aNumberTheOwnerTypedStaysAndTheLettersNumberGoesToLetterSays() throws {
        let f = try DomFixture()
        let card = try flat(f)
        try CardEditor(folder: f.folder).setValues(["policyNumber": "77-000-111"], slot: "homeContents", of: card.id, today: today, now: now)
        let letter = try asking(f, "A.pdf", shown: "40-112-993")

        try DetailsEditor(folder: f.folder).answerNumber(letters: [letter.id], number: "40112993", choice: .slot(card: card.id, slot: "homeContents"), now: now)
        #expect(try policy(f, card)?.text == "77-000-111")
        #expect(try policy(f, card)?.origin == .owner)
        let stored = try #require(try CardStore(folder: f.folder).read(card.path))
        #expect(stored.slot("homeContents")?.sources?.letterSays["policyNumber"]?.value == "40-112-993")
        #expect(CardNumbers(cards: [stored], letters: []).isKnown("40112993"), "Letter says still counts as known")
        #expect(try f.store.read(letter.id)?.accountNumber?.card == card.id)
    }

    @Test func noneOfTheseIgnoresTheNumberAndTouchesNoCard() throws {
        let f = try DomFixture()
        let card = try flat(f)
        let before = try #require(try CardStore(folder: f.folder).read(card.path))
        let a = try asking(f, "A.pdf", shown: "40-112-993")
        let b = try asking(f, "B.pdf", shown: "40 112 993")

        let undo = try #require(try DetailsEditor(folder: f.folder).answerNumber(letters: [a.id, b.id], number: "40112993", choice: .none, now: now))
        for id in [a.id, b.id] {
            let stored = try #require(try f.store.read(id))
            #expect(stored.accountNumber?.ignored == true && stored.accountNumber?.card == nil)
            #expect(stored.suggestedFolder == "Apartment")
        }
        #expect(try CardStore(folder: f.folder).read(card.path)?.file.text == before.file.text)
        #expect(CardNumbers(cards: [], letters: [try #require(try f.store.read(a.id))]).isIgnored("40112993"))

        #expect(try DetailsEditor(folder: f.folder).undoNumberAnswer(undo, now: now))
        #expect(try f.store.read(a.id) == a && f.store.read(b.id) == b)
    }

    @Test func undoPutsTheCardAndTheLettersBack() throws {
        let f = try DomFixture()
        let card = try flat(f)
        let before = try #require(try CardStore(folder: f.folder).read(card.path))
        let letter = try asking(f, "A.pdf", shown: "40-112-993")
        let editor = DetailsEditor(folder: f.folder)

        let undo = try #require(try editor.answerNumber(letters: [letter.id], number: "40112993", choice: .slot(card: card.id, slot: "homeContents"), now: now))
        #expect(try editor.undoNumberAnswer(undo, now: now))
        #expect(try CardStore(folder: f.folder).read(card.path)?.file.text == before.file.text)
        #expect(try f.store.read(letter.id) == letter)
    }

    @Test func undoIsRefusedWhereSomethingChangedSince() throws {
        let f = try DomFixture()
        let card = try flat(f)
        let a = try asking(f, "A.pdf", shown: "40-112-993", day: 9)
        let b = try asking(f, "B.pdf", shown: "40-112-993", day: 20)
        let editor = DetailsEditor(folder: f.folder)

        let undo = try #require(try editor.answerNumber(letters: [a.id, b.id], number: "40112993", choice: .slot(card: card.id, slot: "homeContents"), now: now))
        try CardEditor(folder: f.folder).setValues(["insurer": "Kestrel"], slot: "homeContents", of: card.id, today: today, now: now)
        var changed = try #require(try f.store.read(b.id))
        changed.labels = ["Mine"]
        try f.store.write(changed)

        #expect(try editor.undoNumberAnswer(undo, now: now) == false)
        #expect(try policy(f, card)?.text == "40-112-993", "The card changed since: left alone")
        #expect(try f.store.read(a.id) == a, "The untouched letter goes back")
        #expect(try f.store.read(b.id)?.labels == ["Mine"], "The changed letter stays")
        #expect(try f.store.read(b.id)?.accountNumber?.card == card.id)
    }

    @Test func aMissingCardOrSectionChangesNothing() throws {
        let f = try DomFixture()
        let card = try flat(f)
        let letter = try asking(f, "A.pdf", shown: "40-112-993")
        let editor = DetailsEditor(folder: f.folder)

        #expect(try editor.answerNumber(letters: [letter.id], number: "40112993", choice: .slot(card: CardID(hex: "00000000000000aa")!, slot: "homeContents"), now: now) == nil)
        #expect(try editor.answerNumber(letters: [letter.id], number: "40112993", choice: .slot(card: card.id, slot: "tax"), now: now) == nil)
        #expect(try editor.answerNumber(letters: [letter.id], number: "99999999", choice: .none, now: now) == nil)
        #expect(try f.store.read(letter.id) == letter)
    }
}

struct AppointmentEditTests {
    /// 31 Oct 2026, before the made-up appointment.
    let now = Date(timeIntervalSince1970: 1_793_481_243)
    static let window = Appointment(start: TimeOfDay(hour: 8, minute: 0)!, end: TimeOfDay(hour: 12, minute: 0)!)!
    static let day = Day(year: 2026, month: 11, day: 18)!

    func appointment(_ f: DomFixture, toDo: String? = nil) throws -> LibraryItem {
        var details = try #require(try DetailsEditorToDoSyncTests.item(f, toDo: toDo, dueDate: Self.day, reminder: true).details)
        details.subject = "Chimney sweep visit"
        details.appointment = Self.window
        try f.store.write(details)
        return try #require(try f.library().inbox.first)
    }

    @Test func editingTheDueDateClearsTheAppointmentAndTheEventTurnsAllDay() async throws {
        let f = try DomFixture()
        let item = try appointment(f, toDo: "Let the chimney sweep in")
        let writer = FakeToDoWriter()

        let saved = try await DetailsEditor(folder: f.folder).correct(.dueDate(Day(year: 2026, month: 11, day: 19)), for: item, syncing: writer, now: now)
        #expect(saved.details.appointment == nil)
        #expect(try f.store.read(saved.details.id)?.appointment == nil)
        #expect(writer.calls == ["updateReminder Let the chimney sweep in 2026-11-19", "updateEvent Let the chimney sweep in"])
        #expect(writer.items.allSatisfy { $0.appointment == nil })
    }

    @Test func editingTheToDoKeepsTheAppointment() async throws {
        let f = try DomFixture()
        let item = try appointment(f, toDo: "Let the chimney sweep in")
        var edit = DetailsEdit(try #require(item.details))
        edit.toDo = "Let the sweep in"
        let writer = FakeToDoWriter()

        let saved = try await DetailsEditor(folder: f.folder).save(edit, for: item, syncing: writer, now: now)
        #expect(saved.details.appointment == Self.window)
        #expect(writer.items.map(\.appointment) == [Self.window, Self.window])
    }

    @Test func theSwitchesMakeTheAppointmentsReminderAndTimedEventWithoutAToDo() async throws {
        let f = try DomFixture()
        let id = try #require(try appointment(f).details?.id)
        let editor = DetailsEditor(folder: f.folder)
        let writer = FakeToDoWriter()

        _ = try await editor.setReminder(true, for: id, syncing: writer, now: now)
        _ = try await editor.setEvent(true, for: id, syncing: writer, now: now)
        #expect(writer.calls == ["updateReminder Chimney sweep visit Wed 8:00–12:00 2026-11-18", "updateEvent Due: Electricity bill from Lichtwerke"])
        #expect(writer.items.map(\.appointment) == [Self.window, Self.window])
    }

    @Test func itsForMeMakesTheAppointmentsToDosThroughTheSameBuilders() async throws {
        let f = try DomFixture()
        var details = try #require(try appointment(f).details)
        details.forYou = .asking
        details.reminder = nil
        details.calendarEvent = nil
        try f.store.write(details)
        let writer = FakeToDoWriter()

        let answered = try await DetailsEditor(folder: f.folder).setForYou(.yes, for: details.id, syncing: writer, now: now)
        #expect(answered?.undo.madeReminder == true && answered?.undo.madeEvent == true)
        #expect(writer.items.map(\.appointment) == [Self.window, Self.window])
    }

    @Test func afterTheStartTheSwitchMakesNoReminder() async throws {
        let f = try DomFixture()
        let id = try #require(try appointment(f).details?.id)
        let writer = FakeToDoWriter()
        let started = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 18, hour: 9)))

        _ = try await DetailsEditor(folder: f.folder).setReminder(true, for: id, syncing: writer, now: started)
        #expect(writer.calls.isEmpty)
    }

    @Test func editingTheToDoAfterTheAppointmentKeepsItsReminderAndEvent() async throws {
        let f = try DomFixture()
        let item = try appointment(f, toDo: "Let the chimney sweep in")
        var edit = DetailsEdit(try #require(item.details))
        edit.toDo = "Let the sweep in"
        let writer = FakeToDoWriter()
        let ended = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 18, hour: 14)))

        let saved = try await DetailsEditor(folder: f.folder).save(edit, for: item, syncing: writer, now: ended)
        #expect(writer.calls.isEmpty)
        #expect(saved.details.reminder == ExternalItem(externalID: "rem-1"))
        #expect(saved.details.calendarEvent == ExternalItem(externalID: "evt-1"))
    }
}

struct FieldCorrectionTests {
    /// 31 Oct 2026, before the made-up days.
    let now = Date(timeIntervalSince1970: 1_793_481_243)
    static let window = Appointment(start: TimeOfDay(hour: 8, minute: 0)!, end: TimeOfDay(hour: 12, minute: 0)!)!
    static let day = Day(year: 2026, month: 11, day: 18)!

    func item(_ f: DomFixture, toDo: String? = "Pay Lichtwerke €84.20", dueDate: Day? = day, amount: Amount? = nil) throws -> LibraryItem {
        var details = try f.document("Inbox", DomFixture.billName)
        details.toDo = toDo
        details.dueDate = dueDate
        details.amount = amount
        details.payment = .toPay
        details.reminder = ExternalItem(externalID: "rem-1")
        details.calendarEvent = ExternalItem(externalID: "evt-1")
        try f.store.write(details)
        return try #require(try f.library().inbox.first)
    }

    @Test func aCorrectedAppointmentMovesDomsEventToTheNewTimes() async throws {
        let f = try DomFixture()
        let writer = FakeToDoWriter()

        let saved = try await DetailsEditor(folder: f.folder).correct(.appointment(Self.window), for: try item(f), syncing: writer, now: now)
        #expect(saved.details.appointment == Self.window)
        #expect(try f.store.read(saved.details.id)?.appointment == Self.window)
        #expect(writer.items.map(\.appointment) == [Self.window, Self.window])
        #expect(writer.calls.last == "updateEvent Pay Lichtwerke €84.20")
    }

    @Test func clearingTheAppointmentFallsBackToAnAllDayEvent() async throws {
        let f = try DomFixture()
        let editor = DetailsEditor(folder: f.folder)
        let first = try await editor.correct(.appointment(Self.window), for: try item(f), syncing: FakeToDoWriter(), now: now)
        let writer = FakeToDoWriter()

        let saved = try await editor.correct(.appointment(nil), for: try #require(try f.library().inbox.first), syncing: writer, now: now.addingTimeInterval(60))
        #expect(first.details.appointment != nil)
        #expect(saved.details.appointment == nil)
        #expect(writer.items.map(\.appointment) == [nil, nil])
    }

    @Test func aCorrectedFromRenamesTheFile() async throws {
        let f = try DomFixture()
        let saved = try await DetailsEditor(folder: f.folder).correct(.sender("Stadtwerke"), for: try item(f), syncing: FakeToDoWriter(), now: now)
        let renamed = "2026-10-28 · Stadtwerke · Electricity bill · October.pdf"
        #expect(saved.details.fileName == renamed)
        #expect(try f.names(in: "Inbox") == [renamed])
        #expect(CorrectionStore(folder: f.folder).read(saved.details.id).text(.sender) == .value("Stadtwerke"))
    }

    @Test func aCorrectedAmountWritesTheToDoAgainAndMovesNothingElse() async throws {
        let f = try DomFixture()
        let writer = FakeToDoWriter()
        let saved = try await DetailsEditor(folder: f.folder).correct(.amount(Amount(minor: 4915, currency: "EUR")), for: try item(f), syncing: writer, now: now)
        #expect(saved.details.toDo == "Pay Lichtwerke €49.15")
        #expect(saved.details.amount == Amount(minor: 4915, currency: "EUR"))
        #expect(writer.calls == ["updateReminder Pay Lichtwerke €49.15 2026-11-18", "updateEvent Pay Lichtwerke €49.15"])
    }

    @Test func anIBANWithABadChecksumIsRefusedAndNothingIsWritten() async throws {
        let f = try DomFixture()
        let item = try item(f)
        let writer = FakeToDoWriter()

        await #expect(throws: FieldCorrection.Invalid.iban) {
            _ = try await DetailsEditor(folder: f.folder).correct(.iban("DE89 3704 0044 0532 0130 01"), for: item, syncing: writer, now: now)
        }
        #expect(CorrectionStore(folder: f.folder).find(item.details!.id) == .none)
        #expect(try f.store.read(item.details!.id)?.paymentDetails == nil)
    }

    @Test func anIBANIsStoredWithoutSpacesInCapitals() async throws {
        let f = try DomFixture()
        let saved = try await DetailsEditor(folder: f.folder).correct(.iban(" de89 3704 0044 0532 0130 00 "), for: try item(f), syncing: FakeToDoWriter(), now: now)
        #expect(saved.details.paymentDetails?.iban == "DE89370400440532013000")
        #expect(try f.store.read(saved.details.id)?.paymentDetails?.iban == "DE89370400440532013000")
    }

    @Test func recipientAndReferenceAreCorrectable() async throws {
        let f = try DomFixture()
        let editor = DetailsEditor(folder: f.folder)
        _ = try await editor.correct(.recipient("Lichtwerke GmbH"), for: try item(f), syncing: FakeToDoWriter(), now: now)
        let saved = try await editor.correct(.reference("Rechnung 4711"), for: try #require(try f.library().inbox.first), syncing: FakeToDoWriter(), now: now.addingTimeInterval(1))
        #expect(saved.details.paymentDetails?.recipient == "Lichtwerke GmbH")
        #expect(saved.details.paymentDetails?.reference == "Rechnung 4711")
    }

    @Test func aCorrectedObjectByMovesTheReminderOfADecisionLetter() async throws {
        let f = try DomFixture()
        var details = try f.document("Inbox", DomFixture.billName)
        details.dueDate = Self.day
        details.objectBy = Self.day
        details.toDo = LetterObjection.toDo
        details.reminder = ExternalItem(externalID: "rem-1")
        try f.store.write(details)
        let writer = FakeToDoWriter()
        let moved = Day(year: 2026, month: 11, day: 25)!

        let saved = try await DetailsEditor(folder: f.folder).correct(.objectBy(moved), for: try #require(try f.library().inbox.first), syncing: writer, now: now)
        #expect(saved.details.objectBy == moved)
        #expect(saved.details.dueDate == moved)
        #expect(writer.calls.first == "updateReminder \(LetterObjection.toDo) 2026-11-25")
    }

    @Test func aBillsReminderStaysWhenOnlyTheObjectByDayChanges() async throws {
        let f = try DomFixture()
        let writer = FakeToDoWriter()
        let saved = try await DetailsEditor(folder: f.folder).correct(.objectBy(Day(year: 2026, month: 12, day: 30)), for: try item(f), syncing: writer, now: now)
        #expect(saved.details.objectBy == Day(year: 2026, month: 12, day: 30))
        #expect(saved.details.dueDate == Self.day)
        #expect(writer.calls.isEmpty)
    }

    // MARK: Sort this folder through a Mac reader

    @Test func sortAsksOnlyFiledLettersWithNoRequestWaitingAndWithdrawsOnlyItsOwn() throws {
        let f = try DomFixture()
        try f.makeFolder("Car")
        let filed = try f.document("Car", "A.pdf", state: .filed, text: "Made-up letter A")
        var waiting = try f.document("Car", "B.pdf", state: .filed, text: "Made-up letter B")
        let earlier = Date(timeIntervalSince1970: 1_793_000_000)
        waiting.readAgain = earlier
        try f.store.write(waiting)
        let inbox = try f.document("Inbox", "C.pdf", text: "Made-up letter C")
        let editor = DetailsEditor(folder: f.folder)
        let asked = Date(timeIntervalSince1970: 1_793_100_000)

        #expect(try editor.requestReadAgain(for: [filed.id, waiting.id, inbox.id], now: asked) == [filed.id])
        #expect(try f.store.read(filed.id)?.readAgain == asked)
        #expect(try f.store.read(inbox.id)?.readAgain == nil)

        try editor.withdrawReadAgain(for: [filed.id, waiting.id], asked: asked)
        #expect(try f.store.read(filed.id)?.readAgain == nil)
        #expect(try f.store.read(waiting.id)?.readAgain == earlier, "The owner's own request stays")
    }
}
