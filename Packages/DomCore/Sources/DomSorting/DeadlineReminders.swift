import DomCore
import Foundation

/// Keeps Dom's deadline reminders in line with the cards, at the end of every pass. The reader is the only writer.
/// One reminder per deadline field of a section, recorded in the card's companion and found by its recorded ID (then
/// by its `dom://card/<id>/<slot>` link): made once, moved when the deadline moves, ticked done (never deleted) when
/// it goes away or the card is past. An old letter reminder is only ever ticked done, and only once its letter was read
/// for cards and a card reminder takes its place, made right after in the same pass: its letter's values sit in a
/// section that makes a deadline, or a card in its top folder has a deadline on the same day. Any other stays open. Nothing is made, moved or ticked in a top folder whose letters still wait to be read for cards.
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

    /// Top folders whose cards are still being filled: a letter there waits to be read for cards, or an old letter
    /// reminder is open from a letter not read for cards yet.
    static func frozen(in library: [DocumentDetails], cardsSince: Date) -> Set<String> {
        Set(library.filter { details in
            CardsWaiting.isWaiting(details, cardsSince: cardsSince)
                || details.deadlineReminder.map { $0.completed != true && details.cardsRead == nil } == true
        }.map { FolderPath(path: $0.folder)?.top ?? DomFolder.inboxName })
    }

    /// What replaces old letter reminders: the letters whose values sit (now or in history) in a section of a current
    /// card that makes a deadline, and each top folder's deadline days.
    struct Replacements {
        var letters: Set<DocumentID> = []
        var days: [String: Set<Day>] = [:]

        init(_ cards: [Card], today: Day) {
            for card in cards where card.status.isCurrent {
                for slot in card.slots {
                    let deadlines = Deadline.next(card: card, slot: slot, today: today)
                    guard !deadlines.isEmpty else { continue }
                    days[card.topFolder, default: []].formUnion(deadlines.values.map(\.day))
                    guard let sources = slot.sources else { continue }
                    letters.formUnion(sources.fields.values.compactMap(\.letter?.id))
                    letters.formUnion(sources.history.compactMap(\.letter?.id))
                }
            }
        }

        func replace(_ details: DocumentDetails, _ open: DeadlineReminder, top: String) -> Bool {
            details.cardsRead != nil && (letters.contains(details.id) || days[top]?.contains(open.deadline) == true)
        }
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
    func run(library: [DocumentDetails], cards: [Card], cardsSince: Date, today: Day, now: Date) async -> Outcome {
        guard writer.access.reminders else { return Outcome() }
        var frozen = Self.frozen(in: library, cardsSince: cardsSince)
        let replacements = Replacements(cards, today: today)
        var outcome = Outcome()
        for details in library {
            guard let open = details.deadlineReminder, open.completed != true, let top = FolderPath(path: details.folder)?.top,
                  !frozen.contains(top), replacements.replace(details, open, top: top)
            else { continue }
            // Until it is ticked, the card makes no reminder next to it.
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
        for card in cards where !frozen.contains(card.topFolder) {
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
