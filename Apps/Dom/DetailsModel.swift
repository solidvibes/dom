import DomCore
import Foundation
import Observation

/// The owner's edits to a letter's details, its switches, labels, paper copy and event links, asks to read again, and
/// access to Reminders and Calendar.
@MainActor
@Observable
final class DetailsModel {
    unowned let app: AppModel

    /// Made again after access is granted: a store made before that sees no lists.
    @ObservationIgnored private var toDoWriter = ToDoWriter(name: Flavor.current.toDoName)
    @ObservationIgnored private var toDoAccess = DetailsModel.currentToDoAccess()
    /// With the sample letters, nothing reaches Reminders or Calendar.
    private var toDoSync: any ToDoSyncing { app.isSample ? SampleToDos() : toDoWriter }

    init(app: AppModel) {
        self.app = app
    }

    /// Saves the edit; a changed to-do or due date also updates the reminder and event Dom made.
    func save(_ edit: DetailsEdit, for item: LibraryItem) async {
        guard let folder = app.folder, let details = item.details else { return }
        if edit.toDo != details.toDo {
            await askForToDoAccess()
        }
        do {
            let saved = try await DetailsEditor(folder: folder).save(edit, for: item, syncing: toDoSync)
            if saved.toDoFailed {
                app.notice = Notice(
                    title: "Saved, but the to-do didn't change",
                    message: "\(Flavor.current.appName) couldn't update the reminder or calendar event. Turn the switch off and on again to retry."
                )
            }
        } catch is DetailsStore.WaitingForICloud {
            app.notice = .waitingForICloud
        } catch {
            app.notice = Notice(title: "Couldn't save your changes", message: "Pull down to refresh, then try again.")
        }
        await app.refresh()
    }

    /// What a correction under the scan did: whether it is saved, and the new day when Dom's reminder moved with it.
    struct CorrectionOutcome: Equatable {
        var saved: Bool
        var reminderMovedTo: Day?
    }

    /// One field corrected under the scan: kept apart from what Dom reads, written to the details at once, and a
    /// changed day, time or From moves what Dom made (reminder, event, file name).
    func correct(_ change: FieldCorrection, for item: LibraryItem) async -> CorrectionOutcome {
        guard let folder = app.folder, let details = item.details else { return CorrectionOutcome(saved: false) }
        switch change {
        case .dueDate, .objectBy, .appointment: await askForToDoAccess()
        default: break
        }
        var outcome = CorrectionOutcome(saved: false)
        do {
            let saved = try await DetailsEditor(folder: folder).correct(change, for: item, syncing: toDoSync)
            outcome.saved = true
            if saved.toDoFailed {
                app.notice = Notice(
                    title: "Saved, but the reminder didn't change",
                    message: "\(Flavor.current.appName) couldn't update the reminder or calendar event. Turn the switch off and on again to retry."
                )
            } else if saved.details.reminder != nil, saved.details.dueDate != details.dueDate {
                outcome.reminderMovedTo = saved.details.dueDate
            }
        } catch is DetailsStore.WaitingForICloud {
            app.notice = .waitingForICloud
        } catch CorrectionStoreError.waitingForICloud {
            app.notice = .waitingForICloud
        } catch {
            app.notice = Notice(title: "Couldn't save your correction", message: "Pull down to refresh, then try again.")
        }
        await app.refresh()
        return outcome
    }

    /// Saved at once. To pay makes sure there is a to-do and a reminder, Paid turns Dom's reminder off.
    func setPayment(_ mark: PaymentMark?, for item: LibraryItem) async {
        guard let folder = app.folder, let details = item.details else { return }
        let touchesReminder = switch mark {
        case .toPay: details.toDo == nil || details.reminderOff == true
        case .paid: details.reminder != nil
        case nil: false
        }
        if touchesReminder { await askForToDoAccess() }
        do {
            let saved = try await DetailsEditor(folder: folder).setPayment(mark, for: item, syncing: toDoSync)
            if saved.toDoFailed {
                app.notice = Notice(
                    title: "Saved, but the reminder didn't change",
                    message: "\(Flavor.current.appName) couldn't update the reminder. Turn the switch off and on again to retry."
                )
            }
        } catch is DetailsStore.WaitingForICloud {
            app.notice = .waitingForICloud
        } catch {
            app.notice = Notice(title: "Couldn't save the payment", message: "Pull down to refresh, then try again.")
        }
        await app.refresh()
    }

    func setReminder(_ on: Bool, for id: DocumentID) async {
        guard let folder = app.folder else { return }
        guard await ensure(.reminders) else { return }
        do {
            if try await DetailsEditor(folder: folder).setReminder(on, for: id, syncing: toDoSync) == nil {
                app.notice = .denied(.reminders)
            }
        } catch {
            app.notice = Notice(title: "Couldn't change the reminder", message: "Check that Reminders works, then try again.")
        }
        await app.refresh()
    }

    func setEvent(_ on: Bool, for id: DocumentID) async {
        guard let folder = app.folder else { return }
        guard await ensure(.calendar) else { return }
        do {
            if try await DetailsEditor(folder: folder).setEvent(on, for: id, syncing: toDoSync) == nil {
                app.notice = .denied(.calendar)
            }
        } catch {
            app.notice = Notice(title: "Couldn't change the calendar event", message: "Check that Calendar works, then try again.")
        }
        await app.refresh()
    }

