@testable import DomCore
import Testing

struct FolderHomeTests {
    typealias S = FactsSample
    let today = Day(year: 2026, month: 11, day: 29)!
    let topics = TopicList.starter

    var vehicle: Facts {
        var facts = Facts(kind: .vehicle, thing: "VW Golf · K-AB 1234")
        facts["plate"] = .text("K-AB 1234")
        facts["makeAndModel"] = .text("VW Golf")
        facts["firstRegistration"] = .day(Day(year: 2019, month: 5, day: 2)!)
        return facts
    }

    var tuv: Facts {
        var facts = Facts(kind: .checkDue, thing: "VW Golf · K-AB 1234")
        facts["what"] = .text("TÜV")
        facts["lastDone"] = .day(Day(year: 2026, month: 3, day: 1)!)
        facts["nextDue"] = .day(Day(year: 2036, month: 3, day: 1)!)
        return facts
    }

    var lease: Facts {
        var facts = Facts(kind: .lease, thing: "Lindenstr. 12", extra: [ExtraFact(label: "Parking space", value: "no. 14")])
        facts["landlord"] = .text("Hausverwaltung Meier")
        facts["sizeSquareMetres"] = .number(72)
        facts["rooms"] = .number(3)
        facts["rent"] = .amount(Amount(minor: 145_000, currency: "EUR"))
        facts["deposit"] = .amount(Amount(minor: 435_000, currency: "EUR"))
        return facts
    }

    func letters() -> [DocumentDetails] {
        var new = S.letter(2, folder: "Car/Insurance", date: Day(year: 2026, month: 11, day: 12), facts: S.insurance(end: Day(year: 2036, month: 12, day: 31)))
        new.replaces = nil
        return [
            S.letter(1, folder: "Car/Insurance", date: Day(year: 2025, month: 11, day: 10), facts: S.insurance(end: Day(year: 2035, month: 12, day: 31))),
            new,
            S.letter(3, folder: "Car/Repairs & Service", date: Day(year: 2026, month: 3, day: 1), facts: tuv, sender: "TÜV Süd", type: "Inspection report"),
            S.letter(4, folder: "Car/Purchase & Leasing", date: Day(year: 2019, month: 5, day: 2), facts: vehicle, sender: "KBA", type: "Registration"),
            S.letter(5, folder: "Apartment/Rent", date: Day(year: 2024, month: 2, day: 1), facts: lease, sender: "Hausverwaltung Meier", type: "Lease"),
            S.letter(6, folder: "Car", date: Day(year: 2026, month: 1, day: 5), facts: nil, sender: "HKV", type: "Letter"),
        ]
    }

    func home(_ path: String, _ letters: [DocumentDetails]) -> FolderHome {
        FolderHome(path: path, items: letters.map(S.item), topics: topics, today: today)
    }

    @Test func topFolderGroupsAcrossTopicSubfolders() {
        let home = home("Car", letters())
        #expect(home.groups.map(\.title) == ["VW Golf · K-AB 1234"])
        #expect(home.groups[0].subfolder == nil)
        #expect(home.groups[0].tiles.map(\.id) == [S.id(4), S.id(2), S.id(1), S.id(3)])
        #expect(home.groups[0].tiles.map(\.kind) == [.vehicle, .insurance, .insurance, .checkDue])
        #expect(home.letterCount == 4)
        #expect(home.toCheck.map { [$0.letter.id, $0.old.id] } == [[S.id(2), S.id(1)]])
    }

    @Test func subfolderOnlyItsOwnTree() {
        let home = home("Car/Insurance", letters())
        #expect(home.groups.flatMap(\.tiles).map(\.id) == [S.id(2), S.id(1)])
        #expect(home.groups[0].subfolder == nil)
        #expect(self.home("Apartment/Insurance", letters()).isEmpty)
    }

