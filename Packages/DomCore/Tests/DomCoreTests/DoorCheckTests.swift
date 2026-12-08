@testable import DomCore
import Foundation
import Testing

struct DoorCheckTests {
    static let folders = ["Car", "Car/Insurance", "Car/Claims", "Apartment", "Apartment/Insurance", "Example Ventures", "Example Ventures/Tax"]

    static func door(_ id: String, _ folder: String, _ when: SortingRule.Conditions, made: Double = 0) -> SortingRule {
        SortingRule(id: id, created: .distantPast + made, folder: FolderPath(path: folder)!, when: when)
    }

    static func letter(
        _ n: Int, from sender: String = "Kestrel", to addressee: String? = nil, type: String = "Claim letter", text: String = ""
    ) -> DoorCheck.Letter {
        var details = FactsSample.letter(n, folder: "Car", date: nil, facts: nil, sender: sender, type: type)
        details.addressee = addressee
        return DoorCheck.Letter(details: details, text: text)
    }

    static func check(_ doors: [SortingRule], _ letters: [DoorCheck.Letter], folders: [String] = folders) -> DoorCheck {
        DoorCheck(rules: SortingRules(rules: doors), cardDoors: [], folders: folders, topics: .starter, letters: letters)
    }

    @Test func fitsCountsTheLettersADoorLetsIn() {
        let kestrel = Self.door("k", "Car", .init(sender: "Kestrel"))
        let letters = [Self.letter(1), Self.letter(2), Self.letter(3, from: "Norvik GmbH")]
        let result = Self.check([kestrel], letters).checkAll()["k"]
        #expect(result?.letters == [FactsSample.id(1), FactsSample.id(2)])
        #expect(result?.flags == [])
        #expect(result?.fitsLine(including: FactsSample.id(1)) == "Fits this letter and 1 you already have.")
        #expect(result?.fitsLine(including: FactsSample.id(3)) == "Fits 2 letters you have.")
        #expect(DoorCheck.Result().fitsLine(including: nil) == "Fits no letters you have yet.")
    }

    @Test func aDeeperDoorCountsOnlyWhatItsParentsLetIn() {
        let company = Self.door("ev", "Example Ventures", .init(addressee: "Example Ventures"))
        let tax = Self.door("tax", "Example Ventures/Tax", .init(type: "Tax assessment"))
        let letters = [
            Self.letter(1, from: "Finanzamt", to: "Example Ventures UG", type: "Tax assessment"),
            Self.letter(2, from: "Finanzamt", to: "Alex Example", type: "Tax assessment"),
        ]
        #expect(Self.check([company, tax], letters).checkAll()["tax"]?.letters == [FactsSample.id(1)])
        #expect(Self.check([tax], letters).checkAll()["tax"]?.count == 2, "A folder with no door lets every letter through")
    }

    @Test func twoDoorsAtOneLevelOverlapOnTheSameLetters() {
        let sender = Self.door("k", "Car/Claims", .init(sender: "Kestrel"), made: 1)
        let number = Self.door("n", "Apartment/Insurance", .init(number: "40-112-993"))
        let letters = [
            Self.letter(1, text: "Vertragsnummer 40-112-993"), Self.letter(2, text: "Vertragsnummer 40 112 993"), Self.letter(3),
        ]
        let results = Self.check([sender, number], letters).checkAll()
        let both = [FactsSample.id(1), FactsSample.id(2)]
        #expect(results["k"]?.flags == [.overlap(with: number, letters: both, wins: false)])
        #expect(results["n"]?.flags == [.overlap(with: sender, letters: both, wins: true)], "The older door wins a tie")
        #expect(results["k"]?.flags.first?.message(for: sender) == "Both ‘From Kestrel’ and ‘Has 40112993’ fit 2 letters. ‘Has 40112993’ wins.")
    }

