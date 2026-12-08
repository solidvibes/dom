import DomCore
import Foundation

/// Keeps the guesses the apps offer as a tidy-up in `.dom/tidy.json`. First, without the model, for each filed letter
/// whose account number links it to a card's section placed elsewhere, where that puts it (`numberGuesses`); such a
/// letter (linked at all) gets no rule or topic guess. Then, for each filed letter a To rule puts elsewhere, where it
/// goes (`ruleGuesses`); a letter read before Dom knew addressees gets one small addressee question, only when a To
/// rule's name is in its saved text. Then a topic folder for each filed letter that sits in an old
/// folder (`Car/Kestrel`). Moves nothing: no document is moved, renamed or tagged, no details file is written; the
/// only file written is `tidy.json`. The model is asked about at most `limit` letters per run (the sorter runs it at
/// most every 10 minutes). Nothing is logged here; the caller logs counts.
struct TidyUpkeep {
    static let limit = 20

    struct Outcome: Equatable {
        /// Letters that got a topic.
        var guessed = 0
        /// Letters the model said no topic fits.
        var none = 0
        /// Letters with no answer this time; they are tried again after a restart.
        var failed = 0
        /// Guesses dropped because their letter left that folder, or no rule puts it elsewhere any more.
        var pruned = 0
        /// Rule guesses written or changed.
        var ruled = 0
        /// Number guesses written or changed.
        var numbered = 0
        /// Left early: a new scan was waiting, or the sorter was paused, or a call timed out.
        var stopped = false
        /// There was work but Ollama or its model didn't answer; nothing was asked.
        var waitingForModel = false
    }

    /// The link a filed letter's text gave, kept in memory with what the cards knew then, so its text is matched
    /// again only when the cards' numbers change or the reader starts again.
    struct NumberCheck: Equatable, Sendable {
        let numbers: String
        let link: NumberSlot?
    }

    private struct Candidate {
        let details: DocumentDetails
        let parent: FolderPath
        let topics: [String]
        let list: String
    }

    /// One run's state: the guesses so far, the outcome, how many letters the model was asked about, the model.
    private struct Run {
        var guesses: TidyGuesses
        var outcome = Outcome()
        var asked = 0
        var model: String??
        /// Set when the run must end now (stop asked, timeout, Ollama gone).
        var over = false
    }

    private enum Answer<Value> {
        case value(Value)
        /// No usable answer for this letter; the next one is tried.
        case failed
    }

    let folder: DomFolder
    let store: DetailsStore
    let reader: DocumentReading

