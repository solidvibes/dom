import DomCore
import Foundation
import Observation
import SwiftUI

/// The owner's changes to a card on his tap: typed values, an earlier value or the letter's value brought back,
/// sections added or removed, the name and the status. Use this value, Use it and Remove section offer Undo.
@MainActor
@Observable
final class CardEditsModel {
    unowned let app: AppModel
    /// A change being written, so the card's buttons wait.
    private(set) var isWorking = false
    /// Goes up with each change written, for the success haptic.
    private(set) var changed = 0

    init(app: AppModel) {
        self.app = app
    }

    /// `false` when nothing was written (the card is gone, iCloud is busy, a value doesn't read).
    func save(_ values: [String: String], slot: String, of id: CardID) async -> Bool {
        await run("Couldn't save your changes") { folder in
            try CardEditor(folder: folder).setValues(values, slot: slot, of: id, today: Day(date: .now), now: .now)
        } != nil
    }

    func useHistory(_ entry: CardSources.HistoryEntry, slot: String, of id: CardID) async {
        await runUndoable("Used the earlier value", failure: "Couldn't use that value") { folder in
            try CardEditor(folder: folder).useHistory(entry, slot: slot, of: id, now: .now)
        }
    }

    func useLetterValue(slot: String, field: String, of id: CardID) async {
        await runUndoable("Used the letter's value", failure: "Couldn't use that value") { folder in
            try CardEditor(folder: folder).useLetterValue(slot: slot, field: field, of: id, now: .now)
        }
    }

    func removeSection(_ slot: CardSlot, of id: CardID) async {
        let slotID = slot.id
        await runUndoable("Removed \(slot.heading)", failure: "Couldn't remove the section") { folder in
            try CardEditor(folder: folder).removeSection(slotID, of: id, now: .now)
        }
    }

    func addSection(_ choice: CardEditor.SectionChoice, to id: CardID) async {
        await run("Couldn't add the section") { folder in
            try CardEditor(folder: folder).addSection(choice, to: id, now: .now)
        }
    }

    func setStatus(_ status: CardStatus, of id: CardID) async {
        await run("Couldn't change the card") { folder in
            try CardEditor(folder: folder).setStatus(status, of: id)
        }
    }

    func rename(_ id: CardID, to title: String) async {
        await run("Couldn't rename the card") { folder in
            try CardEditor(folder: folder).rename(id, to: title)
        }
    }

    /// Called by the Undo toast.
    func undo(_ edit: CardEditor.Edit) async {
        guard let folder = app.folder else { return }
        let outcome = await Task.detached { Result { try CardEditor(folder: folder).undo(edit, now: .now) } }.value
        if case .success(true) = outcome {
            changed += 1
        } else {
            app.notice = Notice(title: "Couldn't undo", message: "The card changed meanwhile. You can change it back on the card.")
        }
        await app.refresh()
    }

    private func runUndoable(
        _ message: String, failure: String, _ change: @escaping @Sendable (DomFolder) throws -> CardEditor.Edit?
    ) async {
        if let edit = await run(failure, change) {
            app.filing.offerUndo(UndoOffer(cardEdit: edit, message: message))
        }
    }

    /// `nil` when nothing was written: nothing changed, the card is gone (its page then says so), or the write
    /// failed, which a notice tells.
    @discardableResult
    private func run<Value: Sendable>(_ failure: String, _ change: @escaping @Sendable (DomFolder) throws -> Value?) async -> Value? {
        guard let folder = app.folder, !isWorking else { return nil }
        isWorking = true
        defer { isWorking = false }
        let outcome = await Task.detached { Result { try change(folder) } }.value
        var written: Value?
        switch outcome {
        case .success(let value?):
            written = value
            changed += 1
        case .success(nil):
            break
        case .failure(let error) where error is CardStore.WaitingForICloud:
            app.notice = Notice(title: "Waiting for iCloud to finish syncing this card", message: "Another device changed it. Try again in a minute.")
        case .failure(let error) where error is CardStore.NotWritable:
            app.notice = Notice(title: failure, message: "A newer \(Flavor.current.appName) changed this card. Update \(Flavor.current.appName) on this device.")
        case .failure:
            app.notice = Notice(title: failure, message: "Pull down to refresh, then try again.")
        }
        await app.refresh()
        return written
    }
}
