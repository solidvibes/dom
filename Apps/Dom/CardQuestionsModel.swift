import DomCore
import Foundation
import Observation
import SwiftUI

/// The owner's answers to "New car: …?": Add makes the card, It's the … picks one; every letter asking it fills it.
/// Also "New policy 40-112-993: what is it?": a section or None of these, saved at once with Undo.
@MainActor
@Observable
final class CardQuestionsModel {
    unowned let app: AppModel
    /// The question being answered, so its buttons wait.
    private(set) var answering: String?
    /// Goes up with each answer that filled a card, for the success haptic.
    private(set) var answered = 0
    /// Goes up with each number answered or undone, for the selection haptic.
    private(set) var numberAnswered = 0
    /// A number answer being written, so the question's rows wait.
    private(set) var isAnsweringNumber = false

    init(app: AppModel) {
        self.app = app
    }

    func answer(_ question: CardsHome.Question, with choice: CardChoice) async {
        guard let folder = app.folder, answering == nil else { return }
        answering = question.id
        defer { answering = nil }
        let outcome = await Task.detached { () -> Result<CardID?, Error> in
            Result { try DetailsEditor(folder: folder).answerCardQuestion(group: question.id, letters: question.letters, choice: choice) }
        }.value
        switch outcome {
        case .success(nil):
            app.notice = Notice(title: "Nothing was filled", message: "These letters changed meanwhile. Pull down to refresh.")
        case .success:
            answered += 1
            AccessibilityNotification.Announcement(choice == .add ? "Added the \(question.question.kind.noun)" : "Filled the card").post()
        case .failure(let error) where error is CardStore.WaitingForICloud || error is DetailsStore.WaitingForICloud:
            app.notice = Notice(title: "Waiting for iCloud to finish syncing this card", message: "Another device changed it. Try again in a minute.")
        case .failure:
            app.notice = Notice(title: "Couldn't fill the card", message: "Pull down to refresh, then try again.")
        }
        await app.refresh()
    }

    /// Answers every open Inbox letter with this number. `quiet` (filing records the answer) offers no Undo and
    /// leaves the refresh to the caller. `false` when nothing was written.
    @discardableResult
    func answerNumber(_ number: String, choice: NumberChoice, quiet: Bool = false) async -> Bool {
        guard let folder = app.folder, !isAnsweringNumber else { return false }
        isAnsweringNumber = true
        defer { isAnsweringNumber = false }
        let letters = (app.library?.inbox ?? []).compactMap { $0.details?.accountNumber?.normalised == number ? $0.details?.id : nil }
        let outcome = await Task.detached { () -> Result<NumberAnswerUndo?, Error> in
            Result { try DetailsEditor(folder: folder).answerNumber(letters: letters, number: number, choice: choice) }
        }.value
        var written = false
        switch outcome {
        case .success(let undo?):
            written = true
            numberAnswered += 1
            if !quiet {
                let message = switch choice {
                case .slot(let card, let slot):
                    "Saved as \(app.card(card)?.slot(slot)?.heading ?? "that section")"
                case .none:
                    "Dom won't ask about this number again"
                }
                app.filing.offerUndo(UndoOffer(numberAnswer: undo, message: message))
            }
        case .success(nil):
            if !quiet { app.notice = Notice(title: "Nothing was saved", message: "This letter changed meanwhile. Pull down to refresh.") }
        case .failure(let error) where error is CardStore.WaitingForICloud || error is DetailsStore.WaitingForICloud:
            if !quiet {
                app.notice = Notice(title: "Waiting for iCloud to finish syncing this card", message: "Another device changed it. Try again in a minute.")
            }
        case .failure(let error) where error is CardStore.NotWritable:
            if !quiet {
                app.notice = Notice(title: "Couldn't save your answer", message: "A newer \(Flavor.current.appName) changed this card. Update \(Flavor.current.appName) on this device.")
            }
        case .failure:
            if !quiet { app.notice = Notice(title: "Couldn't save your answer", message: "Pull down to refresh, then try again.") }
        }
        if !quiet { await app.refresh() }
        return written
    }

    /// Called by the Undo toast. Says so when the card or a letter changed meanwhile and part stayed.
    func undo(_ answer: NumberAnswerUndo) async {
        guard let folder = app.folder else { return }
        let outcome = await Task.detached { Result { try DetailsEditor(folder: folder).undoNumberAnswer(answer) } }.value
        if case .success(true) = outcome {
            numberAnswered += 1
        } else {
            app.notice = Notice(title: "Couldn't undo all of it", message: "The card or a letter changed meanwhile. You can change it back there.")
        }
        await app.refresh()
    }
}
