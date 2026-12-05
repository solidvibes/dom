import Foundation

/// Which filed letters still wait to be read for cards. The reader holds card reminders back in their top folder; the
/// folder home offers Read folder again for the old ones.
public enum CardsWaiting {
    /// Out of Inbox and filed, with no full Read again waiting, and not held by "Not for you?".
    public static func isFiled(_ details: DocumentDetails) -> Bool {
        details.state == .filed && details.folder != DomFolder.inboxName && details.readAgain == nil && !details.isHeld
    }

    /// The reader reads it for cards by itself: filed, and asked by Read folder again or filed since `cardsSince` and
    /// not read yet. A request on a letter no longer filed waits for it to be filed again, holding nothing back.
    public static func isWaiting(_ details: DocumentDetails, cardsSince: Date) -> Bool {
        isFiled(details) && (details.readCardsAgain != nil || details.cardsRead == nil && details.addedAt >= cardsSince)
    }

    /// Filed before cards and never read for them: only Read folder again fills cards from it. Before the reader set
    /// `cardsSince`, every filed letter not read for cards counts.
    public static func isOld(_ details: DocumentDetails, cardsSince: Date?) -> Bool {
        isFiled(details) && details.cardsRead == nil && details.readCardsAgain == nil
            && details.addedAt < (cardsSince ?? .distantFuture)
    }
}

/// A folder home, worked out from the top folder's cards and the folder's letters: current cards, past ones under
/// Earlier, questions to answer, deadlines coming up, and what Read folder again would do. A subfolder shows the cards
/// that sit in it or hold a value from one of its letters.
public struct CardsHome: Equatable, Sendable {
    /// Where a section's shown values come from.
    public enum Source: Equatable, Sendable {
        /// The newest letter behind them; `nil` when that letter is no longer known.
        case letter(CardLetter?)
        /// Typed by the owner.
        case owner
        case notKnown
    }

    /// One section on a card's summary: "Insurance · Allianz · €1,212.00 · from Allianz renewal, Nov 2026".
    public struct Row: Identifiable, Equatable, Sendable {
        /// The slot ID.
        public let id: String
        public let heading: String
        /// The section's summary fields that are set, in order.
        public let values: [CardField]
        public let source: Source
        /// The soonest deadline the summary doesn't show already: "Cancel by 30 Nov 2027".
        public let deadline: RowDeadline?
    }

    public struct RowDeadline: Equatable, Sendable {
        public let rule: CardDeadlineRule
        public let day: Day
    }

    public struct Thing: Identifiable, Equatable, Sendable {
        public let id: CardID
        /// "VW Golf" of "VW Golf · K-AB 1234".
        public let title: String
        /// "K-AB 1234 · 2019": the rest of the title and the year of first registration.
        public let subtitle: String?
        public let status: CardStatus
        public let rows: [Row]
    }

    /// "New car: BMW 320d · B-CD 567?": letters with the same identity, newest letter's question.
    public struct Question: Identifiable, Equatable, Sendable {
        public let id: String
        public let question: CardQuestion
        /// Oldest first.
        public let letters: [DocumentID]
    }

    public struct ComingUp: Identifiable, Equatable, Sendable {
        public let card: CardID
        public let slot: String
        public let deadline: Deadline

        public var id: String { "\(card.hex)/\(slot)/\(deadline.title)" }
    }

    public let path: String
    /// The top folder's kind for new cards; `nil` when its letters fill no cards.
    public let kind: CardKind?
    public let cards: [Thing]
    public let earlier: [Thing]
    public let questions: [Question]
    /// The top folder's current cards: "It's the VW Golf".
    public let choices: [Thing]
    public let comingUp: [ComingUp]
    /// Read folder again asks these: every filed letter in the tree.
    public let lettersToReadAgain: [DocumentID]
    /// Letters in the tree the reader still has to read again for cards.
    public let readingAgain: Int
    /// Letters in the tree filed before cards and never read for them.
    public let oldLetters: Int

    public var isEmpty: Bool { cards.isEmpty && earlier.isEmpty && questions.isEmpty }

    /// "Car now keeps one card per car. Read folder again to fill it from your 14 letters."
    public var asksToReadAgain: Bool { kind != nil && oldLetters > 0 && readingAgain == 0 }

