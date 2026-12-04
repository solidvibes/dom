import Foundation

public enum TidierError: Error, Equatable {
    /// The old folder is no longer old (now a topic), or the topic is gone from its list: nothing was moved.
    /// (A rule or number card is checked letter by letter instead.)
    case suggestionChanged
}

/// One letter the tidy-up moved: enough to put it and its labels back.
public struct TidyFiling: Equatable, Sendable {
    public let filing: Filing
    /// The labels before the move and the ones Dom wrote; equal when the labels didn't change.
    public let labelsBefore: [String]?
    public let labelsAfter: [String]?
}

/// What a tidy-up did.
public struct TidyResult: Equatable, Sendable {
    public let from: FolderPath
    public let to: FolderPath
    /// Only the letters that moved, for `Tidier.undo`.
    public var filings: [TidyFiling] = []
    /// Letters that stayed in `from`: the move failed or their name was taken in `to`.
    public var left = 0
    /// Of `left`, the letters whose name is already used in `to`.
    public var nameTaken = 0
    /// Letters no longer filed in `from` (moved, refiled, guessed again or no longer ruled meanwhile): not touched, not counted.
    /// Also a letter whose file moved but whose details couldn't be written; Dom Sorter puts them right.
    public var skipped = 0

    /// "Moved 3 of 4 letters. 1 stayed in Car › Kestrel because a file with the same name is already in Car › Insurance."
    public var stayedMessage: String {
        let moved = filings.count
        let start = moved == 0
            ? "\(Self.letters(left)) stayed in \(from.display)"
            : "Moved \(moved) of \(Self.letters(moved + left)). \(left) stayed in \(from.display)"
        let why = switch (nameTaken, left) {
        case (0, _): "."
        case (1, 1): " because a file with the same name is already in \(to.display)."
        case let (taken, left) where taken == left: " because files with the same names are already in \(to.display)."
        case (1, _): ". 1 has the same name as a file already in \(to.display)."
        case let (taken, _): ". \(taken) have the same names as files already in \(to.display)."
        }
        return start + why
    }

    private static func letters(_ count: Int) -> String {
        count == 1 ? "1 letter" : "\(count) letters"
    }
}

/// Moves the letters of a tidy-up suggestion into their topic folder (or a To rule's or a number's folder), on the
/// owner's tap only, through `Filer`. Everything is checked again at the moment of the move; a rule card's letters
/// only while their rule is still the first that fits and the guess is unchanged; a number card's letters only while
/// their guess is unchanged, the cards know the same numbers and the card still puts them in that folder. Rule and
/// number cards add no label. Never replaces a file: a letter whose name is taken in the topic folder stays. Never
/// deletes anything; the old folder stays, even when empty.
public struct Tidier {
    public let folder: DomFolder
    private let store: DetailsStore

    public init(folder: DomFolder) {
        self.folder = folder
        store = DetailsStore(folder: folder)
    }

