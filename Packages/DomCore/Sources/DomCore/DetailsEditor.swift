import Foundation

/// The details the owner can change in Edit: type, subject, date and to-do. Text is trimmed; empty means not set.
/// From, amount and the days are corrected one at a time (`DetailsEditor.correct`). The sender is carried only to
/// show the file's name while editing.
public struct DetailsEdit: Equatable, Sendable {
    public let sender: String?
    public var type: String?
    public var subject: String?
    public var documentDate: Day?
    public var toDo: String?

    public init(_ details: DocumentDetails) {
        sender = details.sender
        type = details.type
        subject = details.subject
        documentDate = details.documentDate
        toDo = details.toDo
    }

    func applied(to details: DocumentDetails) -> DocumentDetails {
        var details = details
        details.type = Self.clean(type)
        details.subject = Self.clean(subject)
        details.documentDate = documentDate
        details.toDo = Self.clean(toDo)
        return details
    }

    static func clean(_ text: String?) -> String? {
        let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }
}

/// Applies the owner's edits to a document's details; a change to date, sender, type or subject renames the file.
public struct DetailsEditor {
    public let folder: DomFolder
    private let store: DetailsStore

    public init(folder: DomFolder) {
        self.folder = folder
        store = DetailsStore(folder: folder)
    }

    /// The name the file gets with these details, shown live while editing.
    public static func previewName(_ edit: DetailsEdit, addedAt: Date) -> String {
        FileNamer.name(
            date: edit.documentDate ?? Day(date: addedAt),
            sender: DetailsEdit.clean(edit.sender) ?? "",
            type: DetailsEdit.clean(edit.type) ?? "",
            subject: DetailsEdit.clean(edit.subject)
        )
    }

    /// The saved details, and whether the reminder or event could not be brought in line (the edit itself is saved).
    public struct Saved: Equatable, Sendable {
        public var details: DocumentDetails
        public var toDoFailed: Bool
    }

    /// `save`, then, when the to-do or due date changed, updates or removes the reminder and event Dom made.
    /// A cleared field removes only Dom's own item; with access off nothing changes and the IDs stay.
    public func save(
        _ edit: DetailsEdit, for item: LibraryItem, syncing writer: some ToDoSyncing, now: Date = .now
    ) async throws -> Saved {
        let (previous, saved) = try write(edit, for: item, now: now)
        return try await syncToDos(from: previous, to: saved, syncing: writer, now: now)
    }

    /// When the to-do, due date or appointment changed, updates or removes the reminder and event Dom made.
    private func syncToDos(
        from previous: DocumentDetails, to saved: DocumentDetails, syncing writer: some ToDoSyncing, now: Date
    ) async throws -> Saved {
        guard previous.toDo != saved.toDo || previous.dueDate != saved.dueDate || previous.appointment != saved.appointment
        else { return Saved(details: saved, toDoFailed: false) }

        var updated = saved
        var failed = false
        // A switch the owner turned off stays off: its item was removed already. An appointment that has begun or ended
        // keeps the items already made; only a cleared to-do or due date removes them.
        if saved.reminderOff != true { do {
            if let reminder = ToDoItem.reminder(for: saved, fileName: saved.fileName, now: now) {
                if let external = try await writer.updateReminder(reminder, now: now) {
                    updated.reminder = external
                    updated.done.reminder = true
                }
            } else if saved.appointment == nil || saved.dueDate == nil, previous.reminder != nil || previous.toDo != nil,
                      try await writer.removeReminder(Self.old(previous, existing: previous.reminder, fileName: saved.fileName)) {
                updated.reminder = nil
            }
        } catch {
            failed = true
        } }
        if saved.eventOff != true { do {
            if let event = ToDoItem.event(for: saved, fileName: saved.fileName, now: now) {
                if let external = try await writer.updateEvent(event) {
                    updated.calendarEvent = external
                    updated.done.event = true
                }
            } else if saved.dueDate == nil, previous.calendarEvent != nil || previous.dueDate != nil,
                      try await writer.removeEvent(Self.old(previous, existing: previous.calendarEvent, fileName: saved.fileName)) {
                updated.calendarEvent = nil
            }
        } catch {
            failed = true
        } }

        if updated.reminder != saved.reminder || updated.calendarEvent != saved.calendarEvent || updated.done != saved.done,
           var stored = try store.read(saved.id) {
            stored.reminder = updated.reminder
            stored.calendarEvent = updated.calendarEvent
            stored.done = updated.done
            try store.write(stored)
        }
        return Saved(details: updated, toDoFailed: failed)
    }

