@testable import DomCore
import Foundation
import Testing

struct CardStoreTests {
    let now = CardSample.now

    func fill(_ card: Card, perYear: String, letter: CardLetter = CardSample.letter(1, 2025)) -> Card {
        CardFiller.fill(card, with: CardReading(letter: letter, slot: "insurance", values: ["insurer": "Kestrel", "costPerYear": perYear]), now: now)
    }

    func text(_ f: DomFixture, _ path: String) throws -> String {
        try String(contentsOf: f.folder.url(of: path), encoding: .utf8)
    }

    @Test func aNewCardNeverReplacesAFile() throws {
        let f = try DomFixture()
        try f.file("Car", "VW Golf · K-AB 1234.md", "My own notes")
        try f.file("Car", ".VW Golf · K-AB 1234 (2).md.icloud")
        let store = CardStore(folder: f.folder)

        let card = try store.create(kind: .car, title: "VW Golf · K-AB 1234", inTopFolder: "Car")

        #expect(card.path == "Car/VW Golf · K-AB 1234 (3).md")
        #expect(try text(f, "Car/VW Golf · K-AB 1234.md") == "My own notes")
        #expect(try text(f, card.path) == card.file.text)
        #expect(card.slots.map(\.id) == ["vehicle", "insurance", "carTax", "tuv", "service", "financing", "breakdown"])
        let companion = try CardSources.decode(Data(contentsOf: f.folder.cardSourcesURL(for: card.id)))
        #expect(companion.file == card.path)
        #expect(throws: CocoaError.self) { try store.create(kind: .car, title: "Golf", inTopFolder: "Boat") }
        #expect(throws: CocoaError.self) { try store.create(kind: .car, title: "Golf", inTopFolder: "Inbox") }
        #expect(try f.names(in: "Inbox").isEmpty)
    }

    @Test func aWriteKeepsTheOwnersLinesAndRecordsWhatDomWrote() throws {
        let f = try DomFixture()
        let store = CardStore(folder: f.folder)
        let made = try store.create(kind: .person, title: CardKind.meTitle, inTopFolder: "Health")
        try (try text(f, made.path) + "\nCall the dentist in May.\n").write(to: f.folder.url(of: made.path), atomically: true, encoding: .utf8)
        let before = try text(f, made.path)

        let card = try #require(try store.read(made.path))
        let filled = CardFiller.fill(card, with: CardReading(letter: CardSample.letter(1, 2025), slot: "health", values: ["insurer": "Kestrel"]), now: now)
        try store.write(filled)

        let after = try text(f, made.path)
        #expect(after == before.replacingOccurrences(of: "## Health insurance\nInsurer:\n", with: "## Health insurance\nInsurer: Kestrel\n"))
        let read = try #require(try store.read(made.path))
        #expect(read.slot("health")?.field("insurer")?.origin == .letter(CardSample.letter(1, 2025)))
    }

    @Test func aWriteStoppedAfterTheCompanionLeavesTheValueDoms() throws {
        let f = try DomFixture()
        let store = CardStore(folder: f.folder)
        let made = try store.create(kind: .car, title: "VW Golf", inTopFolder: "Car")
        try store.write(fill(made, perYear: "1164.00 EUR"))

        let card = try #require(try store.read(made.path))
        _ = try store.write(fill(card, perYear: "1212.00 EUR", letter: CardSample.letter(2, 2026)), stopAfterCompanion: true)

        let read = try #require(try store.read(made.path))
        #expect(read.slot("insurance")?.field("costPerYear")?.text == "1164.00 EUR")
        #expect(read.slot("insurance")?.field("costPerYear")?.origin != .owner)
    }

