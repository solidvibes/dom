import DomCore
import Foundation

/// Keeps one deadline reminder per letter in Dom's list in line with its facts, at the end of every pass. Dom Sorter
/// is the only writer. A reminder is made once per deadline, found again by its recorded ID (then by its
/// `dom://deadline/<id>` link), and completed once; never deleted.
struct DeadlineReminders {
    enum Step: Equatable {
        case none
        case complete(DeadlineReminder)
        case make(Deadline)
        case update(DeadlineReminder, Deadline)
    }

    /// The rules, in order, for one letter. `library` is every letter's details (Inbox included); `heldBack` from
    /// `heldBack(in:)`.
    static func step(for details: DocumentDetails, library: [DocumentDetails], heldBack: Set<DocumentID>, today: Day) -> Step {
        let recorded = details.deadlineReminder
        if recorded?.completed == true { return .none }
        if Replacement.replacedBy(details.id, among: library) != nil {
            return recorded.map(Step.complete) ?? .none
        }
        let next = details.facts.flatMap { Deadline.next(for: $0, today: today) }
        if let recorded, next == nil { return .complete(recorded) }
        if heldBack.contains(details.id) { return .none }
        guard let next else { return .none }
        guard let recorded else { return .make(next) }
        if recorded.deadline == next.day { return .none }
        return recorded.deadline < today ? .make(next) : .update(recorded, next)
    }

    /// Letters that get no new or moved reminder yet: the older letter of an unanswered suggestion, and every letter
    /// in a top folder that is being read again for facts.
    static func heldBack(in library: [DocumentDetails]) -> Set<DocumentID> {
        let readingAgain = Set(library.filter { $0.readFactsAgain != nil }.compactMap { FolderPath(path: $0.folder)?.top })
        let inReadingAgain = library.filter { FolderPath(path: $0.folder).map { readingAgain.contains($0.top) } ?? false }.map(\.id)
        let older = library.compactMap { Replacement.suggestion(for: $0, among: library)?.id }
        return Set(inReadingAgain + older)
    }

    struct Outcome: Equatable {
        /// The details each letter has after a step that changed something.
        var changed: [DocumentDetails] = []
        var failed: [DocumentID] = []
    }

    let store: DetailsStore
    let writer: ToDoWriting

    /// Access off → nothing done or recorded; tried on the next pass. A letter that fails is tried on the next pass.
    func run(library: [DocumentDetails], today: Day, now: Date) async -> Outcome {
        guard writer.access.reminders else { return Outcome() }
        let heldBack = Self.heldBack(in: library)
        var outcome = Outcome()
        for details in library where details.facts != nil || details.deadlineReminder != nil {
            do {
                if let changed = try await apply(Self.step(for: details, library: library, heldBack: heldBack, today: today), to: details, today: today, now: now) {
                    outcome.changed.append(changed)
                }
            } catch {
                outcome.failed.append(details.id)
            }
        }
        return outcome
    }

    private func apply(_ step: Step, to details: DocumentDetails, today: Day, now: Date) async throws -> DocumentDetails? {
        let recorded: DeadlineReminder
        switch step {
        case .none:
            return nil
        case .complete(let open):
            let item = DeadlineItem(
                id: details.id, title: "", dueDay: open.deadline, fileName: details.fileName,
                existing: ExternalItem(externalID: open.externalID)
            )
            guard try await writer.completeDeadlineReminder(item) else { return nil }
            recorded = DeadlineReminder(deadline: open.deadline, externalID: open.externalID, completed: true)
        case .make(let deadline):
            guard let item = Self.item(details, deadline, existing: nil, today: today),
                  let made = try await writer.saveDeadlineReminder(item, now: now)
            else { return nil }
            recorded = DeadlineReminder(deadline: deadline.day, externalID: made.externalID)
        case .update(let open, let deadline):
            guard let item = Self.item(details, deadline, existing: ExternalItem(externalID: open.externalID), today: today),
                  let updated = try await writer.updateDeadlineReminder(item, now: now)
            else { return nil }
            recorded = DeadlineReminder(deadline: deadline.day, externalID: updated.externalID)
        }
        // Read again just before the write, so fields other writers changed meanwhile are kept.
        guard var current = try store.read(details.id), current.deadlineReminder != recorded else { return nil }
        current.deadlineReminder = recorded
        try store.write(current)
        return current
    }

    private static func item(_ details: DocumentDetails, _ deadline: Deadline, existing: ExternalItem?, today: Day) -> DeadlineItem? {
        deadline.reminderDay(today: today).map {
            DeadlineItem(id: details.id, title: deadline.reminderTitle, dueDay: $0, fileName: details.fileName, existing: existing)
        }
    }
}
