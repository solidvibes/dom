@testable import DomCore
import Foundation
import Testing

/// `.dom/rules.json` is shared with 1.1.0 (App Store iPhone app, Dom on the Mac, the installed Dom Sorter), here the
/// frozen `RuleStore110`. 1.1.0 must keep reading the simple rules, keep `doors` and `created`, and never drop them.
struct RuleStore110Tests {
    let current = Date(timeIntervalSince1970: 1_793_481_243)

    func old(_ f: DomFixture, at date: Date, conflicts: ConflictVersions = .iCloud) -> RuleStore110 {
        RuleStore110(folder: f.folder, conflicts: conflicts) { date }
    }

    func new(_ f: DomFixture, at date: Date, conflicts: ConflictVersions = .iCloud) -> RuleStore {
        RuleStore(folder: f.folder, conflicts: conflicts) { date }
    }

    func fields(_ url: URL) throws -> DetailsStore.Fields {
        try JSONDecoder().decode(DetailsStore.Fields.self, from: Data(contentsOf: url))
    }

    func list(_ key: String, _ url: URL) throws -> [DetailsStore.Fields] {
        guard case .array(let items)? = try fields(url)[key] else { return [] }
        return items.compactMap { if case .object(let entry) = $0 { entry } else { nil } }
    }

