import DomCore
import Foundation

/// Keeps Dom's deadline reminders in line with the cards, at the end of every pass. The reader is the only writer.
/// One reminder per deadline field of a section, recorded in the card's companion and found by its recorded ID (then
/// by its `dom://card/<id>/<slot>` link): made once, moved when the deadline moves, ticked done (never deleted) when
/// it goes away or the card is past. Old letter reminders are only ever ticked done, once their letter was read for
/// cards and its top folder isn't read again any more, and before any card reminder there is made, so two open
/// reminders for one deadline never exist.
struct DeadlineReminders {
    enum Step: Equatable {
        case none
        case complete(CardSources.SlotReminder)
        case make(Deadline)
        case update(CardSources.SlotReminder, Deadline)
    }

    /// The rules, in order, for one deadline field.
    static func step(recorded: CardSources.SlotReminder?, next: Deadline?, today: Day) -> Step {
        if let recorded, recorded.completed == true {
            guard let next, next.day != recorded.deadline else { return .none }
            return .make(next)
        }
        guard let next else { return recorded.map(Step.complete) ?? .none }
        guard let recorded else { return .make(next) }
        if recorded.deadline == next.day { return .none }
        return recorded.deadline < today ? .make(next) : .update(recorded, next)
    }

    /// Top folders where letters still wait for Read folder again: their cards are still being filled.
    static func readingAgain(in library: [DocumentDetails]) -> Set<String> {
        Set(library.filter { $0.readCardsAgain != nil }.compactMap { FolderPath(path: $0.folder)?.top })
    }

    /// An old letter's open reminder is ticked done once the letter was read for cards and its top folder isn't read
    /// again any more.
    static func mayComplete(_ details: DocumentDetails, readingAgain: Set<String>) -> Bool {
        guard details.cardsRead != nil, let top = FolderPath(path: details.folder)?.top else { return false }
        return !readingAgain.contains(top)
    }

    struct Outcome {
        /// The details of each old letter whose reminder was ticked done.
        var completedLetters: [DocumentDetails] = []
        /// Each card section whose reminder records changed: card and section key.
        var sections: [(card: CardID, section: String)] = []
        var failedLetters: [DocumentID] = []
        var failedCards: [(card: CardID, error: any Error)] = []
    }

    let store: DetailsStore
    let cardStore: CardStore
    let writer: ToDoWriting

    /// Access off → nothing done or recorded; tried on the next pass. What fails is tried on the next pass.
    func run(library: [DocumentDetails], cards: [Card], today: Day, now: Date) async -> Outcome {
        guard writer.access.reminders else { return Outcome() }
        let readingAgain = Self.readingAgain(in: library)
        var outcome = Outcome()
        // Top folders with an old letter reminder still open: no card reminder is made there yet.
        var frozen: Set<String> = []
        for details in library {
            guard let open = details.deadlineReminder, open.completed != true else { continue }
            let top = FolderPath(path: details.folder)?.top ?? DomFolder.inboxName
            guard Self.mayComplete(details, readingAgain: readingAgain) else {
                frozen.insert(top)
                continue
            }
            do {
                if let completed = try await complete(open, of: details) {
                    outcome.completedLetters.append(completed)
                } else {
                    frozen.insert(top)
                }
            } catch {
                frozen.insert(top)
                outcome.failedLetters.append(details.id)
            }
        }
        for card in cards where !readingAgain.contains(card.topFolder) && !frozen.contains(card.topFolder) {
            do {
                outcome.sections += try await run(card, today: today, now: now)
            } catch {
                outcome.failedCards.append((card.id, error))
            }
        }
        return outcome
    }

