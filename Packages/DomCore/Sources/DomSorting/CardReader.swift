import DomCore
import Foundation

/// Reads a filed letter for the cards of its top folder: question 1 picks the card and section, question 2 that
/// section's values (or the facts the owner fixed on the letter before cards), then `CardFiller` decides and
/// `CardStore` writes, re-reading the card right before. Never renames, moves or tags a letter. Pause,
/// `SorterBlocked` and the log stay with the sorter: each step returns its failed calls and what it wrote.
struct CardReader {
    enum Text {
        case text(String)
        case notHere
        case unreadable
    }

    /// One question's end: the value (`nil`: none this time), or Ollama away; each failed call is kept for the log.
    struct Asked<Value: Sendable>: Sendable {
        var value: Value?
        var ollamaAway = false
        var failedCalls: [any Error] = []
    }

    enum Result: Equatable, Sendable {
        /// Card and section filled; `madeMe` when it was a person folder's first card.
        case filled(CardID, section: String, madeMe: Bool)
        case asked
        case nothing
        /// The card can't be written by this Dom (its companion is from a newer one); the letter counts as read.
        case notWritable
        /// Not downloaded or not where its details say yet, or a card in its top folder isn't: a later pass.
        case notHere
        case noText
    }

    struct Ended: Sendable {
        var result: Result
        /// The details as written; `nil` when nothing changed.
        var written: DocumentDetails?
        var ollamaAway = false
        var failedCalls: [any Error] = []
    }

    let folder: DomFolder
    let store: DetailsStore
    let cards: CardStore
    let reader: DocumentReading
    let textReader: TextReading
    let timeout: TimeInterval
    let recordedURL: @Sendable (DocumentDetails) -> URL

