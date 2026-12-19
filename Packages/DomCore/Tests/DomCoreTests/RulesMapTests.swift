@testable import DomCore
import Foundation
import Testing

struct RulesMapTests {
    static let folders = [
        "Apartment", "Bank & Tax", "Car", "Car/Claims", "Car/Insurance", "Car/Insurance/Kestrel", "Example Ventures", "Example Ventures/Tax",
        "Health",
    ]

    static let company = DoorCheckTests.door("ev", "Example Ventures", .init(addressee: "Example Ventures"))
    static let kestrel = DoorCheckTests.door("k", "car/claims", .init(sender: "Kestrel"), made: 1)
    static let older = DoorCheckTests.door("o", "Car/Claims", .init(sender: "HKV"), made: 0)
    static let fines = DoorCheckTests.door("f", "Car/Fines", .init(words: "Bussgeld"), made: 2)
    static let pension = DoorCheckTests.door("p", "Health/Pension", .init(sender: "Rentenkasse"))
    static let gone = DoorCheckTests.door("g", "Old/Stuff", .init(sender: "Nobody"))
    static let card = SortingRule(
        id: "card:5f2c9e1a7b3d4e60:car", folder: FolderPath(path: "Car/Insurance")!, when: .init(number: "40112993"),
        source: .card(CardID(hex: "5f2c9e1a7b3d4e60")!, slot: "car")
    )
    static let idea = RuleIdea(kind: .from, name: "Norvik GmbH", folder: FolderPath(path: "Example Ventures/Tax")!, count: 4)

    static func map(
        _ doors: [SortingRule] = [company, kestrel, older, fines, pension, gone, card], unmade: Set<String> = ["Health/Pension", "Health/Doctors"],
        results: [String: DoorCheck.Result] = [:]
    ) -> RulesMap {
        RulesMap(doors: doors, ideas: [idea], folders: folders, unmade: unmade, itemFolders: [], results: results)
    }

    static func names(_ nodes: [RulesMap.Node]) -> [String] {
        nodes.map(\.folder.name)
    }

    @Test func everyFolderOnDiskInFolderListOrderThreeLevels() throws {
        let map = Self.map([])
        #expect(Self.names(map.nodes) == ["Apartment", "Bank & Tax", "Car", "Example Ventures", "Health"])
        let car = try #require(map.node(for: FolderPath(path: "Car")!))
        #expect(Self.names(car.children) == ["Claims", "Insurance"])
        #expect(Self.names(car.children[1].children) == ["Kestrel"])
        #expect(map.node(for: FolderPath(path: "Health")!)?.children.isEmpty == true, "Topics not made yet without a rule are left out")
        #expect(map.nodes.allSatisfy { !$0.isGone && !$0.isUnmade && $0.doors.isEmpty })
    }

    @Test func goneAndUnmadeFoldersShowOnlyWithARule() throws {
        let map = Self.map()
        let fines = try #require(map.node(for: FolderPath(path: "Car/Fines")!))
        #expect(fines.isGone && !fines.isUnmade)
        let pension = try #require(map.node(for: FolderPath(path: "Health/Pension")!))
        #expect(pension.isUnmade && !pension.isGone)
        #expect(map.node(for: FolderPath(path: "Health/Doctors")!) == nil)
        let old = try #require(map.nodes.first { $0.folder.name == "Old" })
        #expect(old.isGone && old.doors.isEmpty && old.children.map(\.doors.first?.id) == ["g"])
    }

    @Test func doorsSitOnTheirFolderInWalkOrderSpelledAsOnDisk() throws {
        let results = ["k": DoorCheck.Result(letters: [FactsSample.id(1)])]
        let claims = try #require(Self.map(results: results).node(for: FolderPath(path: "Car/Claims")!))
        #expect(claims.folder.path == "Car/Claims")
        #expect(claims.doors.map(\.id) == ["o", "k"])
        #expect(claims.doors[1].count == 1)
        #expect(claims.doors[0].count == nil)
        #expect(Self.map().node(for: FolderPath(path: "Car/Insurance")!)?.doors.map(\.id) == [Self.card.id])
    }

    @Test func ideasSitOnTheirFolder() {
        #expect(Self.map().node(for: FolderPath(path: "Example Ventures/Tax")!)?.ideas == [Self.idea])
        #expect(Self.map().node(for: FolderPath(path: "Example Ventures")!)?.ideas.isEmpty == true)
    }

    @Test func thingsListAnOverlapOnceOnTheDoorThatLoses() {
        let letters = [FactsSample.id(1)]
        let results = [
            Self.card.id: DoorCheck.Result(letters: letters, flags: [.overlap(with: Self.kestrel, letters: letters, wins: true)]),
            "k": DoorCheck.Result(letters: letters, flags: [.overlap(with: Self.card, letters: letters, wins: false)]),
            "f": DoorCheck.Result(flags: [.folderGone(Self.fines.folder, skipped: false)]),
        ]
        let map = Self.map(results: results)
        #expect(map.things.map(\.door.id) == ["k", "f"])
        #expect(map.block(id: "k")?.flags.count == 1)
        #expect(map.block(id: Self.card.id)?.count == 1)
        #expect(map.block(id: "missing") == nil)
    }