    @Test func replacedLettersAreLeftOutOnceTheNewOneIsFiled() {
        var all = letters()
        all[1].replaces = S.id(1)
        var home = home("Car", all)
        #expect(home.groups[0].tiles.map(\.id) == [S.id(4), S.id(2), S.id(3)])
        #expect(home.groups[0].tiles[1].source == FolderHome.Source(
            sender: "Kestrel", type: "Insurance policy", date: Day(year: 2026, month: 11, day: 12)!, replaces: Day(year: 2025, month: 11, day: 10)
        ))
        #expect(home.toCheck.isEmpty)

        all[1].folder = DomFolder.inboxName
        home = self.home("Car", all)
        #expect(home.groups[0].tiles.map(\.id) == [S.id(4), S.id(1), S.id(3)])
        #expect(home.toCheck.isEmpty)
    }

    @Test func noThingGoesUnderTheFolderNameFirst() {
        var all = letters()
        all[2].facts?.thing = nil
        let home = home("Car", all)
        #expect(home.groups.map(\.title) == ["Car", "VW Golf · K-AB 1234"])
        #expect(home.groups[0].tiles.map(\.id) == [S.id(3)])
    }

    @Test func groupTitleIsTheNewestSpelling() {
        var all = letters()
        all[3].facts?.thing = "vw golf k-ab 1234"
        #expect(home("Car", all).groups.map(\.title) == ["VW Golf · K-AB 1234"])
        all[1].facts?.thing = "VW GOLF K-AB1234"
        #expect(home("Car", all).groups.map(\.title) == ["VW GOLF K-AB1234"])
        all[1].facts?.thing = "Fiat 500"
        #expect(home("Car", all).groups.map(\.title) == ["Fiat 500", "VW Golf · K-AB 1234"])
    }

    @Test func subfolderLineOnlyForANonTopicSubfolder() {
        var payslipFacts = Facts(kind: .contract, thing: "Norvik job")
        payslipFacts["provider"] = .text("Norvik GmbH")
        let contract = S.letter(7, folder: "Work/Norvik GmbH/Payroll", date: Day(year: 2026, month: 1, day: 1), facts: payslipFacts)
        var oldFolder = S.letter(8, folder: "Car/Kestrel", date: Day(year: 2024, month: 1, day: 1), facts: S.insurance(thing: "Fiat 500"))
        oldFolder.sender = "Kestrel"
        #expect(home("Work", [contract]).groups[0].subfolder == "Work › Norvik GmbH")
        #expect(home("Work/Norvik GmbH", [contract]).groups[0].subfolder == nil)
        let car = home("Car", letters() + [oldFolder])
        #expect(car.groups.first { $0.title == "Fiat 500" }?.subfolder == "Car › Kestrel")
        #expect(car.groups.first { $0.title == "VW Golf · K-AB 1234" }?.subfolder == nil)
        #expect(home("Apartment", letters()).groups[0].subfolder == nil)
    }

    @Test func tileRowsPerKind() {
        let car = home("Car", letters())
        let tiles = Dictionary(uniqueKeysWithValues: car.groups[0].tiles.map { ($0.id, $0) })
        let insurance = tiles[S.id(2)]!
        #expect(insurance.heading == "Car insurance")
        #expect(insurance.provider == "Kestrel")
        #expect(insurance.rows == [
            FolderHome.Row(label: "Per year", value: .amount(Amount(minor: 61200, currency: "EUR"))),
            FolderHome.Row(label: "Runs until", value: .day(Day(year: 2036, month: 12, day: 31)!)),
            FolderHome.Row(label: "Cancel by", value: .day(Day(year: 2036, month: 11, day: 30)!)),
        ])
        #expect(tiles[S.id(3)]!.rows == [
            FolderHome.Row(label: "Last done", value: .day(Day(year: 2026, month: 3, day: 1)!)),
            FolderHome.Row(label: "Next due", value: .day(Day(year: 2036, month: 3, day: 1)!)),
        ])
        #expect(tiles[S.id(4)]!.provider == "K-AB 1234")
        #expect(tiles[S.id(4)]!.rows.map(\.label) == ["Make and model", "First registration"])

        let apartment = home("Apartment", letters()).groups[0].tiles[0]
        #expect(apartment.heading == "Lease")
        #expect(apartment.rows.map(\.label) == ["Size (m²)", "Rooms", "Rent"])
        #expect(apartment.extra == [ExtraFact(label: "Parking space", value: "no. 14")])
    }

    @Test func comingUpSoonestFirst() {
        let home = home("Car", letters())
        #expect(home.comingUp.map(\.id) == [S.id(1), S.id(3), S.id(2)])
        #expect(home.comingUp.map(\.deadline.title) == ["Last day to cancel Kestrel car insurance", "Book TÜV", "Last day to cancel Kestrel car insurance"])
        #expect(home.comingUp.map(\.deadline.day) == [Day(year: 2035, month: 11, day: 30)!, Day(year: 2036, month: 3, day: 1)!, Day(year: 2036, month: 11, day: 30)!])
    }

    @Test func toCheckListsSuggestionsWhoseNewLetterIsInTheTree() {
        var all = letters()
        all[1].folder = DomFolder.inboxName
        #expect(home("Car", all).toCheck.isEmpty)
        #expect(home("Car/Insurance", letters()).toCheck.map(\.id) == [S.id(2)])
    }

    @Test func emptyWithoutFacts() {
        let home = home("Work", letters())
        #expect(home.isEmpty)
        #expect(home.letterCount == 0)
    }

    @Test func readFolderAgainTakesTheWholeTreeAndCountsWhatIsLeft() {
        var all = letters()
        all[2].readFactsAgain = .now
        all[3].readAgain = .now
        all.append(S.letter(7, folder: DomFolder.inboxName, date: Day(year: 2026, month: 11, day: 1), facts: nil))
        let car = home("Car", all)
        #expect(Set(car.lettersToReadAgain) == [S.id(1), S.id(2), S.id(3), S.id(6)])
        #expect(car.readingAgain == 1)
        #expect(home("Apartment", all).readingAgain == 0)
        #expect(home("Apartment", all).lettersToReadAgain == [S.id(5)])
    }
}
