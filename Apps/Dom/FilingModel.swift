import DomCore
import Foundation
import Observation
import SwiftUI

/// "Filed 3 letters", "Moved to Apartment" or "Removed Insurance" with Undo, shown for 8 seconds.
struct UndoOffer: Identifiable {
    let id = UUID()
    let filings: [Filing]
    let message: String
    /// A tidy-up: Undo puts the letters and their labels back.
    var tidy: TidyResult?
    /// A change to a card: Undo puts the card back, while nothing else changed it.
    var cardEdit: CardEditor.Edit?
    /// An answer to a number question: Undo puts the card and the letters back, while nothing else changed them.
    var numberAnswer: NumberAnswerUndo?
    /// A filing request for a letter the Mac hasn't named yet: Undo cancels it, unless the Mac already carried it out.
    var fileRequest: FileRequestUndo?
    /// "It's for me": Undo puts the question back and removes the reminder and event it made.
    var forYou: ForYouUndo?

    init(filings: [Filing], message: String? = nil) {
        self.filings = filings
        self.message = message ?? (filings.count == 1 ? "Filed 1 letter" : "Filed \(filings.count) letters")
    }

    init(tidy: TidyResult) {
        let count = tidy.filings.count
        self.init(filings: [], message: "Moved \(count == 1 ? "1 letter" : "\(count) letters") to \(tidy.to.display)")
        self.tidy = tidy
    }

    init(cardEdit: CardEditor.Edit, message: String) {
        self.init(filings: [], message: message)
        self.cardEdit = cardEdit
    }

    init(numberAnswer: NumberAnswerUndo, message: String) {
        self.init(filings: [], message: message)
        self.numberAnswer = numberAnswer
    }

    init(fileRequest: FileRequestUndo, message: String) {
        self.init(filings: [], message: message)
        self.fileRequest = fileRequest
    }

    init(forYou: ForYouUndo, message: String) {
        self.init(filings: [], message: message)
        self.forYou = forYou
    }
}

/// The request Undo takes back: the letter and when it was asked.
struct FileRequestUndo {
    let id: DocumentID
    let asked: Date
}

/// Filing, moving and tidying letters with Undo, "Make this a rule…" after filing or moving by hand, and the recent folders.
@MainActor
@Observable
final class FilingModel {
    static let undoDuration: Duration = .seconds(8)
    static let recentFoldersKey = "recentFolders"
    static let laterIdeasKey = "ruleIdeasLater"

    unowned let app: AppModel

    /// The last folders filed or moved into on this device.
    private(set) var recentFolders: RecentFolders
    /// Letters filed or moved by hand this session, with the folder each came from: their "Make this a rule…" stays
    /// while the folder isn't Dom's pick. Never stored.
    private(set) var placedByHand: [DocumentID: String] = [:]
    /// The tidy-up being moved now; every tidy-up card waits meanwhile.
    private(set) var tidying: TidySuggestion.ID?
    /// After a tidy-up where letters stayed: why, per suggestion, shown on its card.
    private(set) var tidyStayed: [TidySuggestion.ID: String] = [:]
    private(set) var undoOffer: UndoOffer?
    /// Rule ideas this device hid with Later; the Inbox card comes back when an idea not in here appears.
    private(set) var laterIdeas: Set<String>
    /// "Saved. Dom puts the next letter from Kestrel in Car." after Always on the Inbox card, for a few seconds.
    private(set) var ideaSaved: String?
    private(set) var isSavingIdea = false
    private(set) var isFilingAll = false

    init(app: AppModel) {
        self.app = app
        recentFolders = RecentFolders(app.defaults.stringArray(forKey: Self.recentFoldersKey) ?? [])
        laterIdeas = Set(app.defaults.stringArray(forKey: Self.laterIdeasKey) ?? [])
    }

    /// Ready letters "File all as suggested" would move.
    var fileableAsSuggested: [LibraryItem] {
        app.placement.fileableAsSuggested(app.library?.inbox ?? [])
    }

