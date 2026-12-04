import DomCore
import Foundation

/// The number step after the model's answer: a labelled account number on the letter that a card knows links the
/// letter to that card's section (suggestion, labels, no question); one no card knows asks once, with Dom's best
/// guess picked; otherwise the letter is read as before. A number outranks the rules. Never logs or stores more of
/// a number than the details' `accountNumber`. Pause, iCloud waits and the log stay with the sorter.
struct NumberReader {
    enum Outcome: String, Sendable {
        case known, asking, none
    }

    struct Read: Sendable {
        var result: ReadResult
        var outcome: Outcome
    }

    struct Linking: Sendable {
        /// The details as written, one per letter that gained a link or lost its question.
        var written: [DocumentDetails] = []
        var waitingForICloud: [DocumentID] = []
        var failed: [(id: DocumentID, error: any Error)] = []
    }

    let folder: DomFolder
    let store: DetailsStore
    let cards: CardStore
    let asker: CardReader
    let recordedURL: @Sendable (DocumentDetails) -> URL

    // MARK: First read and Read again

    /// `letters` are every letter's details (the ignored numbers and the links come from them). Only a letter in
    /// Inbox gets a question; a filed one only a link. Ollama away: the same-company fallback, the letter still read.
    /// `firstStep` is the number the first step found (`FirstSort.number`): taken as is, never ranked again with
    /// the company.
    func read(
        _ result: ReadResult, text: String, letters: [DocumentDetails], inInbox: Bool, model: String, today: Day,
        firstStep: (shown: String, slot: NumberSlot)? = nil
    ) async -> Read {
        let allCards = cards.cards()
        if let firstStep, let card = allCards.first(where: { $0.id == firstStep.slot.card }) {
            var linked = place(result, card: card, slot: firstStep.slot.slot)
            linked.accountNumber = AccountNumber(
                shown: firstStep.shown, field: firstStep.slot.field, card: firstStep.slot.card, slot: firstStep.slot.slot
            )
            return Read(result: linked, outcome: .known)
        }
        let numbers = CardNumbers(cards: allCards, letters: letters)
        switch numbers.reading(text: text, companies: NumberPlacement.companies(sender: result.sender, full: result.senderFull)) {
        case .known(let shown, let slot):
            guard let card = allCards.first(where: { $0.id == slot.card }) else { break }
            var linked = place(result, card: card, slot: slot.slot)
            linked.accountNumber = AccountNumber(shown: shown, field: slot.field, card: slot.card, slot: slot.slot)
            return Read(result: linked, outcome: .known)
        case .new(let new) where inInbox:
            let guess = await guess(for: new, result: result, cards: allCards, text: text, model: model, today: today)
            // A bare labelled number (no section of its company) asks only when the guess landed on a fitting section.
            guard guess != nil || !new.sameCompany.isEmpty else { break }
            var asking = result
            if let guess, let card = allCards.first(where: { $0.id == guess.card }) { asking = place(result, card: card, slot: guess.slot) }
            asking.accountNumber = AccountNumber(
                shown: new.shown, field: new.kind.fields[0], guess: guess.map { AccountNumber.Guess(card: $0.card, slot: $0.slot) }
            )
            return Read(result: asking, outcome: .asking)
        default:
            break
        }
        return Read(result: result, outcome: .none)
    }

    /// The card pick question over the cards of the answer's top folder, taken when it picks an existing card and
    /// a section on it that this kind of number may fill; else the first same-company section in that top folder.
    private func guess(for new: NewNumber, result: ReadResult, cards allCards: [Card], text: String, model: String, today: Day) async -> NumberSlot? {
        if let preset = new.guess { return preset }
        let top = result.suggestedFolder.flatMap(FolderPath.init(path:))?.top
        if let top, let picked = await picked(new.kind, top: top, cards: allCards, text: text, model: model, today: today) { return picked }
        return new.sameCompany.first { $0.topFolder == top }
    }

    private func picked(_ kind: AccountNumberKind, top: String, cards allCards: [Card], text: String, model: String, today: Day) async -> NumberSlot? {
        let inTop = allCards.filter { $0.topFolder == top }
        func fits(_ slot: CardSlot) -> Bool { slot.section?.numberField.map(kind.fields.contains) ?? false }
        guard inTop.contains(where: { $0.slots.contains(where: fits) }) else { return nil }
        let note = FolderPath([top]).flatMap(TopicStore(folder: folder).read().note(for:))
        let request = CardPickRequest(topFolder: top, topFolderNote: note, cards: inTop, kind: nil, today: today)
        let asked = await asker.ask(
            request.systemPrompt, request.userMessage(text: text), request.schema, model: model, retry: request.retryMessage
        ) { try CardAnswer.pick($0, request: request) }
        guard let answer = asked.value, case .card(let id) = answer.card, let heading = answer.section,
              let card = inTop.first(where: { $0.id == id }),
              let slot = card.slots.first(where: { $0.heading.caseInsensitiveCompare(heading) == .orderedSame }), fits(slot),
              let field = slot.section?.numberField
        else { return nil }
        return NumberSlot(card: card.id, topFolder: card.topFolder, slot: slot.id, field: field)
    }

    // MARK: Waiting questions