    @Test func twoOverlappingDoorsThatReadTheSameNameTheirFolders() {
        let claims = Self.door("c", "Car/Claims", .init(sender: "Kestrel"), made: 1)
        let insurance = Self.door("i", "Apartment/Insurance", .init(sender: "Kestrel"))
        let results = Self.check([claims, insurance], [Self.letter(1, from: "Kestrel")]).checkAll()
        let messages = (results["c"]?.flags ?? []).map { $0.message(for: claims) } + (results["i"]?.flags ?? []).map { $0.message(for: insurance) }
        #expect(messages.contains { $0.hasPrefix("Both") && $0.contains("From Kestrel → Car") && $0.contains("From Kestrel → Apartment") })
        #expect(messages.contains { $0.hasPrefix("Never used") && $0.contains("From Kestrel → Apartment") })
    }

    @Test func doorsOnOneFolderOrAtAnotherLevelDontOverlap() {
        let a = Self.door("a", "Car", .init(sender: "Kestrel"))
        let b = Self.door("b", "Car", .init(type: "Claim letter"))
        let inside = Self.door("c", "Car/Claims", .init(sender: "Kestrel"))
        let results = Self.check([a, b, inside], [Self.letter(1)]).checkAll()
        #expect(results.values.allSatisfy { $0.flags.isEmpty })
        #expect(results["c"]?.count == 1)
    }

    @Test func aGoneFolderIsFlagged() {
        let gone = Self.door("g", "Garden", .init(sender: "Kestrel"))
        let fines = Self.door("f", "Car/Old fines", .init(sender: "Kestrel"))
        let topic = Self.door("t", "Car/Fines", .init(sender: "Kestrel"))
        let results = Self.check([gone, fines, topic], [Self.letter(1)]).checkAll()
        #expect(results["g"] == DoorCheck.Result(flags: [.folderGone(gone.folder, skipped: true)]))
        #expect(results["g"]?.flags.first?.message(for: gone) == "The folder Garden is gone; this rule is skipped.")
        #expect(results["f"]?.flags.contains(.folderGone(fines.folder, skipped: false)) == true)
        #expect(results["f"]?.count == 1)
        #expect(results["t"]?.flags.contains { if case .folderGone = $0 { true } else { false } } == false, "A topic on the list isn't gone")
    }

    @Test func aDraftTakesThePlaceOfItsDoor() {
        let saved = Self.door("k", "Car", .init(sender: "Kestrel"))
        var draft = saved
        draft.when = .init(sender: "Norvik GmbH")
        let check = Self.check([saved], [Self.letter(1), Self.letter(2, from: "Norvik GmbH")])
        #expect(check.check(draft).letters == [FactsSample.id(2)])
    }

    @Test func aCardDoorFitsByTheLetterLink() {
        let card = CardID(hex: "5f2c9e1a7b3d4e60")!
        let cardDoor = SortingRule(
            id: "card:x", folder: FolderPath(path: "Car/Insurance")!, when: .init(number: "40112993"), source: .card(card, slot: "insurance")
        )
        var details = FactsSample.letter(1, folder: "Car/Insurance", date: nil, facts: nil)
        details.accountNumber = AccountNumber(shown: "40-112-993", card: card, slot: "insurance")
        let check = DoorCheck(
            rules: SortingRules(), cardDoors: [cardDoor], folders: Self.folders, topics: .starter,
            letters: [DoorCheck.Letter(details: details, text: nil), Self.letter(2, text: "Vertragsnummer 40-112-993")]
        )
        #expect(check.checkAll()["card:x"]?.letters == [FactsSample.id(1)])
    }

    @Test func lettersAreTheReadOnesWithTheirTexts() {
        var inbox = FactsSample.letter(1, folder: DomFolder.inboxName, date: nil, facts: nil)
        inbox.state = .ready
        let filed = FactsSample.letter(2, folder: "Car", date: nil, facts: nil)
        let letters = DoorCheck.letters(items: [FactsSample.item(inbox), FactsSample.item(filed)]) { $0 == FactsSample.id(2) ? "Schaden" : nil }
        #expect(letters.map(\.id) == [FactsSample.id(1), FactsSample.id(2)])
        #expect(letters.map(\.text) == ["", "Schaden"])
    }
}