    func file(_ item: LibraryItem, in path: FolderPath) async -> Bool {
        guard let folder = app.folder else { return false }
        await recordNumberAnswer(for: item, filedIn: path)
        let outcome = await Task.detached { Result { try Filer(folder: folder).file(item, in: path) } }.value
        if case .failure(let error) = outcome {
            app.notice = switch error as? FilerError {
            case .noSuchFolder:
                Notice(title: "That folder was renamed", message: "Pick it again. The letter is still in Inbox.")
            case .folderNameTooLong:
                Notice(title: "That folder name is too long", message: "Folder names can be up to \(FolderPath.maxNameLength) characters. Choose a shorter one.")
            default:
                Notice(title: "Couldn't file this letter", message: "It's still in Inbox. Pull down to refresh, then try again.")
            }
            await app.refresh()
            return false
        }
        app.filedCount += 1
        remember(path)
        if let id = item.details?.id { placedByHand[id] = item.folder }
        AccessibilityNotification.Announcement("Filed in \(path.name)").post()
        await app.refresh()
        return true
    }

    // MARK: Filing request

    /// File on the iPhone, before the Mac has read the letter: writes the filing request the Mac carries out after it
    /// has named the letter. Undo cancels it.
    func fileWhenNamed(_ item: LibraryItem, _ sort: FirstSort) async {
        guard let folder = app.folder, let id = app.letterID(of: item) else { return }
        let place = app.placement.place(sort.folder)
        guard !place.isNew else { return }
        let request = switch sort {
        case .number(_, let slot, _): FileRequest(folder: place.path.path, card: slot.card, slot: slot.slot, asked: .now)
        case .rule(let rule, _): FileRequest(folder: place.path.path, rule: rule.id, asked: .now)
        }
        do {
            try FileRequestStore(folder: folder).write(request, for: id)
        } catch {
            app.notice = Notice(title: "Couldn't save that", message: "Check that iCloud Drive is on, then try again.")
            return
        }
        app.filedCount += 1
        offerUndo(UndoOffer(fileRequest: FileRequestUndo(id: id, asked: request.asked), message: "Filing in \(place.path.name)"))
        await app.refresh()
    }

    /// Cancels the request, unless the Mac already filed the letter: then it says where, and changes nothing.
    private func undoFileRequest(_ undo: FileRequestUndo, in folder: DomFolder) async {
        let details = await Task.detached { try? DetailsStore(folder: folder).read(undo.id) }.value
        if details?.fileRequestDone == undo.asked {
            if let details, details.state == .filed {
                app.notice = Notice(title: "Already filed", message: "Your Mac already filed it in \(FolderPath.display(of: details.folder)).")
            }
            return
        }
        do {
            try FileRequestStore(folder: folder).cancel(undo.id)
        } catch {
            app.notice = Notice(title: "Couldn't undo", message: "Check that iCloud Drive is on, then try again.")
        }
        await app.refresh()
    }

    // MARK: Number question

    /// Filing into the folder of the selected option answers the question with that option; filing anywhere else
    /// (or with nothing selected) answers None of these, so this number never asks again.
    private func recordNumberAnswer(for item: LibraryItem, filedIn path: FolderPath) async {
        guard let number = item.details?.accountNumber, number.isOpen else { return }
        let chosen = app.placement.place(path).path.path
        let selected = number.guess.flatMap { guess in
            app.placement.suggestion(for: item)?.path.path.caseInsensitiveCompare(chosen) == .orderedSame
                ? NumberChoice.slot(card: guess.card, slot: guess.slot) : nil
        }
        await app.cardQuestions.answerNumber(number.normalised, choice: selected ?? .none, quiet: true)
    }

    // MARK: Make this a rule

    /// "Make this a rule…" for the letter in `folder`: an Inbox letter's chosen folder, or where a letter filed or moved
    /// by hand this session is. Never after File all or Tidy up.
    func ruleHint(for item: LibraryItem, in folder: FolderPath?) -> RuleHint? {
        guard let details = item.details, let folder,
              item.folder == DomFolder.inboxName || placedByHand[details.id] != nil,
              let items = app.library?.items
        else { return nil }
        return app.placement.ruleHint(
            for: item, in: folder, doors: app.rules.rules + app.cardDoors, text: app.searchIndex.text(for: details.id), items: items,
            cards: app.cards
        )
    }

    /// The rule sheet for the hint, prefilled from the letter.
    func ruleDraft(for item: LibraryItem, hint: RuleHint) -> RuleDraft? {
        guard let details = item.details else { return nil }
        return RuleDraft(letter: details, text: app.searchIndex.text(for: details.id), folder: hint.folder, tick: hint.tick)
    }