    /// "Not for you?" answered, saved at once. It's for me also turns the reminder and event on, with Undo.
    func answerForYou(_ answer: ForYou, for id: DocumentID) async {
        guard let folder = app.folder else { return }
        let details = app.library?.item(for: id)?.details
        if answer == .yes, details?.toDo != nil || details?.dueDate != nil { await askForToDoAccess() }
        do {
            if let answered = try await DetailsEditor(folder: folder).setForYou(answer, for: id, syncing: toDoSync) {
                if answered.toDoFailed {
                    app.notice = Notice(
                        title: "Saved, but the to-do didn't change",
                        message: "\(Flavor.current.appName) couldn't make the reminder or calendar event. Turn the switch on to try again."
                    )
                }
                if answer == .yes { app.filing.offerUndo(UndoOffer(forYou: answered.undo, message: "Marked as yours")) }
            }
        } catch is DetailsStore.WaitingForICloud {
            app.notice = .waitingForICloud
        } catch {
            app.notice = Notice(title: "Couldn't save your answer", message: "Pull down to refresh, then try again.")
        }
        await app.refresh()
    }

    func undoForYou(_ undo: ForYouUndo) async {
        guard let folder = app.folder else { return }
        do {
            _ = try await DetailsEditor(folder: folder).undoForYou(undo, syncing: toDoSync)
        } catch {
            app.notice = Notice(title: "Couldn't undo", message: "Pull down to refresh, then try again.")
        }
        await app.refresh()
    }

    /// Saved at once; on the Mac its Finder tag goes too, on the iPhone Dom Sorter removes it later.
    func removeLabel(_ label: String, from item: LibraryItem) async {
        guard let folder = app.folder else { return }
        do {
            try DetailsEditor(folder: folder).removeLabel(label, from: item)
        } catch {
            app.notice = Notice(title: "Couldn't remove the label", message: "Pull down to refresh, then try again.")
        }
        await app.refresh()
    }

    /// Leaves a request in the letter's details; Dom Sorter reads it again on its next pass.
    func readAgain(_ id: DocumentID) async {
        guard let folder = app.folder else { return }
        do {
            try DetailsEditor(folder: folder).requestReadAgain(for: id)
            app.sortSoon()
        } catch is DetailsStore.WaitingForICloud {
            app.notice = .waitingForICloud
        } catch {
            app.notice = Notice(title: "Couldn't ask to read it again", message: "Pull down to refresh, then try again.")
        }
        await app.refresh()
    }

    /// Read folder again: every filed letter in the folder and below is read for cards again, 3 per pass.
    func readFolderAgain(_ path: String) async {
        guard let folder = app.folder else { return }
        do {
            try DetailsEditor(folder: folder).requestCardsReadAgain(for: app.cardsHome(path).lettersToReadAgain)
            app.sortSoon()
        } catch is DetailsStore.WaitingForICloud {
            app.notice = .waitingForICloud
        } catch {
            app.notice = Notice(title: "Couldn't ask to read the folder again", message: "Pull down to refresh, then try again.")
        }
        await app.refresh()
    }

    func setPaperCopy(_ paperCopy: PaperCopy, for id: DocumentID) async {
        guard let folder = app.folder else { return }
        do {
            try DetailsEditor(folder: folder).setPaperCopy(paperCopy, for: id)
        } catch {
            app.notice = Notice(title: "Couldn't save the paper copy", message: "Pull down to refresh, then try again.")
        }
        await app.refresh()
    }

    // MARK: Links

    func link(_ id: DocumentID, toEvent externalID: String) async {
        guard let folder = app.folder else { return }
        do {
            try DocumentLinks(folder: folder).link(id, toEvent: externalID)
        } catch {
            app.notice = Notice(title: "Couldn't link the letter", message: "Pull down to refresh, then try again.")
        }
        await app.refresh()
    }

    func unlink(_ id: DocumentID, fromEvent externalID: String) async {
        guard let folder = app.folder else { return }
        do {
            try DocumentLinks(folder: folder).unlink(id, fromEvent: externalID)
        } catch {
            app.notice = Notice(title: "Couldn't remove the link", message: "Pull down to refresh, then try again.")
        }
        await app.refresh()
    }

    // MARK: Access

    private static func currentToDoAccess() -> [Bool] {
        [AccessKind.reminders.isGranted, AccessKind.calendar.isGranted]
    }

    /// A writer made before access was granted stays blind, so the owner's switch in System Settings needs a new one.
    func refreshToDoAccess() {
        let now = Self.currentToDoAccess()
        guard now != toDoAccess else { return }
        toDoAccess = now
        toDoWriter = ToDoWriter(name: Flavor.current.toDoName)
    }

    private func ensure(_ kind: AccessKind) async -> Bool {
        if app.isSample { return true }
        guard await kind.ensure() else {
            app.notice = .denied(kind)
            return false
        }
        // Access may have come from elsewhere (Settings › Reading, System Settings) since the writer was made.
        refreshToDoAccess()
        return true
    }

    /// The first edit of a to-do asks for Reminders and Calendar; a no just means the edit saves without them.
    private func askForToDoAccess() async {
        guard !app.isSample else { return }
        _ = await AccessKind.reminders.ensure()
        _ = await AccessKind.calendar.ensure()
        refreshToDoAccess()
    }
}