    @Test func thePathRunsFromTheTopDown() {
        let path = Self.map().path(to: FolderPath(path: "car/insurance/kestrel")!)
        #expect(path.map(\.path) == ["Car", "Car/Insurance", "Car/Insurance/Kestrel"])
    }

    @Test func aTopicNotMadeYetIsSpelledAsTheListSpellsIt() throws {
        let visa = DoorCheckTests.door("v", "travel/visa", .init(sender: "Embassy"))
        let map = RulesMap(doors: [visa], ideas: [], folders: [], unmade: ["Travel", "Travel/Visa"], itemFolders: [], results: [:])
        let travel = try #require(map.nodes.first)
        #expect(travel.folder.path == "Travel" && travel.isUnmade)
        #expect(travel.children.map(\.folder.path) == ["Travel/Visa"])
    }

    @Test func aCardReadsUpToTwoSentencesThenHowManyMore() throws {
        let claims = try #require(Self.map().node(for: FolderPath(path: "Car/Claims")!))
        #expect(claims.rulesLine == "Letters from HKV · letters from Kestrel")
        let more = [DoorCheckTests.door("a", "Car", .init(sender: "A1")), DoorCheckTests.door("b", "Car", .init(sender: "B1")),
                    DoorCheckTests.door("c", "Car", .init(sender: "C1")), DoorCheckTests.door("d", "Car", .init(sender: "D1"))]
        let car = try #require(Self.map(more).node(for: FolderPath(path: "Car")!))
        #expect(car.rulesLine.hasSuffix(" · and 2 more"))
        #expect(car.rulesLine.components(separatedBy: " · ").count == 3)
        #expect(Self.map([]).nodes[0].rulesLine == "No rule · the AI decides")
    }

    @Test func voiceOverNamesTheFolderWhereItSitsAndItsRules() throws {
        let map = Self.map()
        #expect(map.node(for: FolderPath(path: "Car/Claims")!)?.spokenLabel
            == "Folder Claims, in Car, 2 rules: Letters from HKV; Letters from Kestrel")
        #expect(map.node(for: FolderPath(path: "Example Ventures")!)?.spokenLabel
            == "Folder Example Ventures, 1 rule: Letters for Example Ventures")
        #expect(map.node(for: FolderPath(path: "Apartment")!)?.spokenLabel == "Folder Apartment, no rule, the AI decides")
        #expect(map.node(for: FolderPath(path: "Car/Fines")!)?.spokenLabel.hasPrefix("Folder Fines, in Car, gone, 1 rule") == true)
        #expect(map.node(for: FolderPath(path: "Health/Pension")!)?.spokenLabel.hasPrefix("Folder Pension, in Health, not made yet") == true)
    }

    @Test func toCheckCountsWhatThingsToCheckLists() {
        let letters = [FactsSample.id(1)]
        let results = [
            Self.card.id: DoorCheck.Result(letters: letters, flags: [.overlap(with: Self.kestrel, letters: letters, wins: true)]),
            "k": DoorCheck.Result(letters: letters, flags: [.overlap(with: Self.card, letters: letters, wins: false), .neverFires(by: Self.older)]),
        ]
        let map = Self.map(results: results)
        #expect(map.node(for: FolderPath(path: "Car/Insurance")!)?.toCheck == 0)
        #expect(map.node(for: FolderPath(path: "Car/Claims")!)?.toCheck == 2)
    }

    @Test func emptyOnlyWithoutAnyDoor() {
        #expect(Self.map([]).isEmpty)
        #expect(!Self.map([Self.kestrel]).isEmpty, "A door on a subfolder counts")
    }

    @Test func linksRunFromInboxToEveryFolderTopDown() {
        let links = Self.map([]).links
        #expect(links.count == Self.folders.count)
        #expect(links.first.map { $0.from == nil && $0.to == "apartment" } == true)
        #expect(links.contains { $0.from == "car/insurance" && $0.to == "car/insurance/kestrel" })
        #expect(links.filter { $0.from == nil }.count == 5)
    }

    @Test func anElbowLeavesTheRightEdgeTurnsMidGapAndEntersTheLeftEdge() {
        let inbox = CGRect(x: 0, y: 0, width: 100, height: 60)
        let beside = CGRect(x: 148, y: 0, width: 200, height: 90)
        let below = CGRect(x: 148, y: 110, width: 200, height: 30)
        #expect(RulesMap.elbow(from: inbox, to: beside) == [
            CGPoint(x: 100, y: 22), CGPoint(x: 124, y: 22), CGPoint(x: 124, y: 22), CGPoint(x: 148, y: 22),
        ])
        #expect(RulesMap.elbow(from: inbox, to: below) == [
            CGPoint(x: 100, y: 22), CGPoint(x: 124, y: 22), CGPoint(x: 124, y: 125), CGPoint(x: 148, y: 125),
        ])
    }
}