    /// Turns Dom's reminder on (found or made, with the current to-do) or off (removes only Dom's own and
    /// remembers the choice, so a later edit doesn't bring it back). `nil` when Reminders access is off: nothing changed.
    public func setReminder(_ on: Bool, for id: DocumentID, syncing writer: some ToDoSyncing, now: Date = .now) async throws -> DocumentDetails? {
        guard let details = try store.read(id) else { return nil }
        var external: ExternalItem?
        if on {
            guard let item = ToDoItem.reminder(for: details, fileName: details.fileName, now: now) else { return details }
            guard let made = try await writer.updateReminder(item, now: now) else { return nil }
            external = made
        } else {
            guard try await writer.removeReminder(Self.old(details, existing: details.reminder, fileName: details.fileName)) else { return nil }
        }
        return try update(id) {
            $0.reminder = external
            $0.reminderOff = on ? nil : true
            // Settled either way, so Dom Sorter doesn't make it again later.
            $0.done.reminder = true
        }
    }

    /// The owner sets the payment mark (`nil`: no payment). The mark is saved first and remembered as the owner's.
    /// To pay with no to-do writes "Pay <sender> <amount>" through the normal edit path; To pay with Dom's reminder
    /// turned off turns it on. Paid turns Dom's reminder off. A due date already past gets no reminder. With
    /// Reminders access off the mark stays and the reminder is left as it was. The calendar event never changes.
    public func setPayment(
        _ mark: PaymentMark?, for item: LibraryItem, syncing writer: some ToDoSyncing, now: Date = .now
    ) async throws -> Saved {
        guard let original = item.details, original.state != .reading else { throw FilerError.notADomDocument }
        var details = try store.read(original.id) ?? original
        details.payment = mark
        details.paymentByOwner = true
        try store.write(details)

        let isPastDue = details.dueDate.map { $0 < Day(date: now) } ?? false
        var failed = false
        switch mark {
        case .toPay:
            if details.toDo == nil {
                var edit = DetailsEdit(details)
                edit.toDo = PaymentMark.toDo(sender: details.sender, amount: details.amount)
                let current = LibraryItem(
                    url: item.url, folder: item.folder, fileName: item.fileName, isPlaceholder: item.isPlaceholder, details: details
                )
                if isPastDue {
                    details = try save(edit, for: current, now: now)
                } else {
                    let saved = try await save(edit, for: current, syncing: writer, now: now)
                    details = saved.details
                    failed = saved.toDoFailed
                }
            }
            if details.reminderOff == true, !isPastDue {
                do {
                    details = try await setReminder(true, for: details.id, syncing: writer, now: now) ?? details
                } catch {
                    failed = true
                }
            }
        case .paid where details.reminder != nil:
            do {
                details = try await setReminder(false, for: details.id, syncing: writer, now: now) ?? details
            } catch {
                failed = true
            }
        case .paid, nil:
            break
        }
        return Saved(details: details, toDoFailed: failed)
    }

    /// The same as `setReminder` for the calendar event on the due date. `nil` when Calendar access is off.
    public func setEvent(_ on: Bool, for id: DocumentID, syncing writer: some ToDoSyncing, now: Date = .now) async throws -> DocumentDetails? {
        guard let details = try store.read(id) else { return nil }
        var external: ExternalItem?
        if on {
            guard let item = ToDoItem.event(for: details, fileName: details.fileName, now: now) else { return details }
            guard let made = try await writer.updateEvent(item) else { return nil }
            external = made
        } else {
            guard try await writer.removeEvent(Self.old(details, existing: details.calendarEvent, fileName: details.fileName)) else { return nil }
        }
        return try update(id) {
            $0.calendarEvent = external
            $0.eventOff = on ? nil : true
            $0.done.event = true
        }
    }