    @Test func aCardChangedSinceItWasReadIsNotWritten() throws {
        let f = try DomFixture()
        let store = CardStore(folder: f.folder)
        let made = try store.create(kind: .car, title: "VW Golf", inTopFolder: "Car")
        let card = try #require(try store.read(made.path))
        let edited = try text(f, made.path).replacingOccurrences(of: "Plate:\n", with: "Plate: K-AB 1234\n")
        try edited.write(to: f.folder.url(of: made.path), atomically: true, encoding: .utf8)

        #expect(throws: CardStore.ChangedSinceRead.self) { try store.write(fill(card, perYear: "1164.00 EUR")) }
        #expect(try text(f, made.path) == edited)
    }

    @Test func cardsAreFoundAnywhereInsideTheirTopFolderAndByID() throws {
        let f = try DomFixture()
        let store = CardStore(folder: f.folder)
        let golf = try store.create(kind: .car, title: "VW Golf", inTopFolder: "Car")
        let bmw = try store.create(kind: .car, title: "BMW 320d", inTopFolder: "Car")
        try f.makeFolder("Car/BMW/Papers")
        try FileManager.default.moveItem(at: f.folder.url(of: bmw.path), to: f.folder.url(of: "Car/BMW/Papers/My BMW.md"))
        try f.file("Car", "Notes.md", "# Notes\n## Insurance\nInsurer: Kestrel\n")

        #expect(store.cards(inTopFolder: "Car").map(\.path) == ["Car/BMW/Papers/My BMW.md", golf.path])
        #expect(store.cards(inTopFolder: "Health").isEmpty)

        let moved = try #require(store.cards(inTopFolder: "Car").first)
        #expect(moved.id == bmw.id)
        let written = try store.write(fill(moved, perYear: "990.00 EUR"))
        #expect(written.sources.file == "Car/BMW/Papers/My BMW.md")
        #expect(try store.read("Car/BMW/Papers/My BMW.md")?.slot("insurance")?.field("costPerYear")?.text == "990.00 EUR")
    }

    @Test func ofTwoFilesWithOneIDTheNamedOneIsTheCard() throws {
        let f = try DomFixture()
        let store = CardStore(folder: f.folder)
        let golf = try store.create(kind: .car, title: "VW Golf", inTopFolder: "Car")
        try FileManager.default.copyItem(at: f.folder.url(of: golf.path), to: f.folder.url(of: "Car/VW Golf 2.md"))

        #expect(store.cards().map(\.path) == [golf.path])
        #expect(CardStore.cardFiles(in: f.folder) == [golf.path])
        let copy = try #require(try store.read("Car/VW Golf 2.md"))
        #expect(throws: CardStore.NotWritable.self) { try store.write(fill(copy, perYear: "1164.00 EUR")) }
        #expect(try f.library().items(in: "Car").map(\.fileName) == ["VW Golf 2.md"])
    }

    @Test func aRenameNeverReplaces() throws {
        let f = try DomFixture()
        let store = CardStore(folder: f.folder)
        let golf = try store.create(kind: .car, title: "VW Golf", inTopFolder: "Car")
        try f.file("Car", "Golf.md", "My own notes")

        let renamed = try store.rename(golf, to: "Golf")

        #expect(renamed.path == "Car/Golf (2).md")
        #expect(renamed.sources.file == "Car/Golf (2).md")
        #expect(try text(f, "Car/Golf.md") == "My own notes")
    }

    @Test func folderKinds() throws {
        let f = try DomFixture()
        try f.makeFolder("Boat")
        let store = CardStore(folder: f.folder)
        #expect(CardStore.kind(ofTopFolder: "Car", cards: [], rules: SortingRules(), addressee: nil) == .car)
        #expect(CardStore.kind(ofTopFolder: "Bank & Tax", cards: [], rules: SortingRules(), addressee: nil) == .person)
        #expect(CardStore.kind(ofTopFolder: "Boat", cards: [], rules: SortingRules(), addressee: nil) == nil)
        let boat = try store.create(kind: .home, title: "Houseboat", inTopFolder: "Boat")
        #expect(CardStore.kind(ofTopFolder: "Boat", cards: [boat], rules: SortingRules(), addressee: nil) == .home)
        #expect(boat.slots.first?.id == "home")
    }