    /// - Parameters:
    ///   - model: the model to ask, or `nil` when Ollama doesn't answer; called only when there is something to ask.
    ///   - failed: letters that got no answer earlier; skipped, and added to when a letter gets none.
    ///   - checked: the links found in letters' texts so far (in memory only).
    ///   - shouldStop: asked before each letter the model is asked about; `true` ends the run, so a new scan never
    ///     waits behind the guesses.
    func run(
        model: @Sendable () async -> String?, timeout: TimeInterval, failed: inout Set<DocumentID>,
        checked: inout [DocumentID: NumberCheck], shouldStop: @Sendable () async -> Bool
    ) async throws -> Outcome {
        let details = try store.all()
        let topics = TopicStore(folder: folder).read()
        let folders = try folder.folderPaths()
        let rules = RuleStore(folder: folder).read()
        let before = TidyGuesses.read(in: folder)
        var run = Run(guesses: before)

        let filed = Dictionary(details.filter { $0.state == .filed }.map { ($0.id, $0.folder) }, uniquingKeysWith: { first, _ in first })
        run.guesses.prune { id, guess in filed[id] == guess.folder }
        run.guesses.pruneRules { id, guess in filed[id] == guess.folder }
        run.guesses.pruneNumbers { id, guess in filed[id] == guess.folder }
        run.outcome.pruned = before.guesses.count - run.guesses.guesses.count + before.ruleGuesses.count - run.guesses.ruleGuesses.count
            + before.numberGuesses.count - run.guesses.numberGuesses.count

        let numbered = numberStep(details, topics: topics, folders: folders, run: &run, checked: &checked)
        let topicsBefore = run.guesses.guesses.count + run.guesses.ruleGuesses.count
        run.guesses.prune { id, _ in !numbered.contains(id) }
        run.guesses.pruneRules { id, _ in !numbered.contains(id) }
        run.outcome.pruned += topicsBefore - run.guesses.guesses.count - run.guesses.ruleGuesses.count

        let letters = details
            .filter { $0.state == .filed && !failed.contains($0.id) && !numbered.contains($0.id) }
            .sorted { ($0.folder, $0.addedAt) < ($1.folder, $1.addedAt) }
        await ruleStep(
            letters, rules: rules, topics: topics, folders: folders, run: &run, failed: &failed,
            model: model, timeout: timeout, shouldStop: shouldStop
        )
        if !run.over {
            let work = candidates(letters, topics: topics, folders: folders, guesses: run.guesses, failed: failed)
            for candidate in work {
                guard run.asked < Self.limit, let model = await modelName(&run, model) else { break }
                guard await startAsking(&run, shouldStop: shouldStop) else { break }
                let request = TopicGuessRequest(topics: candidate.topics, parent: candidate.parent, in: topics)
                let answer = await ask(
                    system: request.systemPrompt, user: request.userMessage(
                        sender: candidate.details.sender, type: candidate.details.type, subject: candidate.details.subject,
                        text: text(candidate.details.id)
                    ),
                    format: request.schema, retry: request.retryMessage, validate: request.validate,
                    id: candidate.details.id, model: model, timeout: timeout, run: &run, failed: &failed
                )
                if run.over { break }
                guard case .value(let topic) = answer else { continue }
                run.guesses[candidate.details.id] = TidyGuess(folder: candidate.details.folder, topic: topic, list: candidate.list)
                if topic == nil { run.outcome.none += 1 } else { run.outcome.guessed += 1 }
            }
        }
        if run.guesses != before { try run.guesses.write(in: folder) }
        return run.outcome
    }

    // MARK: Numbers

    /// For each filed letter that didn't say None of these: its link (the details', else what its saved text gives,
    /// counted as the reader counts), and where that section puts it. A guess when that folder doesn't hold the
    /// letter. Returns the letters with a link.
    private func numberStep(
        _ details: [DocumentDetails], topics: TopicList, folders: [String], run: inout Run, checked: inout [DocumentID: NumberCheck]
    ) -> Set<DocumentID> {
        let cards = CardStore(folder: folder).cards()
        let numbers = CardNumbers(cards: cards, letters: details)
        let fingerprint = numbers.fingerprint
        let placement = FolderPlacement(folderPaths: folders, topics: topics)
        var linked = Set<DocumentID>()
        for letter in details where letter.state == .filed && letter.folder != DomFolder.inboxName {
            var guess: NumberGuess?
            if letter.accountNumber?.ignored != true,
               let link = link(of: letter, numbers: numbers, fingerprint: fingerprint, checked: &checked),
               let card = cards.first(where: { $0.id == link.card }), card.slot(link.slot) != nil {
                linked.insert(letter.id)
                if let to = NumberPlacement.folder(card: card, slot: link.slot, placement: placement),
                   let from = FolderPath(path: letter.folder), !to.contains(from) {
                    guess = NumberGuess(folder: letter.folder, to: to.path, card: card.id, slot: link.slot, numbers: fingerprint)
                }
            }
            guard run.guesses[number: letter.id] != guess else { continue }
            if guess == nil { run.outcome.pruned += 1 } else { run.outcome.numbered += 1 }
            run.guesses[number: letter.id] = guess
        }
        return linked
    }