    /// The rules Suggest rules offers for the letter in `folder`. The search index and items are copied here and read
    /// off the main actor.
    func rulesFromLetter(for item: LibraryItem, in folder: FolderPath) async -> [RulesFromLetter.Proposal] {
        guard let details = item.details, let items = app.library?.items else { return [] }
        let index = app.searchIndex, doors = app.rules.rules + app.cardDoors, cards = app.cards
        return await Task.detached {
            let filed = items.compactMap { item -> (id: DocumentID, folder: String, tokens: Set<String>)? in
                guard item.status == .filed, let id = item.details?.id, let text = index.text(for: id) else { return nil }
                return (id, item.folder, RulesFromLetter.tokens(text))
            }
            return RulesFromLetter.proposals(
                details: details, text: index.text(for: details.id) ?? "", folder: folder, filed: filed, doors: doors, items: items, cards: cards
            )
        }.value
    }

    /// Where a letter filed or moved by hand this session came from.
    func placedFrom(_ item: LibraryItem) -> String? {
        item.details.flatMap { placedByHand[$0.id] }
    }

    // MARK: Rule ideas

    /// The ideas the Inbox card shows: none while Undo shows, or while Later hides them all.
    var cardIdeas: [RuleIdea] {
        let ideas = app.ruleIdeas
        guard undoOffer == nil, ideas.contains(where: { !laterIdeas.contains($0.id) }) else { return [] }
        return ideas
    }

    /// "letters from Kestrel", "letters to Example Ventures"; one: "letter from Kestrel".
    static func ideaLetters(_ idea: RuleIdea, one: Bool = false) -> String {
        let letters = one ? "letter" : "letters"
        return "\(letters) \(idea.kind == .from ? "from" : "to") \(idea.name)"
    }

    /// "Always put letters from Kestrel in Car?"
    static func ideaQuestion(_ idea: RuleIdea) -> String {
        "Always put \(ideaLetters(idea)) in \(idea.folder.display)?"
    }

    /// "4 letters from them are there already."
    static func ideaReason(_ idea: RuleIdea) -> String {
        "\(idea.count) letters \(idea.kind == .from ? "from" : "to") them are there already."
    }

    /// Adds the idea as a rule at the bottom; on the Inbox card, says what it does for a few seconds.
    /// `nil`, or why it couldn't be saved.
    @discardableResult
    func addIdea(_ idea: RuleIdea, fromCard: Bool) async -> String? {
        guard !isSavingIdea else { return nil }
        isSavingIdea = true
        defer { isSavingIdea = false }
        if let problem = await app.organize.saveRule(idea.rule) {
            if fromCard { app.notice = Notice(title: "Couldn't save the rule", message: problem) }
            return problem
        }
        guard fromCard else { return nil }
        let message = "Saved. Dom puts the next \(Self.ideaLetters(idea, one: true)) in \(idea.folder.display)."
        ideaSaved = message
        AccessibilityNotification.Announcement(message).post()
        Task {
            try? await Task.sleep(for: Self.undoDuration)
            if ideaSaved == message { ideaSaved = nil }
        }
        return nil
    }

    /// No thanks: Dom never offers this sender (or addressee) and folder again, on any device.
    func declineIdea(_ idea: RuleIdea) async {
        guard let folder = app.folder else { return }
        do {
            try RuleIdeaChoices.decline(idea.id, in: folder)
        } catch {
            app.notice = Notice(title: "Couldn't save that", message: "Check that iCloud Drive is on, then try again.")
        }
        await app.refresh()
    }

    /// Later: hides the card on this device until a new idea appears; Settings still lists them.
    func hideIdeasForNow() {
        laterIdeas = Set(app.ruleIdeas.map(\.id))
        app.defaults.set(Array(laterIdeas).sorted(), forKey: Self.laterIdeasKey)
    }

    // MARK: Recent folders

    private func remember(_ path: FolderPath) {
        recentFolders.remember(app.placement.place(path).path.path)
        app.defaults.set(recentFolders.paths, forKey: Self.recentFoldersKey)
    }

    func renameRecent(_ renames: [FolderRename]) {
        recentFolders.rename(renames)
        app.defaults.set(recentFolders.paths, forKey: Self.recentFoldersKey)
    }

    // MARK: Moving

    func fileAllAsSuggested() async {
        guard let folder = app.folder, !isFilingAll else { return }
        isFilingAll = true
        defer { isFilingAll = false }
        let items = fileableAsSuggested
        let filings = await Task.detached { Filer(folder: folder).fileAllAsSuggested(items) }.value
        await app.refresh()
        guard !filings.isEmpty else { return }
        app.filedCount += 1
        offerUndo(UndoOffer(filings: filings))
    }

