import DomCore
import Foundation
import Observation
import SwiftUI

/// The owner's answers to "New car: …?": Add makes the card, It's the … picks one; every letter asking it fills it.
@MainActor
@Observable
final class CardQuestionsModel {
    unowned let app: AppModel
    /// The question being answered, so its buttons wait.
    private(set) var answering: String?
    /// Goes up with each answer that filled a card, for the success haptic.
    private(set) var answered = 0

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
}
