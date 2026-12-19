import DomCore
import Foundation

/// The owner's doors and the card doors as they are now, read for each letter so a change on the iPhone counts on the
/// next one.
struct Doors: Sendable {
    let rules: SortingRules
    let cardDoors: [SortingRule]
    let walk: DoorWalk
    let numbers: CardNumbers
    let cards: [Card]
    let topics: TopicList
    /// From `DomFolder.folderPaths()`.
    let folders: [String]

    init(rules: SortingRules, cards: [Card], letters: [DocumentDetails], topics: TopicList, folders: [String]) {
        self.rules = rules
        self.cards = cards
        self.topics = topics
        self.folders = folders
        numbers = CardNumbers(cards: cards, letters: letters)
        cardDoors = CardDoors.doors(numbers: numbers, cards: cards, placement: FolderPlacement(folderPaths: folders, topics: topics))
        walk = DoorWalk(rules: rules, cardDoors: cardDoors, folders: folders)
    }

    /// The known number the letter labels: before the model without a company, after it with the model's sender.
    func known(in text: String, sender: String? = nil, senderFull: String? = nil) -> (shown: String, slot: NumberSlot)? {
        guard case .known(let shown, let slot) = numbers.reading(text: text, companies: NumberPlacement.companies(sender: sender, full: senderFull))
        else { return nil }
        return (shown, slot)
    }

    /// Before the model: only what is certain.
    func certain(text: String) -> (path: DoorWalk.Path, number: (shown: String, slot: NumberSlot)?) {
        let number = known(in: text)
        return (walk.walk(text: text, number: number?.slot, mode: .certain), number)
    }

    var fingerprint: String {
        rules.fingerprint(cardDoors: cardDoors)
    }
}

/// Applies the doors after the model: to a first read's answer, and to ready letters in Inbox when the doors changed.
/// For doors it changes only `suggestedFolder`, `suggestedByRule` and the suggestion tag; never renames, never asks
/// the full question again. Pause, iCloud waits and the log stay with the sorter: `run` returns what it wrote and what
/// failed.
struct RuleUpkeep {
    struct Outcome: Sendable {
        /// Every letter was checked; the doors count as applied.
        var complete = true
        /// The details as written, one per letter whose suggestion or mark changed.
        var written: [DocumentDetails] = []
        var waitingForICloud: [DocumentID] = []
        var failed: [(id: DocumentID, error: any Error)] = []
    }

    let folder: DomFolder
    let store: DetailsStore
    let reader: DocumentReading
    let timeout: TimeInterval
    let recordedURL: @Sendable (DocumentDetails) -> URL

    /// The doors walked on the model's answer, the model's pick followed only where no door fits: the folder the last
    /// door leads to (a topic asked for when the pick isn't a place inside it), its mark, and the actions of every door
    /// passed except the labels, which `labelled` adds after the number step. `model` is a local one, `nil` when there
    /// is none now: then no topic question, the door's folder stands.
    func apply(_ doors: Doors, to result: ReadResult, text: String, model: String?) async -> (result: ReadResult, path: DoorWalk.Path) {
        let path = Self.walk(doors, text: text, result: result)
        guard let target = Self.target(path, suggested: result.suggestedFolder, doors: doors) else { return (result, path) }
        let suggestion: String
        switch target {
        case .folder(let found):
            suggestion = found
        case .askTopic(let parent, let list):
            var topic: String?
            if let model {
                topic = await RuleSuggestion.askTopic(
                    TopicGuessRequest(topics: list, parent: parent, in: doors.topics), sender: result.sender, type: result.type,
                    subject: result.subject, text: text, reader: reader, model: model, timeout: timeout
                )
            }
            suggestion = RuleSuggestion.folder(topic, in: parent, folders: doors.folders)
        }
        var refiled = ModelAnswer.refiled(result, to: suggestion, employerArea: doors.topics.employerArea)
        refiled.suggestedByRule = Self.mark(of: path)
        return (Self.acted(refiled, by: path), path)
    }

    private static func walk(_ doors: Doors, text: String, result: ReadResult) -> DoorWalk.Path {
        let number = doors.known(in: text, sender: result.sender, senderFull: result.senderFull)
        let answer = DoorWalk.Answer(
            sender: result.sender, senderFull: result.senderFull, addressee: result.addressee, type: result.type, amount: result.amount,
            payment: result.payment, folder: result.suggestedFolder.flatMap(FolderPath.init(path:))
        )
        return doors.walk.walk(text: text, number: number?.slot, answer: answer)
    }

    /// Where the last door passed leads: a card door's folder as it is, as a number always decided; any other door's
    /// through `RuleSuggestion`. `nil` when no door was passed.
    private static func target(_ path: DoorWalk.Path, suggested: String?, doors: Doors) -> RuleSuggestion.Target? {
        guard let last = path.doors.last else { return nil }
        if last.isCardDoor { return .folder(last.folder.matched(in: doors.folders).path) }
        return RuleSuggestion.target(of: last.folder, suggested: suggested, topics: doors.topics, folders: doors.folders)
    }