    /// Ticks an old letter's reminder done by its own link and records it on the letter; `nil` when nothing changed.
    private func complete(_ open: DeadlineReminder, of details: DocumentDetails) async throws -> DocumentDetails? {
        let item = DeadlineItem(
            link: DomLink.deadlineURL(for: details.id), title: "", dueDay: open.deadline, label: details.fileName,
            existing: ExternalItem(externalID: open.externalID)
        )
        guard try await writer.completeDeadlineReminder(item) else { return nil }
        // Read again just before the write, so fields other writers changed meanwhile are kept.
        guard var current = try store.read(details.id), current.deadlineReminder?.completed != true else { return nil }
        current.deadlineReminder = DeadlineReminder(deadline: open.deadline, externalID: open.externalID, completed: true)
        try store.write(current)
        return current
    }

    /// Every deadline field of every section, and open reminders of sections no longer on the card. The records are
    /// written into the companion, the card read again just before.
    private func run(_ card: Card, today: Day, now: Date) async throws -> [(card: CardID, section: String)] {
        var records: [(slot: String, field: String, reminder: CardSources.SlotReminder)] = []
        var sections: Set<String> = []
        let onCard = card.slots
        for slot in onCard {
            let next = Deadline.next(card: card, slot: slot, today: today)
            let fields = Set((slot.section?.deadlines.map(\.field) ?? []) + (slot.sources?.reminders.keys.map(\.self) ?? []))
            for field in fields.sorted() {
                let step = Self.step(recorded: slot.sources?.reminders[field], next: next[field], today: today)
                guard let reminder = try await apply(step, card: card, slot: slot.id, today: today, now: now) else { continue }
                records.append((slot.id, field, reminder))
                sections.insert(slot.section?.key ?? "own")
            }
        }
        for (slotID, slot) in card.sources.slots.sorted(by: { $0.key < $1.key }) where !onCard.contains(where: { $0.id == slotID }) {
            for (field, recorded) in slot.reminders.sorted(by: { $0.key < $1.key }) {
                let step = Self.step(recorded: recorded, next: nil, today: today)
                guard let reminder = try await apply(step, card: card, slot: slotID, today: today, now: now) else { continue }
                records.append((slotID, field, reminder))
                sections.insert(slotID.components(separatedBy: "·")[0])
            }
        }
        guard !records.isEmpty else { return [] }
        try cardStore.update(card.id) { read in
            var current = read
            for record in records {
                var slot = current.sources.slots[record.slot] ?? CardSources.Slot(updated: now)
                slot.reminders[record.field] = record.reminder
                slot.updated = now
                current.sources.slots[record.slot] = slot
            }
            return current
        }
        return sections.sorted().map { (card.id, $0) }
    }

    private func apply(_ step: Step, card: Card, slot: String, today: Day, now: Date) async throws -> CardSources.SlotReminder? {
        let link = DomLink.cardURL(for: card.id, slot: slot)
        switch step {
        case .none:
            return nil
        case .complete(let open):
            let item = DeadlineItem(link: link, title: "", dueDay: open.deadline, label: card.title, existing: ExternalItem(externalID: open.externalID))
            guard try await writer.completeDeadlineReminder(item) else { return nil }
            return CardSources.SlotReminder(deadline: open.deadline, externalID: open.externalID, completed: true)
        case .make(let deadline):
            guard let item = Self.item(link, card, deadline, existing: nil, today: today),
                  let made = try await writer.saveDeadlineReminder(item, now: now)
            else { return nil }
            return CardSources.SlotReminder(deadline: deadline.day, externalID: made.externalID)
        case .update(let open, let deadline):
            guard let item = Self.item(link, card, deadline, existing: ExternalItem(externalID: open.externalID), today: today),
                  let updated = try await writer.updateDeadlineReminder(item, now: now)
            else { return nil }
            return CardSources.SlotReminder(deadline: deadline.day, externalID: updated.externalID)
        }
    }

    private static func item(_ link: URL, _ card: Card, _ deadline: Deadline, existing: ExternalItem?, today: Day) -> DeadlineItem? {
        deadline.reminderDay(today: today).map {
            DeadlineItem(link: link, title: deadline.reminderTitle, dueDay: $0, label: card.title, existing: existing)
        }
    }
}