    /// The owner's answer to "Not for you?", saved first. It's for me turns Dom's reminder and event on, as the switches
    /// do (none without a to-do or due date, after the due date, or once switched off). `nil` when the letter is gone.
    public func setForYou(
        _ answer: ForYou, for id: DocumentID, syncing writer: some ToDoSyncing, now: Date = .now
    ) async throws -> (undo: ForYouUndo, toDoFailed: Bool)? {
        guard let before = try store.read(id), let saved = try update(id, { $0.forYou = answer }) else { return nil }
        var undo = ForYouUndo(id: id, before: before.forYou, madeReminder: false, madeEvent: false)
        let isPastDue = saved.dueDate.map { $0 < Day(date: now) } ?? false
        guard answer == .yes, !isPastDue else { return (undo, false) }
        var failed = false
        if saved.reminder == nil, saved.reminderOff != true, ToDoItem.reminder(for: saved, fileName: saved.fileName, now: now) != nil {
            do {
                undo.madeReminder = try await setReminder(true, for: id, syncing: writer, now: now)?.reminder != nil
            } catch {
                failed = true
            }
        }
        if saved.calendarEvent == nil, saved.eventOff != true, ToDoItem.event(for: saved, fileName: saved.fileName, now: now) != nil {
            do {
                undo.madeEvent = try await setEvent(true, for: id, syncing: writer, now: now)?.calendarEvent != nil
            } catch {
                failed = true
            }
        }
        return (undo, failed)
    }

    /// Puts the answer back and removes what It's for me made, while the answer still stands. Whether it did.
    public func undoForYou(_ undo: ForYouUndo, syncing writer: some ToDoSyncing) async throws -> Bool {
        guard let current = try store.read(undo.id), current.forYou == .yes else { return false }
        if undo.madeReminder { _ = try await setReminder(false, for: undo.id, syncing: writer) }
        if undo.madeEvent { _ = try await setEvent(false, for: undo.id, syncing: writer) }
        _ = try update(undo.id) {
            $0.forYou = undo.before
            if undo.madeReminder { $0.reminderOff = nil }
            if undo.madeEvent { $0.eventOff = nil }
        }
        return true
    }

    /// Re-reads the details just before writing, so fields other writers changed meanwhile are kept.
    private func update(_ id: DocumentID, _ change: (inout DocumentDetails) -> Void) throws -> DocumentDetails? {
        guard var details = try store.read(id) else { return nil }
        change(&details)
        try store.write(details)
        return details
    }

    /// The reminder or event as it was before the edit, to find and remove it.
    private static func old(_ details: DocumentDetails, existing: ExternalItem?, fileName: String) -> ToDoItem {
        ToDoItem(
            id: details.id, title: details.toDo ?? "", dueDate: details.dueDate, fileName: fileName,
            existing: existing
        )
    }

    /// Writes only the editable fields onto the current details, renaming the file when its name parts changed.
    public func save(_ edit: DetailsEdit, for item: LibraryItem, now: Date = .now) throws -> DocumentDetails {
        try write(edit, for: item, now: now).saved
    }

    private func write(_ edit: DetailsEdit, for item: LibraryItem, now: Date) throws -> (previous: DocumentDetails, saved: DocumentDetails) {
        guard let original = item.details, original.state != .reading else { throw FilerError.notADomDocument }
        let current = try store.read(original.id) ?? original
        return (current, try persist(edit.applied(to: current), replacing: current, item: item))
    }

    /// Writes the details, renaming the file when its name parts changed.
    private func persist(_ details: DocumentDetails, replacing current: DocumentDetails, item: LibraryItem) throws -> DocumentDetails {
        var updated = details
        try store.write(updated)
        let newName = Self.previewName(DetailsEdit(updated), addedAt: current.addedAt)
        if newName != Self.previewName(DetailsEdit(current), addedAt: current.addedAt), newName != item.fileName {
            let item = LibraryItem(
                url: item.url, folder: item.folder, fileName: item.fileName, isPlaceholder: item.isPlaceholder, details: updated
            )
            updated.fileName = try Filer(folder: folder).rename(item, to: newName)
            updated.folder = item.folder
        }
        return updated
    }

