@testable import DomCore
import Foundation
import Testing

/// Made-up people and things only: Alex Example, Lindenstr. 12, ID L01X00T47.
struct ProfileTests {
    static let today = Day(year: 2026, month: 12, day: 5)!
    let now = CardSample.now

    static func person(_ hex: String, folder: String, title: String = "Me", body: String, status: String = "current") -> Card {
        CardSample.card("---\ndom-card: \(hex)\ndom-kind: person\n---\n# \(title)\nStatus: \(status)\n\n\(body)", path: "\(folder)/\(title).md")
    }

    static let other = person("1000000000000001", folder: "Other", body: """
    ## Person
    Name: Alex Example

    ## Address · Lindenstr. 12, 10115 Berlin
    Address: Lindenstr. 12, 10115 Berlin
    Moved in: 2023-08-01
    Moved out:

    ## Address · Hauptstraße 3, Augsburg
    Address: Hauptstraße 3, Augsburg
    Moved in: 2018-04-01
    Moved out: 2023-07-31

    ## Passport
    Number:
    Expires on:

    ## ID card
    Number: L01X00T47
    Expires on: 2031-03-03

    ## Driving licence
    Expires on: 2040-01-01

    """)

    static let health = person("1000000000000002", folder: "Health", body: """
    ## Person
    Name: Alex M. Example

    ## Health insurance
    Insurer: Signal Iduna
    Member number: A123456789

    ## Extra or dental insurance
    Insurer:
    Policy number:

    """)

    static let jamie = person("1000000000000003", folder: "Health", title: "Jamie Muster", body: """
    ## Person
    Name: Jamie Muster

    ## Health insurance
    Insurer: Kestrel Health

    """)

    static let bank = person("1000000000000004", folder: "Bank & Tax", body: """
    ## Person
    Name:

    ## Personal liability insurance
    Insurer: Heimschutz
    Policy number: 40-221-557

    """)

    static let home = CardSample.card("""
    ---
    dom-card: 1000000000000005
    dom-kind: home
    ---
    # Idastraße 4
    Status: moved out 2023-07-31

    ## Home
    Address: Idastraße 4, 86150 Augsburg

    """, path: "Apartment/Idastraße 4.md")

    static let flat = CardSample.card("""
    ---
    dom-card: 1000000000000006
    dom-kind: home
    ---
    # Lindenstr. 12
    Status: current

    ## Home
    Address: Lindenstr. 12, 10115 Berlin
    Size (m²): 72

    """, path: "Apartment/Lindenstr. 12.md")

    static let corsa = CardSample.card("""
    ---
    dom-card: 1000000000000007
    dom-kind: car
    ---
    # Opel Corsa · K-XY 99
    Status: sold 2023-06-30

    ## Car details
    Make and model: Opel Corsa
    Plate: K-XY 99

    """, path: "Car/Opel Corsa · K-XY 99.md")

    static var cards: [Card] { [corsa, home, bank, jamie, health, flat, CardSample.card(), other] }

    func profile(_ cards: [Card] = ProfileTests.cards) -> Profile {
        Profile(cards: cards, today: Self.today)
    }

    func titles(_ entries: [ProfileEntry]) -> [String] {
        entries.map(\.title)
    }