    /// `items` is every item in the library, `cards` every card, `cardsSince` from the reader's heartbeat.
    public init(path: String, items: [LibraryItem], cards allCards: [Card], cardsSince: Date?, today: Day) {
        self.path = path
        let top = FolderPath(path: path)?.top ?? path
        let tree = items.compactMap { item -> DocumentDetails? in
            guard var details = item.details, item.folder == path || item.folder.hasPrefix(path + FolderPath.separator) else { return nil }
            details.folder = item.folder
            return details
        }
        let topCards = allCards.filter { $0.topFolder == top }
        let shown: [Card]
        if path == top {
            shown = topCards
        } else {
            let letters = Set(tree.map(\.id))
            shown = topCards.filter { card in
                card.path.hasPrefix(path + FolderPath.separator) || !card.letters.isDisjoint(with: letters)
            }
        }
        kind = topCards.isEmpty && CardKind.builtIn(topFolder: top) == nil ? nil : CardStore.kind(ofTopFolder: top, cards: topCards, rules: SortingRules(), addressee: nil)
        let order = { (a: Card, b: Card) in a.title.localizedStandardCompare(b.title) == .orderedAscending }
        self.cards = shown.filter(\.status.isCurrent).sorted(by: order).map { Self.thing($0, today: today) }
        earlier = shown.filter { !$0.status.isCurrent }.sorted(by: order).map { Self.thing($0, today: today) }
        choices = topCards.filter(\.status.isCurrent).sorted(by: order).map { Self.thing($0, today: today) }

        // A question a card now matches is the reader's to apply on its next pass.
        let asking = tree.filter { details in
            guard let question = details.cardQuestion else { return false }
            return CardFiller.card(matching: question, in: topCards) == nil
        }
        questions = Dictionary(grouping: asking) { $0.cardQuestion!.group }
            .map { group, letters in
                let sorted = letters.sorted { CardLetter(details: $0) < CardLetter(details: $1) }
                return Question(id: group, question: sorted.last!.cardQuestion!, letters: sorted.map(\.id))
            }
            .sorted { $0.question.title.localizedStandardCompare($1.question.title) == .orderedAscending }

        comingUp = shown.filter(\.status.isCurrent)
            .flatMap { card in
                card.slots.flatMap { slot in
                    Deadline.next(card: card, slot: slot, today: today).values.map { ComingUp(card: card.id, slot: slot.id, deadline: $0) }
                }
            }
            .sorted { ($0.deadline.day, $0.deadline.title) < ($1.deadline.day, $1.deadline.title) }

        lettersToReadAgain = tree.filter(CardsWaiting.isFiled).map(\.id)
        readingAgain = tree.count { $0.readCardsAgain != nil }
        oldLetters = tree.count { CardsWaiting.isOld($0, cardsSince: cardsSince) }
    }

    public static func thing(_ card: Card, today: Day) -> Thing {
        let rest = card.title.components(separatedBy: CardFile.instanceSeparator).dropFirst()
        var year: String?
        if case .day(let day)? = card.slot("vehicle")?.field("firstRegistration")?.value { year = String(day.year) }
        let subtitle = (Array(rest) + [year].compactMap(\.self)).joined(separator: CardFile.instanceSeparator)
        return Thing(
            id: card.id, title: card.shortTitle, subtitle: subtitle.isEmpty ? nil : subtitle, status: card.status,
            rows: card.slots.map { row($0, card: card, today: today) }
        )
    }

    static func row(_ slot: CardSlot, card: Card, today: Day) -> Row {
        let set = slot.fields.filter { $0.text != nil }
        let summary = slot.section.map { section in section.summary.compactMap { slot.field($0) }.filter { $0.text != nil } }
            ?? Array(set.prefix(1))
        let behind = summary.isEmpty ? set : summary
        let letters = behind.compactMap { field -> CardLetter?? in
            if case .letter(let letter) = field.origin { return letter }
            return nil
        }
        let source: Source = if !letters.isEmpty {
            .letter(letters.compactMap(\.self).max())
        } else if behind.contains(where: { $0.origin == .owner }) {
            .owner
        } else {
            .notKnown
        }
        let summaryKeys = Set(summary.map(\.id))
        let deadlines = Deadline.next(card: card, slot: slot, today: today)
        let deadline = (slot.section?.deadlines ?? [])
            .filter { !summaryKeys.contains($0.field) }
            .compactMap { rule in deadlines[rule.field].map { RowDeadline(rule: rule, day: $0.day) } }
            .min { $0.day < $1.day }
        return Row(id: slot.id, heading: slot.heading, values: summary, source: source, deadline: deadline)
    }
}

extension Card {
    /// Every letter behind a value on the card, now or in history.
    public var letters: Set<DocumentID> {
        Set(sources.slots.values.flatMap { slot in
            slot.fields.values.compactMap(\.letter?.id) + slot.history.compactMap(\.letter?.id)
        })
    }

    /// The card and section a letter filled: where its values are now, else where they went to history.
    public static func filled(by id: DocumentID, in cards: [Card]) -> (card: Card, slot: CardSlot)? {
        for now in [true, false] {
            for card in cards {
                for slot in card.slots {
                    guard let sources = slot.sources else { continue }
                    let found = now
                        ? sources.fields.values.contains { $0.letter?.id == id }
                        : sources.history.contains { $0.letter?.id == id }
                    if found { return (card, slot) }
                }
            }
        }
        return nil
    }

    /// The lines of a section that aren't `Label: value` fields, as the owner wrote them; blank lines left out.
    public func notes(in slot: CardSlot) -> [String] {
        let fieldLines = Set(slot.file.fields.map(\.line))
        return (slot.file.line + 1..<slot.file.end)
            .filter { !fieldLines.contains($0) }
            .map { CardFile.content(file.lines[$0]) }
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
    }
}
