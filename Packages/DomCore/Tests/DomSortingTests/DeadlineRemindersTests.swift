import DomCore
@testable import DomSorting
import Foundation
import Testing

struct DeadlineRemindersTests {
    static let today = Day(year: 2026, month: 11, day: 29)!
    static let now = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 11, day: 29, hour: 12))!
    static let deadline = Day(year: 2027, month: 11, day: 30)!

    static func id(_ n: Int) -> DocumentID {
        DocumentID(hex: String(repeating: String(format: "%02x", n), count: 32))!
    }

    static func letter(_ n: Int, year: Int = 2026) -> CardLetter {
        CardLetter(id: id(n), day: Day(year: year, month: 11, day: 1)!, added: now)
    }

    /// Letters brought in before this were filed before cards.
    static let cardsSince = now.addingTimeInterval(86_400)

    /// An old letter with an open reminder from before cards.
    static func oldLetter(_ n: Int, folder: String = "Car/Insurance", read: Bool, readAgain: Bool = false) -> DocumentDetails {
        var details = DocumentDetails(
            id: id(n), state: .filed, folder: folder, fileName: "Policy \(n).pdf", fileSize: 1, originalFileName: "Scan.pdf",
            addedAt: now
        )
        details.documentDate = Day(year: 2000 + n, month: 11, day: 1)
        details.deadlineReminder = DeadlineReminder(deadline: deadline, externalID: "old-\(n)")
        details.cardsRead = read ? now : nil
        details.readCardsAgain = readAgain ? now : nil
        return details
    }

    let temp: TempFolder
    let folder: DomFolder
    let store: DetailsStore
    let cards: CardStore
    let toDo = FakeToDo()

    init() throws {
        temp = try TempFolder()
        folder = DomFolder(root: temp.url)
        try folder.setUp()
        store = DetailsStore(folder: folder)
        cards = CardStore(folder: folder)
    }

    /// A car card whose Insurance section a letter filled.
    @discardableResult
    func golf(end: String = "2027-12-31", year: Int = 2026) throws -> Card {
        let card = try cards.create(kind: .car, title: "VW Golf · K-AB 1234", inTopFolder: "Car")
        return try fill(card, ["insurer": "Kestrel", "end": end, "noticePeriod": "1 month"], year: year)
    }

    @discardableResult
    func fill(_ card: Card, _ values: [String: String], slot: String = "insurance", year: Int = 2026) throws -> Card {
        try cards.write(CardFiller.fill(card, with: CardReading(letter: Self.letter(year - 2000, year: year), slot: slot, values: values), now: Self.now))
    }

    /// Writes the letters, runs one pass of the reminders, and returns every letter as stored afterwards.
    @discardableResult
    func run(
        _ letters: [DocumentDetails] = [], cardsSince: Date = DeadlineRemindersTests.cardsSince, today: Day = DeadlineRemindersTests.today
    ) async throws -> [DocumentDetails] {
        for letter in letters where try store.read(letter.id) == nil { try store.write(letter) }
        let library = try letters.map { try #require(try store.read($0.id)) }
        _ = await DeadlineReminders(store: store, cardStore: cards, writer: toDo)
            .run(library: library, cards: cards.cards(), cardsSince: cardsSince, today: today, now: Self.now)
        return try letters.map { try #require(try store.read($0.id)) }
    }

    func recorded(_ card: Card, _ slot: String = "insurance", _ field: String = "end") throws -> CardSources.SlotReminder? {
        try #require(cards.cards().first { $0.id == card.id }).sources.slots[slot]?.reminders[field]
    }

    @Test func oneReminderAndASecondRunMakesNone() async throws {
        let card = try golf()
        try await run()
        #expect(toDo.deadlineCalls == [.save(DeadlineItem(
            link: DomLink.cardURL(for: card.id, slot: "insurance"), title: "Last day to cancel Kestrel insurance (VW Golf): 30 Nov 2027",
            dueDay: Day(year: 2027, month: 11, day: 2)!, label: "VW Golf · K-AB 1234", existing: nil
        ))])
        #expect(try recorded(card) == CardSources.SlotReminder(deadline: Self.deadline, externalID: "deadline-1"))
        try await run()
        #expect(toDo.deadlineCalls.count == 1)
    }

    @Test func aNewerLetterMovesIt() async throws {
        let card = try golf()
        try await run()
        try fill(try #require(try cards.read(card.path)), ["insurer": "Kestrel", "end": "2028-12-31"], year: 2027)
        try await run()
        #expect(toDo.deadlineCalls.map(\.kindName) == ["save", "update"])
        guard case .update(let item)? = toDo.deadlineCalls.last else { Issue.record("not an update"); return }
        #expect(item.existing == ExternalItem(externalID: "deadline-1"))
        #expect(item.title == "Last day to cancel Kestrel insurance (VW Golf): 30 Nov 2028")
        #expect(try recorded(card)?.deadline == Day(year: 2028, month: 11, day: 30))
    }

    @Test func aPastCardTicksItsReminderDoneOnce() async throws {
        let card = try golf()
        try await run()
        var sold = try #require(try cards.read(card.path))
        sold.file.setStatus(.past("sold", Day(year: 2026, month: 11, day: 20)))
        try cards.write(sold)
        try await run()
        #expect(toDo.deadlineCalls.map(\.kindName) == ["save", "complete"])
        #expect(try recorded(card)?.completed == true)
        try await run()
        #expect(toDo.deadlineCalls.count == 2)
    }

    @Test func aRemovedSectionTicksItsReminderDone() async throws {
        let card = try golf()
        try await run()
        let read = try #require(try cards.read(card.path))
        let text = read.file.text.replacingOccurrences(of: "## Insurance\n", with: "## Insured things\n")
        try text.write(to: folder.root.appending(path: card.path), atomically: true, encoding: .utf8)
        try await run()
        #expect(toDo.deadlineCalls.map(\.kindName) == ["save", "complete"])
        #expect(try recorded(card)?.completed == true)
    }

    @Test func aPastDeadlineGetsNone() async throws {
        let card = try cards.create(kind: .car, title: "VW Golf", inTopFolder: "Car")
        try fill(card, ["lastDone": "2024-11-01", "nextDue": "2026-11-01"], slot: "tuv")
        try await run()
        #expect(toDo.deadlineCalls.isEmpty)
    }

    @Test func aMeCardAddsNoName() async throws {
        let card = try cards.create(kind: .person, title: CardKind.meTitle, inTopFolder: "Other")
        try fill(card, ["expiresOn": "2027-06-01"], slot: "passport")
        try await run()
        guard case .save(let item)? = toDo.deadlineCalls.first else { Issue.record("no reminder"); return }
        #expect(item.title == "Passport expires: 1 Jun 2027")
        #expect(item.link == DomLink.cardURL(for: card.id, slot: "passport"))
    }

    @Test func noneWhileItsTopFolderIsReadAgain() async throws {
        try golf()
        var asked = Self.oldLetter(1, read: false, readAgain: true)
        asked.deadlineReminder = nil
        try await run([asked])
        #expect(toDo.deadlineCalls.isEmpty)
    }

    @Test func oldLetterRemindersStayFrozenUntilTheLetterWasReadForCards() async throws {
        try golf()
        let stored = try await run([Self.oldLetter(1, read: false)])
        #expect(toDo.deadlineCalls.isEmpty, "Neither ticked nor a card reminder next to it")
        #expect(stored[0].deadlineReminder?.completed == nil)
    }

    @Test func noneWhileAFiledLetterWaitsForItsFirstCardRead() async throws {
        try golf()
        var waiting = Self.oldLetter(1, read: false)
        waiting.deadlineReminder = nil
        try await run([waiting], cardsSince: Self.now)
        #expect(toDo.deadlineCalls.isEmpty)
        try await run([waiting], cardsSince: Self.cardsSince)
        #expect(toDo.deadlineCalls.map(\.kindName) == ["save"], "Filed before cards: only Read folder again reads it")
    }

    @Test func anOldLetterReminderIsTickedOnlyOnceItsCardSectionMakesTheDeadline() async throws {
        let card = try golf(year: 2001)
        let elsewhere = Self.oldLetter(2, folder: "Apartment", read: false)
        let stored = try await run([Self.oldLetter(1, read: true), elsewhere])
        #expect(toDo.deadlineCalls.map(\.kindName) == ["complete", "save"])
        guard case .complete(let old)? = toDo.deadlineCalls.first else { Issue.record("not ticked"); return }
        #expect(old.link == DomLink.deadlineURL(for: Self.id(1)))
        #expect(old.existing == ExternalItem(externalID: "old-1"))
        #expect(stored[0].deadlineReminder == DeadlineReminder(deadline: Self.deadline, externalID: "old-1", completed: true))
        #expect(stored[1].deadlineReminder?.completed == nil, "Another top folder waits for its own Read folder again")
        #expect(try recorded(card)?.externalID == "deadline-2")

        try await run([Self.oldLetter(1, read: true), elsewhere])
        #expect(toDo.deadlineCalls.count == 2, "Ticked once, never deleted")
    }

    @Test func aReadLetterThatFilledNoDeadlineKeepsItsReminderAndFreezesNothing() async throws {
        let card = try golf()
        var notes = try #require(try cards.read(card.path))
        notes = CardFiller.fill(notes, with: CardReading(letter: Self.letter(1, year: 2001), slot: "carTax", values: ["costPerYear": "148.00 EUR"]), now: Self.now)
        try cards.write(notes)
        let other = Day(year: 2027, month: 6, day: 30)!
        let letters = [Self.oldLetter(1, read: true), Self.oldLetter(3, read: true)].map { letter in
            var letter = letter
            letter.deadlineReminder?.deadline = other
            return letter
        }
        let stored = try await run(letters)
        #expect(toDo.deadlineCalls.map(\.kindName) == ["save"], "The card's own reminder is made")
        #expect(stored.allSatisfy { $0.deadlineReminder?.completed == nil }, "A reminder never vanishes")
    }

    @Test func aReadLetterWithTheCardsDeadlineDayIsReplacedEvenWhenItAddedNothing() async throws {
        try golf()
        let stored = try await run([Self.oldLetter(3, read: true)])
        #expect(toDo.deadlineCalls.map(\.kindName) == ["complete", "save"], "Never two open reminders for one deadline")
        #expect(stored[0].deadlineReminder?.completed == true)
    }

    @Test func aLetterWhoseValueWentToHistoryIsReplacedToo() async throws {
        try golf(year: 2001)
        let card = try #require(cards.cards().first)
        try fill(card, ["insurer": "Kestrel", "end": "2028-12-31", "noticePeriod": "1 month"], year: 2026)
        try await run([Self.oldLetter(1, read: true)])
        #expect(toDo.deadlineCalls.map(\.kindName) == ["complete", "save"])
    }

    @Test func accessOffRecordsNothingAndTheNextRunMakesIt() async throws {
        let card = try golf()
        toDo.access = ToDoAccess(reminders: false, calendar: true)
        try await run()
        #expect(toDo.deadlineCalls.isEmpty)
        #expect(try recorded(card) == nil)
        toDo.access = ToDoAccess(reminders: true, calendar: true)
        try await run()
        #expect(try recorded(card)?.externalID == "deadline-1")
    }

    @Test func steps() {
        let open = CardSources.SlotReminder(deadline: Self.deadline, externalID: "a")
        let done = CardSources.SlotReminder(deadline: Self.deadline, externalID: "a", completed: true)
        let next = Deadline(day: Self.deadline, title: "Book TÜV")
        let later = Deadline(day: Day(year: 2028, month: 1, day: 1)!, title: "Book TÜV")
        #expect(DeadlineReminders.step(recorded: nil, next: next, today: Self.today) == .make(next))
        #expect(DeadlineReminders.step(recorded: open, next: next, today: Self.today) == .none)
        #expect(DeadlineReminders.step(recorded: open, next: later, today: Self.today) == .update(open, later))
        #expect(DeadlineReminders.step(recorded: open, next: nil, today: Self.today) == .complete(open))
        #expect(DeadlineReminders.step(recorded: done, next: next, today: Self.today) == .none)
        #expect(DeadlineReminders.step(recorded: done, next: later, today: Self.today) == .make(later))
        #expect(DeadlineReminders.step(recorded: done, next: nil, today: Self.today) == .none)
        #expect(DeadlineReminders.step(recorded: open, next: later, today: Day(year: 2027, month: 12, day: 1)!) == .make(later))
    }
}

extension FakeToDo.DeadlineCall {
    var kindName: String {
        switch self {
        case .save: "save"
        case .update: "update"
        case .complete: "complete"
        }
    }
}