    @Test func aCompanyFolderIsKnownOnlyForALegalFormAddresseeThatFitsItsToRule() throws {
        let rules = SortingRules(rules: [SortingRule(kind: .to, name: "Example Ventures", folder: FolderPath(path: "Example Ventures")!)])
        let kind = { (addressee: String?, rules: SortingRules) in
            CardStore.kind(ofTopFolder: "Example Ventures", cards: [], rules: rules, addressee: addressee)
        }
        #expect(kind("Example Ventures UG (haftungsbeschränkt)", rules) == .company)
        #expect(kind("Example Ventures", rules) == nil, "No legal form: a person or a name, not a company")
        #expect(kind("Other Works GmbH", rules) == nil)
        #expect(kind("Example Ventures UG", SortingRules()) == nil)
        let person = SortingRules(rules: [SortingRule(kind: .to, name: "Alex Sample", folder: FolderPath(path: "Alex")!)])
        #expect(CardStore.kind(ofTopFolder: "Alex", cards: [], rules: person, addressee: "Alex Sample") == nil)
    }

    @Test func aCompanyCardHasNoIdentityAndTheStarterList() throws {
        let f = try DomFixture()
        try f.makeFolder("Example Ventures")
        let card = try CardStore(folder: f.folder).create(kind: .company, title: "Example Ventures", inTopFolder: "Example Ventures")
        #expect(card.slots.compactMap { $0.section?.key } == ["tax", "bank", "insurance", "phone", "internet"])
        #expect(card.kind == .company)
        #expect(CardKind.company.identityKeys.isEmpty && CardKind.company.identityFields.isEmpty)
        #expect(CardKind.company.noun == "company" && CardKind.company.pastWord == "ended")
        #expect(CardStore.kind(ofTopFolder: "Example Ventures", cards: [card], rules: SortingRules(), addressee: nil) == .company)
    }

    // MARK: iCloud

    @Test func conflictVersionsOfACardMergeAndTheOwnersValueWins() throws {
        let f = try DomFixture()
        let fake = ConflictVersionsTests.FakeVersions()
        let store = CardStore(folder: f.folder, conflicts: fake.seam(currentModified: now))
        let made = try store.create(kind: .car, title: "VW Golf", inTopFolder: "Car")
        try store.write(fill(made, perYear: "1164.00 EUR"))
        let written = try text(f, made.path)
        let other = f.temp.url.appending(path: "elsewhere.md")
        try written.replacingOccurrences(of: "Per year: 1164.00 EUR\n", with: "Per year: 1100.00 EUR\nAsk about a discount\n")
            .appending("\n## Parking\nSpace number: 14\n")
            .write(to: other, atomically: true, encoding: .utf8)
        try written.replacingOccurrences(of: "Covers:\n", with: "Covers: liability\n")
            .write(to: f.folder.url(of: made.path), atomically: true, encoding: .utf8)
        fake.versions = [.init(url: other, modified: now - 60, isLocal: true)]

        let card = try #require(try store.read(made.path))

        #expect(card.slot("insurance")?.field("costPerYear")?.text == "1100.00 EUR")
        #expect(card.slot("insurance")?.field("covers")?.text == "liability")
        #expect(card.file.text.contains("Per year: 1100.00 EUR\nStart:\nRuns until:\nNotice period:\nAsk about a discount\n"))
        #expect(card.slot("own·parking")?.field("own·spacenumber")?.text == "14")
        #expect(fake.resolved == [other])
    }

    @Test func aNewerVersionOnItsWayBlocksWrites() throws {
        let f = try DomFixture()
        let fake = ConflictVersionsTests.FakeVersions()
        let store = CardStore(folder: f.folder, conflicts: fake.seam(currentModified: now))
        let made = try store.create(kind: .car, title: "VW Golf", inTopFolder: "Car")
        let card = try #require(try store.read(made.path))
        fake.versions = [.init(url: f.temp.url.appending(path: "elsewhere.md"), modified: now + 60, isLocal: false)]

        #expect(throws: CardStore.WaitingForICloud.self) { try store.write(fill(card, perYear: "1164.00 EUR")) }
        #expect(try text(f, made.path) == made.file.text)
    }