    /// The last door passed, unless it is a card door: the number link shows that one.
    static func mark(of path: DoorWalk.Path) -> String? {
        path.doors.last.flatMap { $0.isCardDoor ? nil : $0.id }
    }

    /// Mark as paid (a "Pay …" to-do goes) and no reminder, from any door passed.
    static func acted(_ result: ReadResult, by path: DoorWalk.Path) -> ReadResult {
        var result = result
        if path.paid {
            result.payment = .paid
            if result.toDo?.lowercased().hasPrefix("pay ") == true { result.toDo = nil }
        }
        result.reminderOff = path.reminderOff
        return result
    }

    /// The passed doors' labels top-down before the letter's own, at most `LabelRules.maxCount`.
    static func labelled(_ result: ReadResult, by path: DoorWalk.Path) -> ReadResult {
        var labels = path.labels
        for label in result.labels where !labels.contains(where: { $0.caseInsensitiveCompare(label) == .orderedSame }) {
            labels.append(label)
        }
        var result = result
        result.labels = Array(labels.prefix(LabelRules.maxCount))
        return result
    }

    /// Each of `letters` (ready, in Inbox, oldest first) is walked again on its saved text and details, its suggestion
    /// as the model's pick: a door whose folder differs sets it (details read again right before the write, the folder
    /// tag moved while the file is in Inbox); a mark from a door no longer passed is dropped, the suggestion kept.
    /// - Parameters:
    ///   - isPaused: asked before each letter; `true` stops here, incomplete.
    ///   - mayAskTopic: `false` while a new scan waits: that letter's topic question is skipped, incomplete, and the
    ///     letters after it still get plain folders.
    ///   - model: the model to ask, or `nil` when there is none now; called only for a topic question.
    func run(
        _ doors: Doors, letters: [DocumentDetails], isPaused: @Sendable () async -> Bool,
        mayAskTopic: @Sendable () async -> Bool, model: @Sendable () async -> String?
    ) async -> Outcome {
        var outcome = Outcome()
        for details in letters {
            guard await !isPaused() else {
                outcome.complete = false
                break
            }
            let text: String
            switch store.savedText(for: details.id) {
            case .text(let saved):
                text = saved
            case .downloading:
                // Walked on an empty text its word and number doors would say no: walked once the text is here.
                outcome.complete = false
                continue
            case .none:
                text = ""
            }
            let path = doors.walk.walk(text: text, number: Self.linked(details), answer: DoorWalk.Answer(
                sender: details.sender, senderFull: details.senderFull, addressee: details.addressee, type: details.type,
                amount: details.amount, payment: details.payment, folder: details.suggestedFolder.flatMap(FolderPath.init(path:))
            ))
            let mark = Self.mark(of: path)
            // Already set by this door, at its folder or inside it: nothing to ask again.
            if let last = path.doors.last, mark == details.suggestedByRule, RuleSuggestion.isAtOrInside(details.suggestedFolder, last.folder) { continue }
            var suggestion = details.suggestedFolder
            if let target = Self.target(path, suggested: details.suggestedFolder, doors: doors) {
                switch target {
                case .folder(let found):
                    suggestion = found
                case .askTopic(let parent, let list):
                    guard await mayAskTopic(), let model = await model() else {
                        outcome.complete = false
                        continue
                    }
                    let topic = await RuleSuggestion.askTopic(
                        TopicGuessRequest(topics: list, parent: parent, in: doors.topics), sender: details.sender, type: details.type,
                        subject: details.subject, text: text, reader: reader, model: model, timeout: timeout
                    )
                    suggestion = RuleSuggestion.folder(topic, in: parent, folders: doors.folders)
                }
            }
            let sameFolder = suggestion?.lowercased() == details.suggestedFolder?.lowercased()
            guard !sameFolder || mark != details.suggestedByRule else { continue }
            do {
                guard var current = try store.read(details.id), current.state == .ready, current.folder == DomFolder.inboxName
                else { continue }
                let old = current.suggestedFolder
                if !sameFolder { current.suggestedFolder = suggestion }
                current.suggestedByRule = mark
                try store.write(current)
                outcome.written.append(current)
                #if os(macOS)
                let file = recordedURL(current)
                if !sameFolder, current.done.tagged, FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) {
                    if let old { try? SuggestionTag.remove(old, from: file) }
                    if let suggestion { try? SuggestionTag.add(suggestion, to: file) }
                }
                #endif
            } catch let waiting as DetailsStore.WaitingForICloud {
                outcome.waitingForICloud.append(waiting.id)
                outcome.complete = false
            } catch {
                outcome.failed.append((details.id, error))
                outcome.complete = false
            }
        }
        return outcome
    }

    /// The card section a letter is linked to; a card door fits by its card and section.
    private static func linked(_ details: DocumentDetails) -> NumberSlot? {
        guard let number = details.accountNumber, let card = number.card, let slot = number.slot else { return nil }
        return NumberSlot(card: card, topFolder: "", slot: slot, field: number.field ?? "")
    }
}