    /// `items` are the library's items, to find each letter's file.
    public func move(_ suggestion: TidySuggestion, items: [LibraryItem]) throws -> TidyResult {
        let folders = try folder.folderPaths()
        let topics = TopicStore(folder: folder).read()
        let guesses = TidyGuesses.read(in: folder)
        let from = suggestion.from
        let to: FolderPath
        let label: String?
        let stillGoes: (DocumentDetails) -> Bool
        switch suggestion.reason {
        case .oldFolder:
            guard let target = TidyPlan.target(
                for: TidyGuess(folder: from.path, topic: suggestion.to.name, list: ""), from: from, topics: topics, folders: folders
            ), target.path.caseInsensitiveCompare(suggestion.to.path) == .orderedSame
            else { throw TidierError.suggestionChanged }
            to = target
            label = LabelRules.clean(from.name, folders: folders)
            stillGoes = { details in
                guard let guess = guesses[details.id], guess.folder == from.path else { return false }
                return TidyPlan.target(for: guess, from: from, topics: topics, folders: folders) == target
            }
        case .toRule:
            let rules = RuleStore(folder: folder).read()
            to = suggestion.to.matched(in: folders)
            label = nil
            stillGoes = { details in
                guard let target = TidyPlan.ruleTarget(for: details, guess: guesses[rule: details.id], rules: rules, topics: topics, folders: folders)
                else { return false }
                return target.to.path.caseInsensitiveCompare(to.path) == .orderedSame
            }
        case .number(let card, let slot, _, _):
            let cards = CardStore(folder: folder).cards()
            let placement = FolderPlacement(folderPaths: folders, topics: topics)
            let numbers = CardNumbers(cards: cards, letters: []).fingerprint
            to = suggestion.to.matched(in: folders)
            label = nil
            stillGoes = { details in
                guard let target = TidyPlan.numberTarget(
                    for: details, guess: guesses[number: details.id], cards: cards, placement: placement, numbers: numbers
                ) else { return false }
                return target.card.id == card && target.slot == slot && target.to.path.caseInsensitiveCompare(to.path) == .orderedSame
            }
        }

        let filer = Filer(folder: folder)
        var result = TidyResult(from: from, to: to)
        for id in suggestion.ids {
            guard let item = items.first(where: { $0.details?.id == id }),
                  let details = try? store.read(id), details.state == .filed,
                  details.folder == from.path, item.folder == from.path, details.fileName == item.fileName,
                  Self.exists(item.url), stillGoes(details)
            else {
                result.skipped += 1
                continue
            }
            let current = LibraryItem(
                url: item.url, folder: item.folder, fileName: item.fileName, isPlaceholder: item.isPlaceholder, details: details
            )
            if Self.isTaken(item.fileName, in: to.url(in: folder)) {
                result.left += 1
                result.nameTaken += 1
                continue
            }
            let filing: Filing
            do {
                filing = try filer.file(current, in: to)
            } catch {
                // The file moved but its details couldn't follow: it didn't stay; Dom Sorter puts its details right.
                if Self.exists(item.url) { result.left += 1 } else { result.skipped += 1 }
                continue
            }
            let labels = try? addLabel(label, to: id, at: filing.to)
            result.filings.append(TidyFiling(filing: filing, labelsBefore: labels?.before, labelsAfter: labels?.after))
        }
        return result
    }

    /// Puts each moved letter back (never replacing) and, when its labels are still what the tidy-up wrote, its labels.
    /// Goes on past a letter that can't go back. Returns how many stayed in the topic folder.
    public func undo(_ result: TidyResult) -> Int {
        let filer = Filer(folder: folder)
        var stayed = 0
        for moved in result.filings {
            let filing = moved.filing
            try? filer.undo([filing])
            guard let details = try? store.read(filing.id), details.folder == filing.folderBefore,
                  details.state == filing.stateBefore
            else {
                stayed += 1
                continue
            }
            if moved.labelsAfter != moved.labelsBefore, details.labels == moved.labelsAfter {
                let back = filing.from.deletingLastPathComponent().appending(path: details.fileName, directoryHint: .notDirectory)
                try? writeLabels(moved.labelsBefore, for: filing.id, at: back)
            }
        }
        return stayed
    }

    /// The old folder's name first in the labels (an existing one in another case moves to the front), at most 3.
    private func addLabel(_ label: String?, to id: DocumentID, at url: URL) throws -> (before: [String]?, after: [String]?)? {
        guard let details = try store.read(id) else { return nil }
        let before = details.labels
        guard let label else { return (before, before) }
        let existing = before ?? []
        let first = existing.first { $0.caseInsensitiveCompare(label) == .orderedSame } ?? label
        let after = Array(([first] + existing.filter { $0.caseInsensitiveCompare(label) != .orderedSame }).prefix(LabelRules.maxCount))
        guard after != existing else { return (before, before) }
        try writeLabels(after, for: id, at: url)
        return (before, after)
    }

    private func writeLabels(_ labels: [String]?, for id: DocumentID, at url: URL) throws {
        guard var details = try store.read(id) else { return }
        details.labels = labels?.isEmpty == false ? labels : nil
        #if os(macOS)
        if let written = try? LabelTags.mirror(details, at: url) {
            details.labelTags = written.isEmpty ? nil : written
        }
        #endif
        try store.write(details)
    }

    /// A file or iCloud placeholder in `folderURL` with this name, ignoring case, so a case-sensitive disk can't end
    /// up with two names iCloud would see as one.
    private static func isTaken(_ name: String, in folderURL: URL) -> Bool {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folderURL.path(percentEncoded: false))) ?? []
        let placeholder = ".\(name).icloud"
        return names.contains {
            $0.caseInsensitiveCompare(name) == .orderedSame || $0.caseInsensitiveCompare(placeholder) == .orderedSame
        }
    }

    /// The file or its iCloud placeholder.
    private static func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
            || FileManager.default.fileExists(atPath: CloudPlaceholder.placeholderURL(for: url).path(percentEncoded: false))
    }
}