    /// The owner corrects one field of a read letter: kept in `.dom/corrections/<id>.json` (so Read again and another
    /// AI never undo it) and written to the details at once, so search, Upcoming and the GiroCode follow. A changed
    /// From renames the file as Edit does; a changed pay-by day, due day, object-by day or appointment moves Dom's own
    /// reminder and event (only when that is what they are for). An IBAN that fails its checksum is refused.
    public func correct(
        _ change: FieldCorrection, for item: LibraryItem, syncing writer: some ToDoSyncing, now: Date = .now
    ) async throws -> Saved {
        guard let original = item.details, original.state != .reading else { throw FilerError.notADomDocument }
        let value = try change.stored()
        let corrections = CorrectionStore(folder: folder)
        try corrections.set(change.name, to: value, for: original.id, at: now)
        let current = try store.read(original.id) ?? original
        let corrected = corrections.read(original.id).applied(to: current, today: Day(date: now))
        let saved = try persist(corrected, replacing: current, item: item)
        return try await syncToDos(from: current, to: saved, syncing: writer, now: now)
    }

    /// Removes one label (labels come only from Dom Sorter; the owner can remove them). Saved at once.
    /// On the Mac its Finder tag goes too, when Dom wrote it; on the iPhone Dom Sorter does that later.
    @discardableResult
    public func removeLabel(_ label: String, from item: LibraryItem) throws -> DocumentDetails? {
        guard let id = item.details?.id else { return nil }
        return try update(id) { details in
            let labels = (details.labels ?? []).filter { $0.caseInsensitiveCompare(label) != .orderedSame }
            details.labels = labels.isEmpty ? nil : labels
            #if os(macOS)
            if !item.isPlaceholder, let written = try? LabelTags.mirror(details, at: item.url) {
                details.labelTags = written.isEmpty ? nil : written
            }
            #endif
        }
    }

    /// Asks Dom Sorter to read the letter again; it picks the request up on its next pass.
    public func requestReadAgain(for id: DocumentID, now: Date = .now) throws {
        _ = try update(id) {
            $0.readAgain = now
            $0.readAgainFailed = nil
        }
    }

    /// Sort this folder through a Mac reader: asks it to read these filed letters again, all at `now`. A letter with a
    /// request already waiting is left out. Returns the letters asked.
    public func requestReadAgain(for ids: [DocumentID], now: Date) throws -> [DocumentID] {
        var asked: [DocumentID] = []
        for id in ids {
            guard var details = try store.read(id), details.state == .filed, details.readAgain == nil else { continue }
            details.readAgain = now
            details.readAgainFailed = nil
            try store.write(details)
            asked.append(id)
        }
        return asked
    }

    /// Sort this folder stopped: takes back its requests the reader hasn't answered yet (still the one made at `asked`).
    public func withdrawReadAgain(for ids: [DocumentID], asked: Date) throws {
        for id in ids {
            guard var details = try store.read(id), details.readAgain == asked else { continue }
            details.readAgain = nil
            try store.write(details)
        }
    }

    /// Read folder again: asks the reader to read these letters for cards again. Only filed letters: one in Inbox
    /// carrying the request would hold its folder's card reminders back for good. A letter with a full Read again
    /// waiting is left out; that read asks for its cards too. Returns how many were asked.
    @discardableResult
    public func requestCardsReadAgain(for ids: [DocumentID], now: Date = .now) throws -> Int {
        var asked = 0
        for id in ids {
            guard var details = try store.read(id), CardsWaiting.isFiled(details) else { continue }
            details.readCardsAgain = now
            try store.write(details)
            asked += 1
        }
        return asked
    }

    /// The owner's answer to "New car: …?": Add makes the card in the letters' top folder, It's the … picks one.
    /// Each letter still asking this question then fills that card with what it read (the card read again right
    /// before each write) and its question is cleared. Returns the card, or `nil` when no letter asks any more.
    @discardableResult
    public func answerCardQuestion(group: String, letters: [DocumentID], choice: CardChoice, now: Date = .now) throws -> CardID? {
        let cards = CardStore(folder: folder)
        let waiting = try letters.compactMap { try store.read($0) }.filter { $0.cardQuestion?.group == group }
        guard let first = waiting.first, let question = first.cardQuestion, let top = FolderPath(path: first.folder)?.top
        else { return nil }
        let id = switch choice {
        case .add: try cards.create(kind: question.kind, title: question.title, inTopFolder: top).id
        case .card(let picked): picked
        }
        for details in waiting {
            guard let asked = details.cardQuestion,
                  try cards.update(id, { CardFiller.fill($0, with: asked.reading(for: CardLetter(details: details)), now: now) }) != nil
            else { return nil }
            _ = try update(details.id) { if $0.cardQuestion == asked { $0.cardQuestion = nil } }
        }
        return id
    }

