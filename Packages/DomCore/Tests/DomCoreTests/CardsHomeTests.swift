@testable import DomCore
import Foundation
import Testing

struct CardsHomeTests {
    let today = Day(year: 2026, month: 11, day: 29)!
    let now = Date(timeIntervalSince1970: 1_795_000_000)
    let f: DomFixture
    let cards: CardStore

    init() throws {
        f = try DomFixture()
        cards = CardStore(folder: f.folder)
        try f.makeFolder("Car/Insurance")
        try f.makeFolder("Car/Repairs")
    }

    @discardableResult func letter(_ folder: String, _ name: String, day: Int, read: Bool = true) throws -> DocumentDetails {
        var details = try f.document(folder, name, state: .filed, text: "Made-up letter \(name)")
        details.documentDate = Day(year: 2026, month: 11, day: day)
        details.cardsRead = read ? now : nil
        try f.store.write(details)
        return details
    }

    @discardableResult
    func fill(_ card: Card, _ letter: DocumentDetails, slot: String, _ values: [String: String]) throws -> Card {
        try cards.write(CardFiller.fill(try #require(try cards.read(card.path)), with: CardReading(letter: CardLetter(details: letter), slot: slot, values: values), now: now))
    }

    func home(_ path: String = "Car", cardsSince: Date? = nil) throws -> CardsHome {
        CardsHome(path: path, items: try f.library().items, cards: cards.cards(), cardsSince: cardsSince, today: today)
    }

    @Test func currentCardsEarlierAndEachSectionsSource() throws {
        let policy = try letter("Car/Insurance", "Policy.pdf", day: 10)
        let golf = try cards.create(kind: .car, title: "VW Golf · K-AB 1234", inTopFolder: "Car")
        try fill(golf, policy, slot: "insurance", ["insurer": "Kestrel", "costPerYear": "612.00 EUR", "end": "2027-12-31", "noticePeriod": "1 month"])
        try fill(golf, policy, slot: "vehicle", ["firstRegistration": "2019-05-02"])
        var typed = try #require(try cards.read(golf.path))
        typed.file.setValue("148.00 EUR", atLine: try #require(typed.slot("carTax")?.field("costPerYear")?.line))
        try cards.write(typed)
        var opel = try cards.create(kind: .car, title: "Opel Corsa · K-XY 99", inTopFolder: "Car")
        opel.file.setStatus(.past("sold", Day(year: 2023, month: 6, day: 30)))
        try cards.write(opel)

        let home = try home()
        #expect(home.kind == .car)
        #expect(home.cards.map(\.title) == ["VW Golf"])
        #expect(home.cards[0].subtitle == "K-AB 1234 · 2019")
        #expect(home.earlier.map(\.title) == ["Opel Corsa"])
        let rows = Dictionary(uniqueKeysWithValues: home.cards[0].rows.map { ($0.id, $0) })
        #expect(rows["insurance"]?.values.map(\.value) == [.text("Kestrel"), .amount(Amount(minor: 61200, currency: "EUR"))])
        #expect(rows["insurance"]?.source == .letter(CardLetter(details: policy)))
        #expect(rows["insurance"]?.deadline == CardsHome.RowDeadline(rule: .cancel(end: "end", notice: "noticePeriod"), day: Day(year: 2027, month: 11, day: 30)!))
        #expect(rows["carTax"]?.source == .owner)
        #expect(rows["service"]?.source == .notKnown)
        #expect(rows["service"]?.values.isEmpty == true)
        #expect(home.comingUp.map(\.deadline.title) == ["Last day to cancel Kestrel insurance (VW Golf)"])
        #expect(home.comingUp.first?.slot == "insurance")
    }

    @Test func questionsAreGroupedAndOneACardNowMatchesIsLeftToTheReader() throws {
        @discardableResult func ask(_ name: String, plate: String, day: Int) throws -> DocumentDetails {
            var details = try letter("Car", name, day: day)
            details.cardQuestion = CardQuestion(kind: .car, title: "BMW 320d · \(plate)", slot: "insurance", identity: ["plate": plate], values: [:])
            try f.store.write(details)
            return details
        }
        let first = try ask("A.pdf", plate: "B-CD 567", day: 1)
        let second = try ask("B.pdf", plate: "B CD567", day: 2)
        try ask("C.pdf", plate: "K-AB 1234", day: 3)
        _ = try cards.create(kind: .car, title: "VW Golf · K-AB 1234", inTopFolder: "Car")
        var golf = try #require(cards.cards().first)
        golf.file.setValue("K-AB 1234", atLine: try #require(golf.slot("vehicle")?.field("plate")?.line))
        try cards.write(golf)

        let home = try home()
        #expect(home.questions.count == 1)
        #expect(home.questions[0].letters == [first.id, second.id])
        #expect(home.questions[0].question.title == "BMW 320d · B CD567", "The newest letter's words")
        #expect(home.choices.map(\.title) == ["VW Golf"])
    }

    @Test func aSubfolderShowsTheCardsItsLettersFilled() throws {
        let policy = try letter("Car/Insurance", "Policy.pdf", day: 10)
        try letter("Car/Repairs", "Report.pdf", day: 11)
        let golf = try cards.create(kind: .car, title: "VW Golf", inTopFolder: "Car")
        try fill(golf, policy, slot: "insurance", ["insurer": "Kestrel"])
        _ = try cards.create(kind: .car, title: "Opel Corsa", inTopFolder: "Car")

        #expect(try home("Car/Insurance").cards.map(\.title) == ["VW Golf"])
        #expect(try home("Car/Repairs").cards.isEmpty)
        #expect(try home("Car").cards.map(\.title) == ["Opel Corsa", "VW Golf"])
    }

    @Test func oldLettersAskForReadFolderAgainUntilItRuns() throws {
        let cardsSince = Date(timeIntervalSince1970: 1_800_000_000)
        let old = try letter("Car/Insurance", "Old.pdf", day: 10, read: false)
        try letter("Car/Insurance", "Read.pdf", day: 11)
        try f.document("Inbox", "Scan.pdf", text: "Made-up scan")

        let before = try home(cardsSince: cardsSince)
        #expect(before.oldLetters == 1)
        #expect(before.asksToReadAgain, "No cards yet, and still the old letters wait")
        #expect(Set(before.lettersToReadAgain).count == 2)
        #expect(try home(cardsSince: Date(timeIntervalSince1970: 0)).oldLetters == 0, "Filed since cards: the reader reads it by itself")

        try DetailsEditor(folder: f.folder).requestCardsReadAgain(for: before.lettersToReadAgain)
        let reading = try home(cardsSince: cardsSince)
        #expect(reading.readingAgain == 2)
        #expect(!reading.asksToReadAgain, "Reading again shows its progress instead")
        #expect(try f.store.read(old.id)?.readCardsAgain != nil)
    }

    @Test func lettersNotForYouAreNeitherCountedNorReadForCards() throws {
        let cardsSince = Date(timeIntervalSince1970: 1_800_000_000)
        var asking = try letter("Car/Insurance", "Asking.pdf", day: 10, read: false)
        asking.forYou = .asking
        try f.store.write(asking)
        var notMine = try letter("Car/Insurance", "Not mine.pdf", day: 11, read: false)
        notMine.forYou = .no
        try f.store.write(notMine)
        var mine = try letter("Car/Insurance", "Mine.pdf", day: 12, read: false)
        mine.forYou = .yes
        try f.store.write(mine)

        let home = try home(cardsSince: cardsSince)
        #expect(home.oldLetters == 1)
        #expect(home.lettersToReadAgain == [mine.id])
        #expect(!CardsWaiting.isWaiting(asking, cardsSince: .distantPast))
        #expect(!CardsWaiting.isWaiting(notMine, cardsSince: .distantPast))
        #expect(CardsWaiting.isWaiting(mine, cardsSince: .distantPast))
    }

    @Test func aRequestOnALetterNoLongerFiledHoldsNothingBack() throws {
        var details = try letter("Car/Insurance", "Moved.pdf", day: 12)
        details.readCardsAgain = now
        #expect(CardsWaiting.isWaiting(details, cardsSince: now))
        details.folder = DomFolder.inboxName
        #expect(!CardsWaiting.isWaiting(details, cardsSince: now), "Back in Inbox: read once it is filed again")
    }

    @Test func aFolderWithoutAKindFillsNoCards() throws {
        try f.makeFolder("Hobbies")
        try letter("Hobbies", "Club.pdf", day: 1, read: false)
        let home = try home("Hobbies")
        #expect(home.kind == nil)
        #expect(!home.asksToReadAgain)
        #expect(home.isEmpty)
    }

    @Test func theCardALetterFilledNowElseInHistory() throws {
        let older = try letter("Car/Insurance", "Old.pdf", day: 1)
        let newer = try letter("Car/Insurance", "New.pdf", day: 20)
        let golf = try cards.create(kind: .car, title: "VW Golf", inTopFolder: "Car")
        try fill(golf, older, slot: "insurance", ["insurer": "Kestrel", "costPerYear": "600.00 EUR"])
        try fill(golf, newer, slot: "insurance", ["insurer": "Kestrel", "costPerYear": "612.00 EUR"])
        var notes = try #require(try cards.read(golf.path))
        notes.file.addLine("Green card in the glovebox", toSectionAt: try #require(notes.slot("insurance")).file.line)
        try cards.write(notes)

        let all = cards.cards()
        #expect(Card.filled(by: newer.id, in: all)?.slot.id == "insurance")
        #expect(Card.filled(by: older.id, in: all)?.card.id == golf.id, "Its value went to history")
        let card = try #require(all.first)
        #expect(card.notes(in: try #require(card.slot("insurance"))) == ["Green card in the glovebox"])
        #expect(card.letters == [older.id, newer.id])
    }
}