    private func link(
        of letter: DocumentDetails, numbers: CardNumbers, fingerprint: String, checked: inout [DocumentID: NumberCheck]
    ) -> (card: CardID, slot: String)? {
        if let card = letter.accountNumber?.card, let slot = letter.accountNumber?.slot { return (card, slot) }
        if let check = checked[letter.id], check.numbers == fingerprint { return check.link.map { ($0.card, $0.slot) } }
        // A text not readable now (not downloaded yet) is tried again next run.
        guard let text = text(letter.id) else { return nil }
        var link: NumberSlot?
        if case .known(_, let slot) = numbers.reading(text: text, companies: NumberPlacement.companies(sender: letter.sender, full: letter.senderFull)) {
            link = slot
        }
        checked[letter.id] = NumberCheck(numbers: fingerprint, link: link)
        return link.map { ($0.card, $0.slot) }
    }

    // MARK: To rules

    /// For each filed letter: its addressee (details, else the rule guess, else one question when a To rule's name is
    /// in its text and it wasn't asked with these rules), then the first matching rule. A To rule whose folder doesn't
    /// hold the letter gives its target (with the topic question for an area or employer folder). `to: nil` is kept
    /// only when the addressee came from a question, so it isn't asked again.
    private func ruleStep(
        _ letters: [DocumentDetails], rules: SortingRules, topics: TopicList, folders: [String], run: inout Run,
        failed: inout Set<DocumentID>, model: @Sendable () async -> String?, timeout: TimeInterval,
        shouldStop: @Sendable () async -> Bool
    ) async {
        let toRules = rules.toRules.filter { $0.isTopOnDisk(folders) }
        guard !toRules.isEmpty else {
            run.outcome.pruned += run.guesses.ruleGuesses.count
            run.guesses.pruneRules { _, _ in false }
            return
        }
        let fingerprint = rules.fingerprint
        let none = TidyGuesses.listHash([])
        for details in letters {
            guard let from = FolderPath(path: details.folder) else { continue }
            let previous = run.guesses[rule: details.id]
            var addressee = details.addressee ?? previous?.addressee
            var counted = false
            if addressee == nil {
                if previous?.rules == fingerprint { continue }
                guard let text = text(details.id), toRules.contains(where: { $0.fits(text) }) else {
                    set(nil, for: details.id, run: &run)
                    continue
                }
                guard run.asked < Self.limit, let model = await modelName(&run, model) else { continue }
                guard await startAsking(&run, shouldStop: shouldStop) else { return }
                counted = true
                let request = AddresseeRequest()
                let answer = await ask(
                    system: request.systemPrompt, user: request.userMessage(text: text), format: request.schema,
                    retry: request.retryMessage, validate: request.validate,
                    id: details.id, model: model, timeout: timeout, run: &run, failed: &failed
                )
                if run.over { return }
                guard case .value(let name) = answer else { continue }
                addressee = name
            }
            let fromQuestion = details.addressee == nil
            guard let rule = rules.firstMatch(sender: details.sender, senderFull: details.senderFull, addressee: addressee, folders: folders),
                  rule.fromOrTo?.kind == .to, !rule.folder.matched(in: folders).contains(from)
            else {
                let kept = fromQuestion ? RuleGuess(folder: details.folder, rules: fingerprint, list: none, addressee: addressee, to: nil) : nil
                set(kept, for: details.id, run: &run)
                continue
            }
            switch RuleSuggestion.target(of: rule.folder, suggested: nil, topics: topics, folders: folders) {
            case .folder(let path):
                set(RuleGuess(folder: details.folder, rules: fingerprint, list: none, addressee: addressee, to: path), for: details.id, run: &run)
            case .askTopic(let parent, let choices):
                let list = TidyGuesses.listHash(choices)
                if let previous, previous.rules == fingerprint, previous.list == list, previous.addressee == addressee,
                   previous.to.flatMap(FolderPath.init(path:)).map(parent.contains) == true {
                    continue
                }
                if !counted {
                    guard run.asked < Self.limit, await modelName(&run, model) != nil else { continue }
                    guard await startAsking(&run, shouldStop: shouldStop) else { return }
                }
                guard case .some(.some(let model)) = run.model else { continue }
                let request = TopicGuessRequest(topics: choices, parent: parent, in: topics)
                let answer = await ask(
                    system: request.systemPrompt,
                    user: request.userMessage(sender: details.sender, type: details.type, subject: details.subject, text: text(details.id)),
                    format: request.schema, retry: request.retryMessage, validate: request.validate,
                    id: details.id, model: model, timeout: timeout, run: &run, failed: &failed
                )
                if run.over { return }
                guard case .value(let topic) = answer else { continue }
                let to = RuleSuggestion.folder(topic, in: parent, folders: folders)
                set(RuleGuess(folder: details.folder, rules: fingerprint, list: list, addressee: addressee, to: to), for: details.id, run: &run)
            }
        }
    }