    /// Moves a filed letter into another folder, making it when it is new; Undo puts it back.
    func move(_ item: LibraryItem, to path: FolderPath) async {
        guard let folder = app.folder else { return }
        switch await Task.detached(operation: { Result { try Filer(folder: folder).file(item, in: path) } }).value {
        case .success(let filing):
            app.filedCount += 1
            remember(path)
            if let id = item.details?.id { placedByHand[id] = item.folder }
            offerUndo(UndoOffer(filings: [filing], message: "Moved to \(path.name)"))
        case .failure(let error):
            app.notice = switch error as? FilerError {
            case .folderNameTooLong:
                Notice(title: "That folder name is too long", message: "Folder names can be up to \(FolderPath.maxNameLength) characters.")
            default:
                Notice(title: "Couldn't move this letter", message: "It's still in \(FolderPath.display(of: item.folder)). Pull down to refresh, then try again.")
            }
        }
        await app.refresh()
    }

    // MARK: Undo

    /// Also used by the card edits, so one toast shows the last change.
    func offerUndo(_ offer: UndoOffer) {
        undoOffer = offer
        AccessibilityNotification.Announcement(offer.message).post()
        Task {
            try? await Task.sleep(for: Self.undoDuration)
            if undoOffer?.id == offer.id { undoOffer = nil }
        }
    }

    func undoFiling() async {
        guard let folder = app.folder, let offer = undoOffer else { return }
        undoOffer = nil
        if let edit = offer.cardEdit {
            await app.cardEdits.undo(edit)
            return
        }
        if let answer = offer.numberAnswer {
            await app.cardQuestions.undo(answer)
            return
        }
        if let request = offer.fileRequest {
            await undoFileRequest(request, in: folder)
            return
        }
        if let forYou = offer.forYou {
            await app.details.undoForYou(forYou)
            return
        }
        if let tidy = offer.tidy {
            tidyStayed = [:]
            let stayed = await Task.detached { Tidier(folder: folder).undo(tidy) }.value
            if stayed > 0 {
                app.notice = Notice(
                    title: "Couldn't undo all of it",
                    message: "\(Self.letters(stayed)) stayed in \(tidy.to.display). You can move them back in Files."
                )
            }
            await app.refresh()
            return
        }
        // Letter by letter, so one that can't go back doesn't keep the others where they are.
        let filings = offer.filings
        let stayed = await Task.detached {
            let filer = Filer(folder: folder)
            return filings.filter { (try? filer.undo([$0])) == nil }.count
        }.value
        if stayed > 0 {
            app.notice = Notice(
                title: "Couldn't undo all of it", message: "\(Self.letters(stayed)) stayed where they are. You can move them back in Files."
            )
        }
        await app.refresh()
    }

    func dismissUndo() {
        undoOffer = nil
    }

    // MARK: Tidy up

    /// Moves the suggestion's letters on the owner's tap; Undo puts them and their labels back.
    /// Letters that stayed (name taken, move failed) are named on the card.
    func tidy(_ suggestion: TidySuggestion) async {
        guard let folder = app.folder, let items = app.library?.items, tidying == nil else { return }
        tidying = suggestion.id
        tidyStayed[suggestion.id] = nil
        defer { tidying = nil }
        let outcome = await Task.detached { () -> Result<TidyResult, Error> in
            Result { try Tidier(folder: folder).move(suggestion, items: items) }
        }.value
        switch outcome {
        case .success(let result):
            if !result.filings.isEmpty {
                app.filedCount += 1
                offerUndo(UndoOffer(tidy: result))
            }
            if result.left > 0 {
                let stayed = result.stayedMessage
                tidyStayed[suggestion.id] = stayed
                AccessibilityNotification.Announcement(stayed).post()
            } else if result.filings.isEmpty {
                app.notice = Notice(title: "Nothing was moved", message: "These letters changed meanwhile. Pull down to refresh.")
            }
        case .failure:
            app.notice = Notice(title: "Nothing was moved", message: "This tidy-up changed meanwhile. Pull down to refresh.")
        }
        await app.refresh()
    }

    private static func letters(_ count: Int) -> String {
        count == 1 ? "1 letter" : "\(count) letters"
    }
}
