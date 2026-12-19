@testable import DomCore
import Foundation
import Testing

struct DoorSchemeTests {
    static let folders = [
        "Apartment", "Bank & Tax", "Car", "Car/Claims", "Car/Insurance", "Car/Repairs", "Example Ventures", "Example Ventures/Tax",
        "Example Ventures/Registry & Legal", "Health",
    ]

    static let company = DoorCheckTests.door("ev", "Example Ventures", .init(addressee: "Example Ventures"))
    static let tax = DoorCheckTests.door("tax", "Example Ventures/Tax", .init(type: "Tax assessment"))
    static let bank = DoorCheckTests.door("nb", "Bank & Tax", .init(sender: "Norvik Bank"))
    static let kestrel = DoorCheckTests.door("k", "Car/Claims", .init(sender: "Kestrel"), made: 1)
    static let fines = DoorCheckTests.door("f", "Car/Fines", .init(words: "Bussgeld"), made: 2)
    static let card = SortingRule(
        id: "card:5f2c9e1a7b3d4e60:car", folder: FolderPath(path: "Car/Insurance")!, when: .init(number: "40112993"),
        source: .card(CardID(hex: "5f2c9e1a7b3d4e60")!, slot: "car")
    )
    static let idea = RuleIdea(kind: .from, name: "Norvik GmbH", folder: FolderPath(path: "Example Ventures/Registry & Legal")!, count: 4)

    static func scheme(
        _ doors: [SortingRule] = [company, tax, bank, kestrel, fines, card], ideas: [RuleIdea] = [idea],
        unmade: Set<String> = [], results: [String: DoorCheck.Result] = [:]
    ) -> DoorScheme {
        DoorScheme(doors: doors, ideas: ideas, folders: folders, unmade: unmade, results: results)
    }

    static func names(_ branches: [DoorScheme.Branch]) -> [String] {
        branches.map(\.folder.name)
    }

    @Test func topFoldersFollowTheDoorTheWalkTriesFirst() {
        let root = Self.scheme().root
        #expect(root.parent == nil)
        #expect(root.depth == 1)
        #expect(Self.names(root.branches) == ["Car", "Example Ventures", "Bank & Tax"], "Car's card door ranks before a To door")
        #expect(root.branches[0].doors.isEmpty, "Car has no door: it lets letters through")
        #expect(root.branches[1].doors.map(\.id) == ["ev"])
        #expect(root.branches[2].doors.map(\.position) == [2])
        #expect(root.doorCount == 2)
        #expect(Self.names(root.folded) == ["Apartment", "Health"])
        #expect(root.branches[2].inside == nil)
    }

    @Test func insideAFolderTheDoorsLeadToItsSubfolders() throws {
        let car = try #require(Self.scheme().root.branches.first?.inside)
        #expect(car.parent?.path == "Car")
        #expect(car.depth == 2)
        #expect(Self.names(car.branches) == ["Insurance", "Claims", "Fines"])
        #expect(car.branches.map { $0.doors.map(\.position) } == [[1], [2], [3]])
        #expect(car.branches.map(\.isGone) == [false, false, true])
        #expect(Self.names(car.folded) == ["Repairs"])
    }

    @Test func suggestedDoorsShowAfterYoursWithTheLettersThatAgree() throws {
        let results = ["tax": DoorCheck.Result(letters: [FactsSample.id(1)])]
        let company = try #require(Self.scheme(results: results).root.branches.first { $0.folder.name == "Example Ventures" }?.inside)
        #expect(Self.names(company.branches) == ["Tax", "Registry & Legal"])
        let tax = company.branches[0].doors[0], suggested = company.branches[1].doors[0]
        #expect(tax.count == 1)
        #expect(!tax.isSuggested)
        #expect(suggested.isSuggested)
        #expect(suggested.count == 4)
        #expect(suggested.flags.isEmpty)
        #expect(suggested.id == "idea:\(Self.idea.id)")
        #expect(suggested.door.summary == "Letters from Norvik GmbH")
    }

    @Test func thingsToCheckListAnOverlapOnceOnTheDoorThatLoses() {
        let letters = [FactsSample.id(1)]
        let results = [
            Self.card.id: DoorCheck.Result(letters: letters, flags: [.overlap(with: Self.kestrel, letters: letters, wins: true)]),
            "k": DoorCheck.Result(letters: letters, flags: [.overlap(with: Self.card, letters: letters, wins: false)]),
            "f": DoorCheck.Result(flags: [.folderGone(Self.fines.folder, skipped: false)]),
        ]
        let scheme = Self.scheme(results: results)
        #expect(scheme.things.map(\.door.id) == ["k", "f"])
        #expect(scheme.things[1].message == "The folder Car › Fines is gone. Filing a letter here makes it again.")
        #expect(scheme.block(id: "k")?.flags.count == 1)
        #expect(scheme.block(id: Self.card.id)?.count == 1)
        #expect(Set(scheme.things.map(\.id)).count == 2)
    }

    @Test func noDoorsFoldsEveryTopFolder() {
        let scheme = Self.scheme([], ideas: [])
        #expect(scheme.isEmpty)
        #expect(scheme.things.isEmpty)
        #expect(Self.names(scheme.root.folded) == ["Apartment", "Bank & Tax", "Car", "Example Ventures", "Health"])
    }

    @Test func plusOnlyWhereThereAreFoldersInside() throws {
        let scheme = Self.scheme(unmade: ["Apartment/Insurance"])
        let car = try #require(scheme.root.branches.first)
        #expect(car.canAdd)
        #expect(scheme.root.branches.first { $0.folder.name == "Bank & Tax" }?.canAdd == false)
        #expect(scheme.root.folded.first { $0.folder.name == "Apartment" }?.canAdd == true, "A topic on the list counts")
        #expect(car.inside?.branches.first { $0.folder.name == "Fines" }?.canAdd == false)
    }

    @Test func aFolderDeepInsideKeepsEveryLevelAbove() throws {
        let deep = DoorCheckTests.door("d", "Example Ventures/Tax/2026", .init(words: "Steuerbescheid"))
        let root = Self.scheme([deep], ideas: []).root
        #expect(Self.names(root.branches) == ["Example Ventures"])
        let tax = try #require(root.branches[0].inside?.branches.first)
        #expect(tax.folder.name == "Tax")
        #expect(tax.doors.isEmpty)
        let year = try #require(tax.inside?.branches.first)
        #expect(year.doors.map(\.id) == ["d"])
        #expect(year.isGone)
        #expect(!year.canAdd)
    }
}