    /// The text kept in `.dom/text/`, else read from the PDF.
    func text(of details: DocumentDetails) async -> Text {
        if let kept = try? String(contentsOf: folder.textURL(for: details.id), encoding: .utf8), !kept.isEmpty {
            return .text(kept)
        }
        let url = recordedURL(details)
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return .notHere }
        guard let read = try? await textReader.read(pdfAt: url) else { return .unreadable }
        return .text(read.text)
    }

    /// One filed letter. Ollama away ends with `ollamaAway` and writes nothing; every other end marks the letter
    /// `cardsRead` and clears the Read folder again request it started with. A card waiting for iCloud throws
    /// `CardStore.WaitingForICloud`, leaving the letter for a later pass.
    func read(_ details: DocumentDetails, model: String, today: Day, now: Date) async throws -> Ended {
        let asked = details.readCardsAgain
        guard let top = FolderPath(path: details.folder)?.top, top != DomFolder.inboxName else {
            return try end(details.id, asked: asked, .nothing, now: now)
        }
        // A card still on its way from iCloud would be missed: a letter could fill the wrong car or make a second Me.
        if cards.waitsForCard(inTopFolder: top) { return Ended(result: .notHere) }
        let folderCards = cards.cards(inTopFolder: top)
        let rules = RuleStore(folder: folder).read()
        let kind = CardStore.kind(ofTopFolder: top, cards: folderCards, rules: rules, addressee: details.addressee)
        guard !folderCards.isEmpty || kind != nil else { return try end(details.id, asked: asked, .nothing, now: now) }

        let letterText: String
        switch await text(of: details) {
        case .text(let found): letterText = found
        case .notHere: return Ended(result: .notHere)
        case .unreadable: return try end(details.id, asked: asked, .noText, now: now)
        }

        let pickRequest = CardPickRequest(topFolder: top, cards: folderCards, kind: kind, today: today)
        let picked = await ask(pickRequest.systemPrompt, pickRequest.userMessage(text: letterText), pickRequest.schema, model: model,
                               retry: pickRequest.retryMessage) { try CardAnswer.pick($0, request: pickRequest) }
        var failed = picked.failedCalls
        if picked.ollamaAway { return Ended(result: .nothing, ollamaAway: true, failedCalls: failed) }
        guard let pick = picked.value, pick.card != .none, let heading = pick.section else {
            return try end(details.id, asked: asked, .nothing, now: now, failedCalls: failed)
        }

        var pickedCard: Card?
        if case .card(let id) = pick.card { pickedCard = folderCards.first { $0.id == id } }
        let fieldsRequest = Self.fieldsRequest(heading: heading, card: pickedCard, cards: folderCards, kind: kind, today: today)
        let found: CardAnswer.Fields
        if details.factsEdited == true, let facts = details.facts {
            found = CardAnswer.fields(from: facts, request: fieldsRequest)
        } else {
            let answered = await ask(fieldsRequest.systemPrompt, fieldsRequest.userMessage(text: letterText), fieldsRequest.schema,
                                     model: model, retry: fieldsRequest.retryMessage) {
                try CardAnswer.fields($0, request: fieldsRequest, letter: letterText)
            }
            failed += answered.failedCalls
            if answered.ollamaAway { return Ended(result: .nothing, ollamaAway: true, failedCalls: failed) }
            found = answered.value ?? CardAnswer.Fields()
        }
        guard !found.isEmpty else { return try end(details.id, asked: asked, .nothing, now: now, failedCalls: failed) }

        let letter = CardLetter(details: details)
        let reading = { (card: Card?) in
            CardReading(letter: letter, slot: Self.slot(for: heading, on: card), values: found.values, identity: found.identity)
        }
        let companyTitle = CardStore.companyRule(ofTopFolder: top, rules: rules, addressee: details.addressee)?.name
        switch CardFiller.decide(pick: pick.card, reading: reading(pickedCard), kind: kind, cards: folderCards, companyTitle: companyTitle) {
        case .fill(let id):
            let filled: Card?
            do {
                filled = try cards.update(id, { CardFiller.fill($0, with: reading($0), now: now) })
            } catch is CardStore.NotWritable {
                // A companion from a newer Dom stays unwritable until this reader is updated: asking the model again
                // every pass would change nothing. Read folder again fills it then.
                return try end(details.id, asked: asked, .notWritable, now: now, failedCalls: failed)
            }
            guard filled != nil else { return Ended(result: .nothing, failedCalls: failed) }
            return try end(details.id, asked: asked, .filled(id, section: Self.sectionKey(heading), madeMe: false), now: now, failedCalls: failed)
        case .makeFirst(let title):
            let first = try cards.create(kind: kind == .company ? .company : .person, title: title, inTopFolder: top)
            try cards.write(CardFiller.fill(first, with: reading(first), now: now))
            return try end(details.id, asked: asked, .filled(first.id, section: Self.sectionKey(heading), madeMe: true), now: now, failedCalls: failed)
        case .ask(var question):
            question.slot = Self.slot(for: heading, on: nil)
            return try end(details.id, asked: asked, .asked, now: now, failedCalls: failed, question: question)
        case .nothing:
            return try end(details.id, asked: asked, .nothing, now: now, failedCalls: failed)
        }
    }

    /// A waiting question whose identity now matches a card (made by another answer or by hand) is filled into that
    /// card and cleared. `nil` when nothing matched.
    func applyQuestion(_ details: DocumentDetails, now: Date) throws -> (written: DocumentDetails, card: CardID)? {
        guard let question = details.cardQuestion, let top = FolderPath(path: details.folder)?.top,
              let card = CardFiller.card(matching: question, in: cards.cards(inTopFolder: top))
        else { return nil }
        let reading = question.reading(for: CardLetter(details: details))
        guard try cards.update(card.id, { CardFiller.fill($0, with: reading, now: now) }) != nil,
              var current = try store.read(details.id), current.cardQuestion == question
        else { return nil }
        current.cardQuestion = nil
        try store.write(current)
        return (current, card.id)
    }

    /// The labels the model is asked for: the picked card's section as written, else the first card that has the
    /// heading, else the catalogue section's.
    static func fieldsRequest(heading: String, card: Card?, cards: [Card], kind: CardKind?, today: Day) -> CardFieldsRequest {
        let sectionHeading = heading.hasSuffix(CardPickRequest.another) ? String(heading.dropLast(CardPickRequest.another.count)) : heading
        let matches = { (slot: CardSlot) in slot.heading.caseInsensitiveCompare(sectionHeading) == .orderedSame }
        let onCard = (card?.slots.first(where: matches)) ?? cards.lazy.compactMap { $0.slots.first(where: matches) }.first
        let catalogue = CardSections.section(named: sectionHeading)
            ?? CardSections.section(named: sectionHeading.components(separatedBy: CardFile.instanceSeparator)[0].trimmingCharacters(in: .whitespaces))
        let section = onCard == nil ? catalogue : onCard?.section
        let labels = onCard.map { $0.file.fields.map { $0.label } } ?? catalogue?.fields.map { $0.label } ?? []
        let about = card?.title ?? kind.map { "a new \($0.noun)" } ?? "a card"
        return CardFieldsRequest(heading: sectionHeading, about: about, section: section, labels: labels, kind: kind, today: today)
    }

    /// The slot a picked heading fills on a card: the card's own section with that heading, else the catalogue key
    /// (a repeatable section's instance is then picked by its identity), else `own·<heading>`.
    static func slot(for heading: String, on card: Card?) -> String {
        if !heading.hasSuffix(CardPickRequest.another),
           let slot = card?.slots.first(where: { $0.heading.caseInsensitiveCompare(heading) == .orderedSame }) {
            return slot.id
        }
        let key = sectionKey(heading)
        return key == "own" ? "own·\(Card.normalised(heading))" : key
    }

    /// The catalogue key of a heading (an instance's too), else `own`: never the owner's own heading, so it may be
    /// logged.
    static func sectionKey(_ heading: String) -> String {
        let name = heading.hasSuffix(CardPickRequest.another) ? String(heading.dropLast(CardPickRequest.another.count)) : heading
        let base = name.components(separatedBy: CardFile.instanceSeparator)[0].trimmingCharacters(in: .whitespaces)
        return CardSections.section(named: name)?.key ?? CardSections.section(named: base)?.key ?? "own"
    }

    /// Marks the letter read for cards, read again just before the write: `cardsRead`, the question (or none), and
    /// the Read folder again request this step picked up cleared (a newer one stays).
    private func end(
        _ id: DocumentID, asked: Date?, _ result: Result, now: Date, failedCalls: [any Error] = [],
        question: CardQuestion? = nil
    ) throws -> Ended {
        guard var current = try store.read(id) else { return Ended(result: result, failedCalls: failedCalls) }
        let before = current
        current.cardsRead = now
        current.cardQuestion = question
        if current.readCardsAgain == asked { current.readCardsAgain = nil }
        guard current != before else { return Ended(result: result, failedCalls: failedCalls) }
        try store.write(current)
        return Ended(result: result, written: current, failedCalls: failedCalls)
    }

    /// An answer that doesn't check out is asked once more; `nil` after a second failure or a timeout.
    private func ask<Value: Sendable>(
        _ system: String, _ user: String, _ schema: JSONValue, model: String, retry: (String) -> String,
        validate: (String) throws -> Value
    ) async -> Asked<Value> {
        var asked = Asked<Value>()
        var messages: [ChatMessage] = [.system(system), .user(user)]
        for _ in 1...Sorter.maxAttempts {
            let answer: String
            do {
                answer = try await reader.answer(model: model, messages: messages, format: schema, timeout: timeout)
            } catch OllamaError.unreachable {
                asked.ollamaAway = true
                return asked
            } catch OllamaError.timeout {
                return asked
            } catch {
                asked.failedCalls.append(error)
                continue
            }
            do {
                asked.value = try validate(answer)
                return asked
            } catch {
                messages += [.assistant(answer), .user(retry((error as? CardAnswerError)?.problem ?? "the answer is not valid"))]
            }
        }
        return asked
    }
}