    /// Ready Inbox letters with an open question are looked at again against the cards, from their saved text and
    /// without the model: a number that now links gets the link, suggestion, labels and folder tag; one that is now
    /// ignored loses its question.
    func linkWaiting(_ letters: [DocumentDetails]) -> Linking {
        var outcome = Linking()
        let waiting = letters.filter { $0.state == .ready && $0.folder == DomFolder.inboxName && $0.accountNumber?.isOpen == true }
        guard !waiting.isEmpty else { return outcome }
        let allCards = cards.cards()
        var all = letters
        for details in waiting {
            guard let number = details.accountNumber,
                  let text = try? String(contentsOf: folder.textURL(for: details.id), encoding: .utf8)
            else { continue }
            let numbers = CardNumbers(cards: allCards, letters: all)
            var change: ((inout DocumentDetails) -> Void)?
            if numbers.isIgnored(number.normalised) {
                change = { $0.accountNumber?.guess = nil; $0.accountNumber?.ignored = true }
            } else if case .known(let shown, let slot) = numbers.reading(
                text: text, companies: NumberPlacement.companies(sender: details.sender, full: details.senderFull)
            ), let card = allCards.first(where: { $0.id == slot.card }) {
                let placed = placed(card: card, slot: slot.slot, company: NumberPlacement.company(sender: details.sender, full: details.senderFull))
                change = {
                    $0.accountNumber = AccountNumber(shown: shown, field: slot.field, card: slot.card, slot: slot.slot)
                    if let folder = placed.folder { $0.suggestedFolder = folder }
                    $0.suggestedByRule = nil
                    $0.labels = placed.labels.isEmpty ? nil : placed.labels
                }
            }
            guard let change else { continue }
            do {
                guard var current = try store.read(details.id), current.state == .ready, current.folder == DomFolder.inboxName,
                      current.accountNumber?.isOpen == true
                else { continue }
                let old = current.suggestedFolder
                change(&current)
                try store.write(current)
                outcome.written.append(current)
                if let index = all.firstIndex(where: { $0.id == current.id }) { all[index] = current }
                let file = recordedURL(current)
                if current.suggestedFolder != old, current.done.tagged, FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) {
                    if let old { try? SuggestionTag.remove(old, from: file) }
                    if let new = current.suggestedFolder { try? SuggestionTag.add(new, to: file) }
                }
            } catch let waiting as DetailsStore.WaitingForICloud {
                outcome.waitingForICloud.append(waiting.id)
            } catch {
                outcome.failed.append((details.id, error))
            }
        }
        return outcome
    }

    // MARK: Filing request

    /// A letter the owner asked to file into `path`: a number request links its card's section (`link`) with its
    /// labels; any other number on the letter, known elsewhere or new, is ignored ("filed elsewhere"), so neither a
    /// question nor a Tidy up card second-guesses the tap. A link whose section puts letters into `path` stands.
    static func filedOnRequest(
        _ details: inout DocumentDetails, link: (card: Card, slot: String)?, into path: FolderPath, numbers: CardNumbers,
        cards: [Card], text: String?, placement: FolderPlacement
    ) {
        let company = NumberPlacement.company(sender: details.sender, full: details.senderFull)
        if let link, let field = link.card.slot(link.slot)?.section?.numberField,
           let shown = shown(of: link, current: details.accountNumber, numbers: numbers, text: text) {
            details.accountNumber = AccountNumber(shown: shown, field: field, card: link.card.id, slot: link.slot)
            details.labels = NumberPlacement.labels(card: link.card, slot: link.slot, company: company, folders: placement.folderPaths)
            return
        }
        guard let number = details.accountNumber, number.card != nil || number.isOpen else { return }
        if let id = number.card, let slot = number.slot, let card = cards.first(where: { $0.id == id }),
           NumberPlacement.folder(card: card, slot: slot, placement: placement)?.path.caseInsensitiveCompare(path.path) == .orderedSame {
            return
        }
        details.accountNumber = AccountNumber(shown: number.shown, field: number.field, ignored: true)
        if number.card != nil {
            let labels = LabelRules.cleaned([company].compactMap(\.self), folders: placement.folderPaths)
            details.labels = labels.isEmpty ? nil : labels
        }
    }

    /// The number of the requested section as the letter shows it: the letter's own link, else a number of that
    /// section in its text, else the section's number line.
    private static func shown(of link: (card: Card, slot: String), current: AccountNumber?, numbers: CardNumbers, text: String?) -> String? {
        if let current, current.card == link.card.id, current.slot == link.slot { return current.shown }
        let entries = numbers.entries.filter { $0.slot.card == link.card.id && $0.slot.slot == link.slot }
        let present = text.map { Set(AccountNumbers.matches(Array(Set(entries.map(\.normalised))), in: $0)) } ?? []
        return (entries.first { present.contains($0.normalised) } ?? entries.first)?.shown
    }

    // MARK: Placement

    /// The folder and the three fixed labels a section gives its letters.
    private func placed(card: Card, slot: String, company: String?) -> (folder: String?, labels: [String]) {
        let folders = (try? folder.folderPaths()) ?? []
        let placement = FolderPlacement(folderPaths: folders, topics: TopicStore(folder: folder).read())
        return (
            NumberPlacement.folder(card: card, slot: slot, placement: placement)?.path,
            NumberPlacement.labels(card: card, slot: slot, company: company, folders: folders)
        )
    }

    /// The answer sent to the card's folder (payment rules applied again) with its fixed labels, no rule mark.
    private func place(_ result: ReadResult, card: Card, slot: String) -> ReadResult {
        let placed = placed(card: card, slot: slot, company: NumberPlacement.company(sender: result.sender, full: result.senderFull))
        var result = result
        if let folder = placed.folder {
            result = ModelAnswer.refiled(result, to: folder, employerArea: TopicStore(folder: self.folder).read().employerArea)
        }
        result.suggestedByRule = nil
        result.labels = placed.labels
        return result
    }
}
