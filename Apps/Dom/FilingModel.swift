import DomCore
import Foundation
import Observation
import SwiftUI

/// "Filed 3 letters" or "Moved to Apartment" with Undo, shown for 8 seconds.
struct UndoOffer: Identifiable {
    let id = UUID()
    let filings: [Filing]
    let message: String
    /// A tidy-up: Undo puts the letters and their labels back.
    var tidy: TidyResult?
    /// Replace or Keep both: Undo takes the answer back.
    var replacement: ReplacementAnswer?

    init(filings: [Filing], message: String? = nil) {
        self.filings = filings
        self.message = message ?? (filings.count == 1 ? "Filed 1 letter" : "Filed \(filings.count) letters")
    }

    init(tidy: TidyResult) {
        let count = tidy.filings.count
        self.init(filings: [], message: "Moved \(count == 1 ? "1 letter" : "\(count) letters") to \(tidy.to.display)")
        self.tidy = tidy
    }

    init(replacement: ReplacementAnswer) {
        self.init(filings: [], message: replacement.choice == .replace ? "Replaced" : "Kept both")
        self.replacement = replacement
    }
}

/// After filing a letter somewhere other than Dom's suggestion: "Always put letters from HKV in Car › Insurance?"
/// Once answered Always, `saved` says what the rule does now.
struct RuleOffer: Identifiable {
    let id = UUID()
    let details: DocumentDetails
    let sender: String
    let folder: FolderPath
    /// That sender's From rule, which Always changes instead of adding one.
    let existing: String?
    var saved: String?
}

/// Filing, moving and tidying letters with Undo, the rule offer after filing elsewhere, Replace or Keep both, and the
/// recent folders.
@MainActor
@Observable
final class FilingModel {
    static let undoDuration: Duration = .seconds(8)
    static let recentFoldersKey = "recentFolders"

    unowned let app: AppModel

    /// The last folders filed or moved into on this device.
    private(set) var recentFolders: RecentFolders
    /// The question after filing elsewhere; stays until answered or the next filing.
    private(set) var ruleOffer: RuleOffer?
    /// The tidy-up being moved now; every tidy-up card waits meanwhile.
    private(set) var tidying: TidySuggestion.ID?
    /// After a tidy-up where letters stayed: why, per suggestion, shown on its card.
    private(set) var tidyStayed: [TidySuggestion.ID: String] = [:]
    private(set) var undoOffer: UndoOffer?
    private(set) var isFilingAll = false

    init(app: AppModel) {
        self.app = app
        recentFolders = RecentFolders(app.defaults.stringArray(forKey: Self.recentFoldersKey) ?? [])
    }

    /// Ready letters "File all as suggested" would move.
    var fileableAsSuggested: [LibraryItem] {
        app.placement.fileableAsSuggested(app.library?.inbox ?? [])
    }

    func file(_ item: LibraryItem, in path: FolderPath) async -> Bool {
        guard let folder = app.folder else { return false }
        let offer = ruleOffer(for: item, filedIn: path)
        do {
            _ = try Filer(folder: folder).file(item, in: path)
        } catch {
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
        ruleOffer = offer
        let filed = "Filed in \(path.name)"
        AccessibilityNotification.Announcement(offer.map { "\(filed). \(Self.ruleQuestion($0))" } ?? filed).post()
        await app.refresh()
        return true
    }

    // MARK: Rule offer

    private func ruleOffer(for item: LibraryItem, filedIn path: FolderPath) -> RuleOffer? {
        guard let details = item.details, let check = app.placement.ruleOffer(for: item, filedIn: path, rules: app.rules) else { return nil }
        return RuleOffer(details: details, sender: check.sender, folder: check.folder, existing: check.existing)
    }

    /// "Always put letters from HKV in Car › Insurance?"
    static func ruleQuestion(_ offer: RuleOffer) -> String {
        "Always put letters from \(offer.sender) in \(offer.folder.display)?"
    }

    /// Always changes that sender's From rule, or adds one at the bottom, then says whether it wins for this letter.
    /// Just this once remembers nothing.
    func answerRuleOffer(always: Bool) async {
        guard let offer = ruleOffer else { return }
        guard always, let folder = app.folder else {
            ruleOffer = nil
            return
        }
        let store = RuleStore(folder: folder)
        let saved: SortingRule
        do {
            if let id = offer.existing, var rule = store.read().rule(id: id) {
                rule.folder = offer.folder
                saved = rule
                try store.update(rule)
            } else {
                saved = SortingRule(kind: .from, name: offer.sender, folder: offer.folder)
                try store.add(saved)
            }
        } catch {
            ruleOffer = nil
            app.notice = Notice(title: "Couldn't save the rule", message: "Try again from Settings.")
            return
        }
        let winner = store.read().firstMatch(
            sender: offer.details.sender, senderFull: offer.details.senderFull, addressee: offer.details.addressee,
            folders: app.library?.folderPaths ?? []
        )
        let message = switch winner {
        case let rule? where rule.id != saved.id:
            "Saved. Your rule “\(rule.title)” comes first for this letter. Change the order in Settings."
        default:
            "Saved. Dom puts the next letter from \(offer.sender) in \(offer.folder.display)."
        }
        var answered = offer
        answered.saved = message
        ruleOffer = answered
        AccessibilityNotification.Announcement(message).post()
        app.sortSoon()
        Task {
            try? await Task.sleep(for: Self.undoDuration)
            if ruleOffer?.id == offer.id { ruleOffer = nil }
        }
        await app.refresh()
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
        let filings = Filer(folder: folder).fileAllAsSuggested(fileableAsSuggested)
        await app.refresh()
        guard !filings.isEmpty else { return }
        app.filedCount += 1
        offerUndo(UndoOffer(filings: filings))
    }

    /// Moves a filed letter into another folder, making it when it is new; Undo puts it back.
    func move(_ item: LibraryItem, to path: FolderPath) async {
        guard let folder = app.folder else { return }
        do {
            let filing = try Filer(folder: folder).file(item, in: path)
            app.filedCount += 1
            remember(path)
            offerUndo(UndoOffer(filings: [filing], message: "Moved to \(path.name)"))
        } catch {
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

    private func offerUndo(_ offer: UndoOffer) {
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
        if let answer = offer.replacement {
            do {
                try DetailsEditor(folder: folder).undoReplacementAnswer(answer)
                app.sortSoon()
            } catch is DetailsStore.WaitingForICloud {
                app.notice = .waitingForICloud
            } catch {
                app.notice = Notice(title: "Couldn't undo", message: "Pull down to refresh, then try again.")
            }
            await app.refresh()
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
        do {
            try Filer(folder: folder).undo(offer.filings)
        } catch {
            app.notice = Notice(title: "Couldn't undo", message: "Some letters stayed in their folders. You can move them back in Files.")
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

    // MARK: Replacements

    /// Saves the answer on the newer letter (the old one is never touched); Undo takes it back, and Dom Sorter looks again
    /// at the old letter's deadline reminder.
    func answerReplacement(_ answer: ReplacementAnswer) async {
        guard let folder = app.folder else { return }
        do {
            if try DetailsEditor(folder: folder).answerReplacement(answer) == nil {
                app.notice = Notice(title: "Couldn't save the answer", message: "Pull down to refresh, then try again.")
            } else {
                offerUndo(UndoOffer(replacement: answer))
                app.sortSoon()
            }
        } catch is DetailsStore.WaitingForICloud {
            app.notice = .waitingForICloud
        } catch {
            app.notice = Notice(title: "Couldn't save the answer", message: "Pull down to refresh, then try again.")
        }
        await app.refresh()
    }
}