    /// The owner's answer to "New policy 40-112-993: what is it?": a section on a card, or none of them.
    /// A section writes the number into its number line through `CardStore.update` and `CardFiller.fill`, with the
    /// newest of the letters as source (so a value the owner typed stays his and the number goes to "Letter says").
    /// Every open Inbox letter with this number (of `letters`) is then linked: card and slot set, guess cleared,
    /// suggestion and labels from `NumberPlacement`, no rule behind the suggestion. None of these sets `ignored`
    /// on them, so the number is never asked about again. Returns what Undo needs, or `nil` when nothing changed.
    @discardableResult
    public func answerNumber(letters ids: [DocumentID], number: String, choice: NumberChoice, now: Date = .now) throws -> NumberAnswerUndo? {
        let waiting = try ids.compactMap { try store.read($0) }.filter {
            $0.folder == DomFolder.inboxName && $0.accountNumber?.normalised == number && $0.accountNumber?.isOpen == true
        }
        guard let source = waiting.max(by: { CardLetter(details: $0) < CardLetter(details: $1) }) else { return nil }

        var edit: CardEditor.Edit?
        var letters: [NumberAnswerUndo.Letter] = []
        func apply(_ id: DocumentID, _ change: (inout DocumentDetails) -> Void) throws {
            var before: NumberAnswerUndo.Fields?
            guard let after = try update(id, { before = .init($0); change(&$0) }) else { return }
            letters.append(NumberAnswerUndo.Letter(id: id, before: before!, after: .init(after)))
            moveTag(of: after, from: before!.suggestedFolder, to: after.suggestedFolder)
        }
        switch choice {
        case .none:
            for details in waiting {
                try apply(details.id) { $0.accountNumber?.guess = nil; $0.accountNumber?.ignored = true }
            }
        case .slot(let id, let slot):
            let cards = CardStore(folder: folder)
            guard let card = cards.cards().first(where: { $0.id == id }), let field = card.slot(slot)?.section?.numberField,
                  let shown = source.accountNumber?.shown
            else { return nil }
            edit = try CardEditor(folder: folder).edit(id) {
                CardFiller.fill($0, with: CardReading(letter: CardLetter(details: source), slot: slot, values: [field: shown]), now: now)
            }
            let placement = FolderPlacement(folderPaths: (try? folder.folderPaths()) ?? [], topics: TopicStore(folder: folder).read())
            let current = cards.cards().first { $0.id == id } ?? card
            let suggested = NumberPlacement.folder(card: current, slot: slot, placement: placement)?.path
            for details in waiting {
                let labels = NumberPlacement.labels(
                    card: current, slot: slot, company: NumberPlacement.company(sender: details.sender, full: details.senderFull), folders: placement.folderPaths
                )
                try apply(details.id) {
                    $0.accountNumber?.field = field
                    $0.accountNumber?.card = id
                    $0.accountNumber?.slot = slot
                    $0.accountNumber?.guess = nil
                    $0.suggestedFolder = suggested
                    $0.suggestedByRule = nil
                    $0.labels = labels.isEmpty ? nil : labels
                }
            }
        }
        guard edit != nil || !letters.isEmpty else { return nil }
        return NumberAnswerUndo(card: edit, letters: letters)
    }

    /// Puts the card and the letters back as they were before the answer, each only while it is still what the
    /// answer left (the card unchanged since, a letter's fields as the answer wrote them). `false` when any part
    /// was left because it changed meanwhile.
    @discardableResult
    public func undoNumberAnswer(_ undo: NumberAnswerUndo, now: Date = .now) throws -> Bool {
        var all = true
        for letter in undo.letters {
            guard var details = try store.read(letter.id), NumberAnswerUndo.Fields(details) == letter.after else {
                all = false
                continue
            }
            letter.before.restore(&details)
            try store.write(details)
            moveTag(of: details, from: letter.after.suggestedFolder, to: letter.before.suggestedFolder)
        }
        if let edit = undo.card, try !CardEditor(folder: folder).undo(edit, now: now) { all = false }
        return all
    }