    func setModified(_ date: Date, _ url: URL) throws {
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: url.path(percentEncoded: false))
    }

    static let tax = SortingRule(
        id: "tax", folder: FolderPath(path: "Bank & Tax/Tax")!, when: .init(words: "Steuerbescheid", sender: "Finanzamt"),
        then: .init(labels: ["Tax"], reminderOff: true, asIs: .init(type: "Tax assessment", sender: "Finanzamt"))
    )

    static func rule110(_ id: String, _ kind: Rule110.Kind, _ name: String, _ folder: String) -> Rule110 {
        Rule110(id: id, kind: kind, name: name, folder: FolderPath(path: folder)!)
    }

    // MARK: A file 1.1.0 wrote

    @Test func aTodayShapeFileReadsAsDoorsInTodaysOrder() throws {
        let f = try DomFixture()
        let old = old(f, at: current)
        try old.add(Self.rule110("c", .from, "Kestrel", "Car"))
        try old.add(Self.rule110("a", .to, "Example Ventures", "Example Ventures"))
        try old.add(Self.rule110("b", .from, "Finanzamt", "Bank & Tax"))

        let rules = RuleStore(folder: f.folder).read()
        #expect(rules.rules.map(\.id) == ["c", "a", "b"])
        #expect(rules.rules.map(\.created) == [.distantPast, .distantPast + 1, .distantPast + 2])
        #expect(rules.rules.map(\.fromOrTo?.kind) == [.from, .to, .from])
        #expect(rules.rules.allSatisfy { $0.isSimple })
        #expect(rules.ranked.map(\.id) == ["a", "c", "b"], "A To rule first, then today's order")
    }

    @Test func createdIsBackFilledOnceThenAnOlderBuildsNewRuleGetsTheFilesDate() throws {
        let f = try DomFixture()
        try old(f, at: current).add(Self.rule110("a", .from, "Kestrel", "Car"))
        try old(f, at: current).add(Self.rule110("b", .from, "Finanzamt", "Bank & Tax"))
        try new(f, at: current + 60).add(SortingRule(id: "c", kind: .from, name: "Lichtwerke", folder: FolderPath(path: "Apartment")!))
        #expect(try list("rules", f.folder.rulesURL).map { $0["created"] } == [
            .string(Date.distantPast.formatted(.iso8601WithFractions)), .string((Date.distantPast + 1).formatted(.iso8601WithFractions)),
            .string((current + 60).formatted(.iso8601WithFractions)),
        ])

        try old(f, at: current + 120).add(Self.rule110("d", .from, "Stadtwerke", "Apartment"))
        try setModified(current + 180, f.folder.rulesURL)
        let read = RuleStore(folder: f.folder).read()
        #expect(read.rule(id: "d")?.created == current + 180)
        #expect(read.rule(id: "a")?.created == .distantPast, "Kept from the first write")
    }

    @Test func anOlderBuildsNewerCopyWithoutCreatedKeepsTheBackFill() throws {
        let f = try DomFixture()
        try old(f, at: current).add(Self.rule110("a", .from, "Kestrel", "Car"))
        try old(f, at: current).add(Self.rule110("b", .from, "Finanzamt", "Bank & Tax"))
        let copy = f.folder.dataFolder.appending(path: "rules 2.json")
        try FileManager.default.copyItem(at: f.folder.rulesURL, to: copy)
        try new(f, at: current + 60).add(SortingRule(id: "c", kind: .from, name: "Lichtwerke", folder: FolderPath(path: "Apartment")!))
        try setModified(current + 60, f.folder.rulesURL)
        try setModified(current + 120, copy)

        let read = RuleStore(folder: f.folder).read()
        #expect(read.rule(id: "a")?.created == .distantPast)
        #expect(read.rule(id: "b")?.created == .distantPast + 1, "Today's order stays the tie-break")
    }

    // MARK: A file this build wrote, in 1.1.0's hands

    @Test func olderBuildsKeepDoorsAndCreatedThroughAWrite() throws {
        let f = try DomFixture()
        let store = new(f, at: current)
        try store.add(SortingRule(id: "a", kind: .from, name: "Kestrel", folder: FolderPath(path: "Car")!))
        try store.add(Self.tax)
        let doors = try fields(f.folder.rulesURL)["doors"]
        #expect(try list("doors", f.folder.rulesURL).map { $0["id"] } == [.string("tax")])

        let old = old(f, at: current + 60)
        #expect(old.read().map(\.id) == ["a"], "1.1.0 applies only the simple rule")
        try old.add(Self.rule110("b", .to, "Example Ventures", "Example Ventures"))
        try old.update(Self.rule110("a", .from, "Kestrel Group", "Car"))
        #expect(try fields(f.folder.rulesURL)["doors"] == doors)
        let written = try list("rules", f.folder.rulesURL)
        #expect(written.first { $0["id"] == .string("a") }?["created"] == .string(current.formatted(.iso8601WithFractions)))

        let read = RuleStore(folder: f.folder).read()
        #expect(Set(read.rules.map(\.id)) == ["a", "b", "tax"])
        #expect(read.rule(id: "tax")?.then.asIs?.type == "Tax assessment")
        #expect(read.rule(id: "a")?.created == current)
        #expect(read.rule(id: "a")?.fromOrTo?.name == "Kestrel Group")
    }

    @Test func olderBuildsKeepDoorsAndCreatedThroughAConflictMerge() throws {
        let f = try DomFixture()
        try new(f, at: current).add(SortingRule(id: "a", kind: .from, name: "Kestrel", folder: FolderPath(path: "Car")!))
        try new(f, at: current).add(Self.tax)
        let doors = try fields(f.folder.rulesURL)["doors"]

        let other = try DomFixture()
        try FileManager.default.createDirectory(at: other.folder.dataFolder, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: f.folder.rulesURL, to: other.folder.rulesURL)
        try old(other, at: current + 60).add(Self.rule110("b", .from, "Finanzamt", "Bank & Tax"))
        try old(f, at: current + 30).add(Self.rule110("c", .from, "Lichtwerke", "Apartment"))

        let fake = ConflictVersionsTests.FakeVersions()
        fake.versions = [.init(url: other.folder.rulesURL, modified: current + 60, isLocal: true)]
        let old = old(f, at: current + 90, conflicts: fake.seam(currentModified: current + 30))
        #expect(Set(old.read().map(\.id)) == ["a", "b", "c"])
        #expect(fake.resolved == [other.folder.rulesURL])
        #expect(try fields(f.folder.rulesURL)["doors"] == doors)
        #expect(try list("rules", f.folder.rulesURL).first { $0["id"] == .string("a") }?["created"] != nil)
        #expect(Set(RuleStore(folder: f.folder).read().rules.map(\.id)) == ["a", "b", "c", "tax"])
    }

    // MARK: Placement

    @Test func aDoorIsBornInRulesOnlyWhenSimpleWithNoDoorAbove() throws {
        let f = try DomFixture()
        let store = new(f, at: current)
        try store.add(SortingRule(id: "company", kind: .to, name: "Example Ventures", folder: FolderPath(path: "Example Ventures")!))
        try store.add(SortingRule(id: "inside", kind: .from, name: "Kestrel", folder: FolderPath(path: "Example Ventures/Insurance")!))
        try store.add(SortingRule(id: "car", kind: .from, name: "Kestrel", folder: FolderPath(path: "Car")!))
        var labelled = SortingRule(id: "labelled", kind: .from, name: "Lichtwerke", folder: FolderPath(path: "Apartment")!)
        labelled.then.labels = ["Energy"]
        try store.add(labelled)
        #expect(try list("rules", f.folder.rulesURL).compactMap { $0["id"] } == [.string("company"), .string("car")])
        #expect(Set(try list("doors", f.folder.rulesURL).compactMap { if case .string(let id)? = $0["id"] { id } else { nil } }) == ["inside", "labelled"])
    }

    @Test func aDoorLeavesRulesOnceWithANewIDAndATombstone() throws {
        let f = try DomFixture()
        try new(f, at: current).add(SortingRule(id: "a", kind: .from, name: "Kestrel", folder: FolderPath(path: "Car")!))
        var door = try #require(RuleStore(folder: f.folder).read().rule(id: "a"))
        door.when.type = "Invoice"
        let id = try #require(try new(f, at: current + 60).update(door))
        #expect(id != "a")
        #expect(try list("rules", f.folder.rulesURL).isEmpty)
        #expect(try list("doors", f.folder.rulesURL).map { $0["id"] } == [.string(id)])
        guard case .object(let removed)? = try fields(f.folder.rulesURL)["removed"] else { Issue.record("removed shape"); return }
        #expect(removed.keys.sorted() == ["a"])
        let moved = try #require(RuleStore(folder: f.folder).read().rule(id: id))
        #expect(moved.created == current, "Keeps its age")

        var simple = moved
        simple.when.type = nil
        #expect(try new(f, at: current + 120).update(simple) == id, "Never moves back")
        #expect(try list("doors", f.folder.rulesURL).map { $0["id"] } == [.string(id)])
        #expect(old(f, at: current + 180).read().isEmpty, "1.1.0 no longer applies it")
    }

    @Test func aSimpleEditUnderANewParentDoorMoves() throws {
        let f = try DomFixture()
        let child = SortingRule(id: "child", kind: .from, name: "Kestrel", folder: FolderPath(path: "Example Ventures/Insurance")!)
        try new(f, at: current).add(child)
        try new(f, at: current + 60).add(SortingRule(id: "parent", kind: .to, name: "Example Ventures", folder: FolderPath(path: "Example Ventures")!))
        #expect(try list("rules", f.folder.rulesURL).count == 2, "Adding a parent door never moves its children")

        var edited = child
        edited.when.sender = "Kestrel Group"
        let id = try #require(try new(f, at: current + 120).update(edited))
        #expect(id != "child")
        #expect(try list("rules", f.folder.rulesURL).map { $0["id"] } == [.string("parent")])
    }

    @Test func aParentAddedWhileAChildIsEditedElsewhereLeavesOneChildInRules() throws {
        let f = try DomFixture()
        let child = SortingRule(id: "child", kind: .from, name: "Kestrel", folder: FolderPath(path: "Example Ventures/Insurance")!)
        try new(f, at: current).add(child)
        let other = try DomFixture()
        try FileManager.default.createDirectory(at: other.folder.dataFolder, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: f.folder.rulesURL, to: other.folder.rulesURL)

        try new(f, at: current + 60).add(SortingRule(
            id: "parent", folder: FolderPath(path: "Example Ventures")!, when: .init(addressee: "Example Ventures"), then: .init(labels: ["Example Ventures"])
        ))
        var edited = child
        edited.when.sender = "Kestrel Group"
        #expect(try new(other, at: current + 120).update(edited) == "child", "That device sees no parent")

        let fake = ConflictVersionsTests.FakeVersions()
        fake.versions = [.init(url: other.folder.rulesURL, modified: current + 120, isLocal: true)]
        let read = RuleStore(folder: f.folder, conflicts: fake.seam(currentModified: current + 60)).read()
        #expect(read.rules.filter { $0.folder.path == "Example Ventures/Insurance" }.map(\.id) == ["child"])
        #expect(read.rule(id: "child")?.when.sender == "Kestrel Group")
        #expect(try list("rules", f.folder.rulesURL).map { $0["id"] } == [.string("child")])
        #expect(try list("doors", f.folder.rulesURL).map { $0["id"] } == [.string("parent")])
    }

    // MARK: Copies and doors this build can't read

    @Test func doorsAreMergedFromACopy() throws {
        let f = try DomFixture()
        try new(f, at: current).add(SortingRule(id: "a", kind: .from, name: "Kestrel", folder: FolderPath(path: "Car")!))
        try setModified(current, f.folder.rulesURL)
        let copyFolder = try DomFixture()
        try new(copyFolder, at: current + 60).add(Self.tax)
        let copy = f.folder.dataFolder.appending(path: "rules 2.json")
        try FileManager.default.copyItem(at: copyFolder.folder.rulesURL, to: copy)
        try setModified(current + 60, copy)
        let copyBytes = try Data(contentsOf: copy)

        #expect(Set(RuleStore(folder: f.folder).read().rules.map(\.id)) == ["a", "tax"])
        try new(f, at: current + 120).add(SortingRule(id: "b", kind: .from, name: "Lichtwerke", folder: FolderPath(path: "Apartment")!))
        #expect(try list("doors", f.folder.rulesURL).map { $0["id"] } == [.string("tax")])
        #expect(try Data(contentsOf: copy) == copyBytes)
        #expect(old(f, at: current + 180).read().map(\.id).sorted() == ["a", "b"])
    }

    @Test func aDoorThisBuildCannotReadIsSkippedAndKeptAsItWas() throws {
        let f = try DomFixture()
        try FileManager.default.createDirectory(at: f.folder.dataFolder, withIntermediateDirectories: true)
        let future: JSONValue = .object([
            "id": .string("future"), "created": .string(current.formatted(.iso8601)), "folder": .string("Car"),
            "when": .object(["colour": .string("blue")]),
        ])
        let unknownAction: JSONValue = .object([
            "id": .string("later"), "folder": .string("Car"), "when": .object(["words": .string("Mahnung")]),
            "then": .object(["forward": .bool(true)]),
        ])
        let fields: DetailsStore.Fields = ["schema": .integer(1), "rules": .array([]), "doors": .array([future, unknownAction, .string("odd")])]
        try DetailsStore.encode(fields).write(to: f.folder.rulesURL)

        #expect(RuleStore(folder: f.folder).read().rules.isEmpty)
        try new(f, at: current).add(Self.tax)
        guard case .array(let doors)? = try self.fields(f.folder.rulesURL)["doors"] else { Issue.record("doors shape"); return }
        #expect(doors.count == 4)
        #expect(doors.contains(future) && doors.contains(unknownAction) && doors.contains(.string("odd")))
        #expect(RuleStore(folder: f.folder).read().rules.map(\.id) == ["tax"])
    }

    @Test func aDoorReadsBackAsItWasWritten() throws {
        let f = try DomFixture()
        let full = SortingRule(
            id: "full", folder: FolderPath(path: "Car/Fines")!,
            when: .init(
                words: "Mahnung", number: "40-112-993", sender: "Kestrel", addressee: "Example Ventures", type: "Reminder",
                amount: .init(.under, Amount(minor: 5_000, currency: "EUR")), payment: .toPay
            ),
            then: .init(labels: ["Car", "Fines"], paid: true, reminderOff: true, asIs: .init(type: "Reminder", sender: "Kestrel"))
        )
        try new(f, at: current).add(full)
        var expected = full
        expected.created = current
        #expect(RuleStore(folder: f.folder).read().rules == [expected])
    }
}

extension FormatStyle where Self == Date.ISO8601FormatStyle {
    static var iso8601WithFractions: Date.ISO8601FormatStyle { Date.ISO8601FormatStyle(includingFractionalSeconds: true) }
}