    @Test func groupsComeInOrderAndCurrentFirst() {
        let entries = profile().entries
        #expect(entries.map(\.kind) == [.idPaper, .idPaper, .idPaper, .address, .address, .car, .car, .home, .home, .insurance, .insurance])
        #expect(titles(entries) == [
            "Passport", "ID card", "Driving licence",
            "Lindenstr. 12, 10115 Berlin", "Hauptstraße 3, Augsburg",
            "VW Golf", "Opel Corsa",
            "Lindenstr. 12", "Idastraße 4",
            "Health insurance", "Personal liability insurance",
        ])
        #expect(entries.map(\.isCurrent) == [true, true, true, true, false, true, false, true, false, true, true])
    }

    @Test func theNameComesFromOthersMeCardAndTheRestAreAlsoWritten() {
        var other = Self.other
        other.sources.slots["person"] = CardSources.Slot(updated: now)
        other.sources.slots["person"]?.history = [.init(letter: CardSample.letter(1, 2020), fields: ["name": "alex example"]),
                                                   .init(letter: CardSample.letter(2, 2021), fields: ["name": "Alexandra Example"])]
        let profile = profile([Self.health, Self.jamie, other])
        #expect(profile.name == "Alex Example")
        #expect(profile.otherNames == ["Alexandra Example", "Alex M. Example"])
        #expect(profile.names == ["Alex Example", "Alexandra Example", "Alex M. Example"])

        let withoutOther = self.profile([Self.bank, Self.health])
        #expect(withoutOther.name == "Alex M. Example")
        #expect(withoutOther.otherNames.isEmpty)
    }

    @Test func addresseesYouSaidAreYoursCountAsYourNames() {
        func letter(_ n: Int, _ addressee: String, _ forYou: ForYou?) -> LibraryItem {
            var details = FactsSample.letter(n, folder: "Other", date: nil, facts: nil)
            details.addressee = addressee
            details.forYou = forYou
            return FactsSample.item(details)
        }
        let items = [
            letter(1, "A. Example", .yes), letter(2, "Jamie Muster", .no), letter(3, "Jamie Muster", .asking),
            letter(4, "ALEX EXAMPLE", .yes), letter(5, "A. Example", .yes), letter(6, "Chris Muster", nil),
        ]
        let profile = Profile(cards: [Self.other], items: items, today: Self.today)
        #expect(profile.names == ["Alex Example", "A. Example"])
        #expect(Profile(cards: [], items: items, today: Self.today).names == ["A. Example", "ALEX EXAMPLE"])
    }

    @Test func onlyCurrentMeCardsCountAsYou() {
        let past = Self.person("1000000000000008", folder: "Other", body: "## Person\nName: Old Me\n\n## ID card\nNumber: X\n", status: "ended")
        let profile = profile([past, Self.jamie])
        #expect(profile.name == nil)
        #expect(profile.entries.isEmpty)
    }

    @Test func nowIsTheNewestMoveInWithoutAMoveOut() {
        let entries = profile([Self.other]).entries.filter { $0.kind == .address }
        #expect(titles(entries) == ["Lindenstr. 12, 10115 Berlin", "Hauptstraße 3, Augsburg"])
        #expect(entries.map(\.isCurrent) == [true, false])
        #expect(entries[0].fields.map(\.id) == ["movedIn"])
        #expect(entries[1].fields.map(\.id) == ["movedIn", "movedOut"])
        #expect(entries[0].slot == "address·lindenstr1210115berlin")
        #expect(entries[0].id == "1000000000000001/address·lindenstr1210115berlin")
        #expect(entries[0].card == Self.other.id)
    }

    @Test func homeCardsAreOnlyHomesNeverAddresses() {
        let entries = profile([Self.flat, Self.home]).entries
        #expect(entries.map(\.kind) == [.home, .home])
        #expect(entries.map(\.slot) == ["home", "home"])
        #expect(entries[0].fields.map(\.id) == ["address", "sizeSquareMetres"])
    }

    @Test func insuranceComesOnlyFromMeCardsAndOnlyWithAValue() {
        let entries = profile().entries.filter { $0.kind == .insurance }
        #expect(entries.map(\.card) == [Self.health.id, Self.bank.id])
        #expect(entries[0].fields.map(\.id) == ["insurer", "memberNumber"])
        #expect(entries[1].fields.map(\.id) == ["insurer", "policyNumber"])
    }

    @Test func aTypedValueShowsAsTheOwnersAndAnEmptyOneAsNotKnown() {
        let entries = profile([Self.other]).entries
        #expect(entries.first { $0.title == "ID card" }?.source == .owner)
        #expect(entries.first { $0.title == "Passport" }?.source == .notKnown)
        #expect(entries.first { $0.title == "Passport" }?.fields.isEmpty == true)
        #expect(entries.first { $0.title == "ID card" }?.fields.map(\.text) == ["L01X00T47", "2031-03-03"])
    }

    @Test func lettersAreEveryLetterBehindTheSectionNewestFirst() {
        let old = CardSample.letter(1, 2023, month: 8, day: 2)
        let new = CardSample.letter(2, 2025)
        let typed = Self.other.file.text.replacingOccurrences(of: "Number: L01X00T47\n", with: "Number:\n")
        var card = CardSample.card(typed, path: Self.other.path)
        card = CardFiller.fill(card, with: CardReading(letter: old, slot: "idCard", values: ["number": "L01X00T00"]), now: now)
        card = CardFiller.fill(card, with: CardReading(letter: new, slot: "idCard", values: ["number": "L01X00T47"]), now: now)
        let id = profile([card]).entries.first { $0.title == "ID card" }
        #expect(id?.letters == [new.id, old.id])
        #expect(id?.source == .letter(new))
    }

    @Test func idMatchesTheThreePapersOnly() {
        let profile = profile()
        #expect(titles(profile.entries(matching: "ID")) == ["Passport", "ID card", "Driving licence"])
        #expect(titles(profile.entries(matching: "id card")) == ["ID card"])
        #expect(titles(profile.entries(matching: "Ausweis")) == ["ID card"])
        #expect(titles(profile.entries(matching: "papers")) == ["Passport", "ID card", "Driving licence"])
    }

    @Test func kindWordsAreWholeWordsAndTextNeedsThreeLetters() {
        let profile = profile()
        #expect(titles(profile.entries(matching: "car")) == ["VW Golf", "Opel Corsa"])
        #expect(titles(profile.entries(matching: "versicherung")) == ["Health insurance", "Personal liability insurance"])
        #expect(titles(profile.entries(matching: "sig")) == ["Health insurance"])
        #expect(titles(profile.entries(matching: "ida")) == ["Idastraße 4"])
        #expect(titles(profile.entries(matching: "l01x")) == ["ID card"])
        #expect(titles(profile.entries(matching: "Lindenstr wohnung")) == ["Lindenstr. 12, 10115 Berlin", "Lindenstr. 12"])
        #expect(profile.entries(matching: "pass").isEmpty, "Kind words never match by their start")
        #expect(profile.entries(matching: "").isEmpty)
    }

    @Test func accentsAndCaseDontMatter() {
        let profile = profile()
        #expect(titles(profile.entries(matching: "FUHRERSCHEIN")) == ["Driving licence"])
        #expect(titles(profile.entries(matching: "hauptstrasse")) == ["Hauptstraße 3, Augsburg"])
        #expect(titles(profile.entries(matching: "hauptstraße")) == ["Hauptstraße 3, Augsburg"])
        #expect(titles(profile.entries(matching: "idastrasse")) == ["Idastraße 4"])
        #expect(titles(profile.entries(matching: "augsbürg")) == ["Hauptstraße 3, Augsburg", "Idastraße 4"])
    }
}