    /// The Mac moves the suggestion's Finder tag with the suggestion, like a folder rename does; the iPhone can't.
    private func moveTag(of details: DocumentDetails, from old: String?, to new: String?) {
        #if os(macOS)
        guard let old, old != new else { return }
        let file = folder.inbox.appending(path: details.fileName, directoryHint: .notDirectory)
        guard SuggestionTag.has(old, file) else { return }
        try? SuggestionTag.remove(old, from: file)
        if let new { try? SuggestionTag.add(new, to: file) }
        #endif
    }

    public func setPaperCopy(_ paperCopy: PaperCopy, for id: DocumentID) throws {
        guard var details = try store.read(id) else { return }
        details.paperCopy = paperCopy
        try store.write(details)
    }
}

/// One field the owner corrects under the scan.
public enum FieldCorrection: Equatable, Sendable {
    case sender(String?)
    case amount(Amount?)
    /// Pay by, or Due on a letter with nothing to pay.
    case dueDate(Day?)
    case objectBy(Day?)
    case recipient(String?)
    case iban(String?)
    case reference(String?)
    case appointment(Appointment?)

    public enum Invalid: Error, Equatable {
        /// The IBAN doesn't pass its checksum.
        case iban
    }

    var name: Corrections.Name {
        switch self {
        case .sender: .sender
        case .amount: .amount
        case .dueDate: .dueDate
        case .objectBy: .objectBy
        case .recipient: .recipient
        case .iban: .iban
        case .reference: .reference
        case .appointment: .appointment
        }
    }

    /// An IBAN is stored without spaces, in capitals; text is cleaned to one line; empty means removed.
    func stored() throws -> JSONValue {
        func text(_ value: String?, cap: Int) -> JSONValue {
            let cleaned = (value ?? "").split(whereSeparator: \.isWhitespace).joined(separator: " ")
            return cleaned.isEmpty ? .null : .string(String(cleaned.prefix(cap)))
        }
        switch self {
        case .sender(let value): return text(value, cap: 40)
        case .recipient(let value): return text(value, cap: GiroCode.maxName)
        case .reference(let value): return text(value, cap: GiroCode.maxReference)
        case .iban(let value):
            let iban = (value ?? "").filter { !$0.isWhitespace }.uppercased()
            guard iban.isEmpty || LetterPayment.isValidIBAN(iban) else { throw Invalid.iban }
            return iban.isEmpty ? .null : .string(iban)
        case .amount(let value): return value.map(Corrections.json) ?? .null
        case .dueDate(let value), .objectBy(let value): return value.map(Corrections.json) ?? .null
        case .appointment(let value): return value.map(Corrections.json) ?? .null
        }
    }
}

/// What It's for me changed, for its Undo.
public struct ForYouUndo: Equatable, Sendable {
    public let id: DocumentID
    let before: ForYou?
    public internal(set) var madeReminder: Bool
    public internal(set) var madeEvent: Bool
}

/// The owner's answer to "New car: …?".
public enum CardChoice: Equatable, Sendable {
    case add
    /// "It's the VW Golf".
    case card(CardID)
}

/// The owner's answer to a number question.
public enum NumberChoice: Equatable, Sendable {
    case slot(card: CardID, slot: String)
    case none
}

/// What `undoNumberAnswer` needs: the card as `CardEditor` keeps it for its own Undo, and each letter's fields
/// before and after the answer.
public struct NumberAnswerUndo: Sendable {
    struct Fields: Equatable, Sendable {
        let accountNumber: AccountNumber?
        let suggestedFolder: String?
        let suggestedByRule: String?
        let labels: [String]?

        init(_ details: DocumentDetails) {
            accountNumber = details.accountNumber
            suggestedFolder = details.suggestedFolder
            suggestedByRule = details.suggestedByRule
            labels = details.labels
        }

        func restore(_ details: inout DocumentDetails) {
            details.accountNumber = accountNumber
            details.suggestedFolder = suggestedFolder
            details.suggestedByRule = suggestedByRule
            details.labels = labels
        }
    }

    struct Letter: Sendable {
        let id: DocumentID
        let before: Fields
        let after: Fields
    }

    let card: CardEditor.Edit?
    let letters: [Letter]
}
