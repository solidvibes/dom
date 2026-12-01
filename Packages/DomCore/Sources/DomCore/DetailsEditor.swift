import Foundation

/// The details the owner can change on the Document screen. Text is trimmed; empty means not set.
public struct DetailsEdit: Equatable, Sendable {
    public var sender: String?
    public var type: String?
    public var subject: String?
    public var documentDate: Day?
    public var amount: Amount?
    public var dueDate: Day?
    public var toDo: String?
    /// `nil` is no facts (kind None).
    public var facts: Facts?
    /// The facts when Edit opened, so facts Dom Sorter wrote meanwhile stay unless the owner changed them.
    let factsAtStart: Facts?

    public init(_ details: DocumentDetails) {
        sender = details.sender
        type = details.type
        subject = details.subject
        documentDate = details.documentDate
        amount = details.amount
        dueDate = details.dueDate
        toDo = details.toDo
        facts = details.facts
        factsAtStart = details.facts
    }

    /// Changed facts are checked by `FactRules` and marked as the owner's (`factsEdited`), in the same write.
    func applied(to details: DocumentDetails, today: Day) -> DocumentDetails {
        var details = details
        details.sender = Self.clean(sender)
        details.type = Self.clean(type)
        details.subject = Self.clean(subject)
        details.documentDate = documentDate
        details.amount = amount
        details.dueDate = dueDate
        details.toDo = Self.clean(toDo)
        if facts != factsAtStart {
            let cleaned = facts.map { FactRules.cleaned($0, today: today) }
            if cleaned != details.facts {
                details.facts = cleaned
                details.factsEdited = true
            }
        }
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
        guard previous.toDo != saved.toDo || previous.dueDate != saved.dueDate else { return Saved(details: saved, toDoFailed: false) }

        var updated = saved
        var failed = false
        // A switch the owner turned off stays off: its item was removed already.
        if saved.reminderOff != true { do {
            if let reminder = ToDoItem.reminder(for: saved, fileName: saved.fileName) {
                if let external = try await writer.updateReminder(reminder, now: now) {
                    updated.reminder = external
                    updated.done.reminder = true
                }
            } else if previous.reminder != nil || previous.toDo != nil,
                      try await writer.removeReminder(Self.old(previous, existing: previous.reminder, fileName: saved.fileName)) {
                updated.reminder = nil
            }
        } catch {
            failed = true
        } }
        if saved.eventOff != true { do {
            if let event = ToDoItem.event(for: saved, fileName: saved.fileName) {
                if let external = try await writer.updateEvent(event) {
                    updated.calendarEvent = external
                    updated.done.event = true
                }
            } else if previous.calendarEvent != nil || previous.dueDate != nil,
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
            guard let item = ToDoItem.reminder(for: details, fileName: details.fileName) else { return details }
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
    public func setEvent(_ on: Bool, for id: DocumentID, syncing writer: some ToDoSyncing) async throws -> DocumentDetails? {
        guard let details = try store.read(id) else { return nil }
        var external: ExternalItem?
        if on {
            guard let item = ToDoItem.event(for: details, fileName: details.fileName) else { return details }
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
        var updated = edit.applied(to: current, today: Day(date: now))
        try store.write(updated)
        let newName = Self.previewName(edit, addedAt: current.addedAt)
        if newName != Self.previewName(DetailsEdit(current), addedAt: current.addedAt), newName != item.fileName {
            let item = LibraryItem(
                url: item.url, folder: item.folder, fileName: item.fileName, isPlaceholder: item.isPlaceholder, details: updated
            )
            updated.fileName = try Filer(folder: folder).rename(item, to: newName)
            updated.folder = item.folder
        }
        return (current, updated)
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

    /// Read folder again: asks Dom Sorter to read these letters again for facts only. A letter with a full Read again
    /// waiting is left out, since that read asks for its facts too. Returns how many were asked.
    @discardableResult
    public func requestFactsReadAgain(for ids: [DocumentID], now: Date = .now) throws -> Int {
        var asked = 0
        for id in ids {
            guard var details = try store.read(id), details.readAgain == nil, details.state != .reading else { continue }
            details.readFactsAgain = now
            try store.write(details)
            asked += 1
        }
        return asked
    }

    /// The owner's answer to a replacement question, saved on the newer letter only; the old letter is never
    /// touched. Returns the details, or `nil` when the letter is gone.
    @discardableResult
    public func answerReplacement(_ answer: ReplacementAnswer) throws -> DocumentDetails? {
        try update(answer.letter) { details in
            switch answer.choice {
            case .replace:
                details.replaces = answer.old
            case .keepBoth:
                details.keepsBoth = (details.keepsBoth ?? []).filter { $0 != answer.old } + [answer.old]
            }
        }
    }

    /// Takes the answer back (Undo), only where it is still as the answer left it.
    @discardableResult
    public func undoReplacementAnswer(_ answer: ReplacementAnswer) throws -> DocumentDetails? {
        try update(answer.letter) { details in
            switch answer.choice {
            case .replace where details.replaces == answer.old:
                details.replaces = nil
            case .replace:
                break
            case .keepBoth:
                let kept = (details.keepsBoth ?? []).filter { $0 != answer.old }
                details.keepsBoth = kept.isEmpty ? nil : kept
            }
        }
    }

    /// The Replaces row's Remove in Edit: a wrong Replace undone later.
    @discardableResult
    public func removeReplaces(for id: DocumentID) throws -> DocumentDetails? {
        try update(id) { $0.replaces = nil }
    }

    public func setPaperCopy(_ paperCopy: PaperCopy, for id: DocumentID) throws {
        guard var details = try store.read(id) else { return }
        details.paperCopy = paperCopy
        try store.write(details)
    }
}

/// The owner's answer to "Does this letter replace that one?".
public struct ReplacementAnswer: Equatable, Sendable {
    public enum Choice: Equatable, Sendable {
        case replace, keepBoth
    }

    /// The newer letter, which stores the answer.
    public let letter: DocumentID
    public let old: DocumentID
    public let choice: Choice

    public init(letter: DocumentID, old: DocumentID, choice: Choice) {
        self.letter = letter
        self.old = old
        self.choice = choice
    }
}