    private func set(_ guess: RuleGuess?, for id: DocumentID, run: inout Run) {
        guard run.guesses[rule: id] != guess else { return }
        if guess == nil { run.outcome.pruned += 1 } else { run.outcome.ruled += 1 }
        run.guesses[rule: id] = guess
    }

    // MARK: Old folders

    /// Filed letters in an old folder whose area has topics, with no guess yet for that folder and that topic list,
    /// and no rule guess moving them elsewhere.
    private func candidates(
        _ letters: [DocumentDetails], topics: TopicList, folders: [String], guesses: TidyGuesses, failed: Set<DocumentID>
    ) -> [Candidate] {
        letters.compactMap { details -> Candidate? in
            guard !failed.contains(details.id), guesses[rule: details.id]?.to == nil,
                  let path = FolderPath(path: details.folder), topics.isOldFolder(path, folders: folders),
                  case let parent = topics.isEmployerArea(path.top) ? path.prefix(2) : path.prefix(1),
                  let choices = topics.topics(in: parent), !choices.isEmpty
            else { return nil }
            let list = TidyGuesses.listHash(choices)
            if let guess = guesses[details.id], guess.folder == details.folder, guess.list == list { return nil }
            return Candidate(details: details, parent: parent, topics: choices, list: list)
        }
    }

    // MARK: Asking

    /// The model, asked for once per run; `nil` (and `waitingForModel`) when Ollama doesn't answer.
    private func modelName(_ run: inout Run, _ model: @Sendable () async -> String?) async -> String? {
        if run.model == nil { run.model = .some(await model()) }
        guard case .some(.some(let name)) = run.model else {
            run.outcome.waitingForModel = true
            return nil
        }
        return name
    }

    /// Before the model is asked about a letter: `false` (and the run ends) when a stop was asked for.
    private func startAsking(_ run: inout Run, shouldStop: @Sendable () async -> Bool) async -> Bool {
        if await shouldStop() {
            run.outcome.stopped = true
            run.over = true
            return false
        }
        run.asked += 1
        return true
    }

    /// One question, with one retry for an answer that doesn't check out. Ollama gone or a timeout ends the run.
    private func ask<Value>(
        system: String, user: String, format: JSONValue, retry: (String) -> String, validate: (String) throws -> Value,
        id: DocumentID, model: String, timeout: TimeInterval, run: inout Run, failed: inout Set<DocumentID>
    ) async -> Answer<Value> {
        var messages: [ChatMessage] = [.system(system), .user(user)]
        for attempt in 1...2 {
            let answer: String
            do {
                answer = try await reader.answer(model: model, messages: messages, format: format, timeout: timeout)
            } catch OllamaError.unreachable {
                run.outcome.waitingForModel = true
                run.over = true
                return .failed
            } catch OllamaError.timeout {
                failed.insert(id)
                run.outcome.failed += 1
                run.outcome.stopped = true
                run.over = true
                return .failed
            } catch {
                break
            }
            do {
                return .value(try validate(answer))
            } catch let error as ModelAnswerError {
                if attempt == 1 { messages += [.assistant(answer), .user(retry(error.problem))] }
            } catch {
                break
            }
        }
        failed.insert(id)
        run.outcome.failed += 1
        return .failed
    }

    private func text(_ id: DocumentID) -> String? {
        try? String(contentsOf: folder.textURL(for: id), encoding: .utf8)
    }
}
