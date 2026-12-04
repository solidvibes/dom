import DomCore
import Foundation

/// Applies the sorting rules: to a first read's answer, and to ready letters in Inbox when the rules changed (not
/// those a number decides). For rules it changes only `suggestedFolder`, `suggestedByRule` and the suggestion tag;
/// never renames, never asks the full question again. Pause, iCloud waits and the log stay with the sorter: `run`
/// returns what it wrote and what failed.
struct RuleUpkeep {
    struct Outcome: Sendable {
        /// Every letter was checked; the rules count as applied.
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

    /// The first rule that fits sets the suggestion, whatever the model picked; the model's sender and addressee are
    /// what it matches.
    func apply(
        _ rules: SortingRules, to result: ReadResult, topics: TopicList, folders: [String], text: String, model: String
    ) async -> ReadResult {
        guard let rule = rules.firstMatch(sender: result.sender, senderFull: result.senderFull, addressee: result.addressee, folders: folders)
        else { return result }
        let suggestion: String
        switch RuleSuggestion.target(of: rule, suggested: result.suggestedFolder, topics: topics, folders: folders) {
        case .folder(let path):
            suggestion = path
        case .askTopic(let parent, let list):
            let topic = await RuleSuggestion.askTopic(
                TopicGuessRequest(topics: list, parent: parent, in: topics), sender: result.sender, type: result.type, subject: result.subject, text: text,
                reader: reader, model: model, timeout: timeout
            )
            suggestion = RuleSuggestion.folder(topic, in: parent, folders: folders)
        }
        var refiled = ModelAnswer.refiled(result, to: suggestion, employerArea: topics.employerArea)
        refiled.suggestedByRule = rule.id
        return refiled
    }

    /// Each of `letters` (ready, in Inbox, oldest first) is checked once: a rule whose suggestion differs sets it
    /// (details read again right before the write, the folder tag moved while the file is in Inbox); a mark from a
    /// rule that no longer fits is dropped, the suggestion kept.
    /// - Parameters:
    ///   - isPaused: asked before each letter; `true` stops here, incomplete.
    ///   - mayAskTopic: `false` while a new scan waits: that letter's topic question is skipped, incomplete, and the
    ///     letters after it still get plain folder rules.
    ///   - model: the model to ask, or `nil` when there is none now; called only for a topic question.
    func run(
        _ rules: SortingRules, letters: [DocumentDetails], folders: [String], isPaused: @Sendable () async -> Bool,
        mayAskTopic: @Sendable () async -> Bool, model: @Sendable () async -> String?
    ) async -> Outcome {
        let topics = TopicStore(folder: folder).read()
        var outcome = Outcome()
        for details in letters {
            guard await !isPaused() else {
                outcome.complete = false
                break
            }
            // A number decides before a rule: linked letters and open questions are left alone.
            if let number = details.accountNumber, number.card != nil || number.isOpen { continue }
            var suggestion = details.suggestedFolder
            let rule = rules.firstMatch(sender: details.sender, senderFull: details.senderFull, addressee: details.addressee, folders: folders)
            if let rule {
                // Already set by this rule, at its folder or inside it: nothing to ask again.
                if details.suggestedByRule == rule.id, RuleSuggestion.isAtOrInside(details.suggestedFolder, rule.folder) { continue }
                switch RuleSuggestion.target(of: rule, suggested: details.suggestedFolder, topics: topics, folders: folders) {
                case .folder(let path):
                    suggestion = path
                case .askTopic(let parent, let list):
                    guard await mayAskTopic(), let model = await model() else {
                        outcome.complete = false
                        continue
                    }
                    let text = try? String(contentsOf: folder.textURL(for: details.id), encoding: .utf8)
                    let topic = await RuleSuggestion.askTopic(
                        TopicGuessRequest(topics: list, parent: parent, in: topics), sender: details.sender, type: details.type, subject: details.subject, text: text,
                        reader: reader, model: model, timeout: timeout
                    )
                    suggestion = RuleSuggestion.folder(topic, in: parent, folders: folders)
                }
            }
            let sameFolder = suggestion?.lowercased() == details.suggestedFolder?.lowercased()
            guard !sameFolder || rule?.id != details.suggestedByRule else { continue }
            do {
                guard var current = try store.read(details.id), current.state == .ready, current.folder == DomFolder.inboxName
                else { continue }
                let old = current.suggestedFolder
                if !sameFolder { current.suggestedFolder = suggestion }
                current.suggestedByRule = rule?.id
                try store.write(current)
                outcome.written.append(current)
                let file = recordedURL(current)
                if !sameFolder, current.done.tagged, FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) {
                    if let old { try? SuggestionTag.remove(old, from: file) }
                    if let suggestion { try? SuggestionTag.add(suggestion, to: file) }
                }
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
}