    @Test func companionVersionsMergeBySlot() {
        let old = CardSample.letter(1, 2025)
        let new = CardSample.letter(2, 2026)
        var mine = CardSources(id: CardSample.id, file: "Car/Golf.md")
        mine.slots["insurance"] = CardSources.Slot(updated: now)
        mine.slots["insurance"]?.fields["costPerYear"] = .init(wrote: ["1164.00 EUR"], letter: old)
        mine.slots["tuv"] = CardSources.Slot(updated: now + 10)
        var theirs = CardSources(id: CardSample.id, file: "Car/VW Golf.md")
        theirs.slots["insurance"] = CardSources.Slot(updated: now + 60)
        theirs.slots["insurance"]?.fields["costPerYear"] = .init(wrote: ["1212.00 EUR"], letter: new)
        theirs.slots["insurance"]?.history = [.init(letter: old, fields: ["costPerYear": "1164.00 EUR"])]

        let merged = CardSources.merge([(mine, now + 100), (theirs, now)])

        #expect(merged.file == "Car/Golf.md")
        #expect(merged.slots["insurance"]?.fields["costPerYear"]?.letter == new)
        #expect(merged.slots["insurance"]?.fields["costPerYear"]?.wrote == ["1164.00 EUR", "1212.00 EUR"])
        #expect(merged.slots["insurance"]?.history.count == 1)
        #expect(merged.slots["tuv"] != nil)
    }

    @Test func companionVersionsKeepEveryReminder() {
        var mine = CardSources(id: CardSample.id)
        mine.slots["insurance"] = CardSources.Slot(updated: now)
        mine.slots["insurance"]?.reminders["end"] = .init(deadline: Day(year: 2027, month: 11, day: 30)!, externalID: "a")
        var theirs = CardSources(id: CardSample.id)
        theirs.slots["insurance"] = CardSources.Slot(updated: now + 60)

        let merged = CardSources.merge([(mine, now), (theirs, now + 60)])

        #expect(merged.slots["insurance"]?.reminders["end"]?.externalID == "a")
    }

    @Test func aCardThatIsntUTF8IsNeverWritten() throws {
        let f = try DomFixture()
        let store = CardStore(folder: f.folder)
        let made = try store.create(kind: .car, title: "VW Golf", inTopFolder: "Car")
        let card = try #require(try store.read(made.path))
        var bytes = Data(card.file.text.utf8)
        bytes.append(contentsOf: [0x54, 0xDC, 0x56, 0x0A])
        try bytes.write(to: f.folder.url(of: made.path))

        #expect(throws: (any Error).self) { try store.read(made.path) }
        #expect(throws: (any Error).self) { try store.write(fill(card, perYear: "1164.00 EUR")) }
        #expect(try Data(contentsOf: f.folder.url(of: made.path)) == bytes)
    }

    @Test func theCompanionKeepsKeysDomDoesntKnow() throws {
        let json = #"{"schema":1,"id":"5f2c9e1a7b3d4e60","file":"Car/Golf.md","future":true,"slots":{"tuv":{"updated":"2026-12-01T10:00:00Z","colour":"red"}}}"#
        let sources = try CardSources.decode(Data(json.utf8))
        let again = try JSONDecoder().decode(DetailsStore.Fields.self, from: try CardSources.encode(sources))
        #expect(again["future"] == .bool(true))
        guard case .object(let slots)? = again["slots"], case .object(let tuv)? = slots["tuv"] else {
            Issue.record("No slots")
            return
        }
        #expect(tuv["colour"] == .string("red"))
        #expect(CardSources.isNewer(Data(#"{"schema":2,"id":"5f2c9e1a7b3d4e60"}"#.utf8)))
    }
}
