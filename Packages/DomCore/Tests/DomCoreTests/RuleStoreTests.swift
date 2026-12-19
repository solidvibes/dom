@testable import DomCore
import Foundation
import Testing

struct RuleStoreTests {
    let current = Date(timeIntervalSince1970: 1_793_481_243)

    func rule(_ id: String, _ kind: SortingRule.Kind = .from, name: String, _ folder: String) -> SortingRule {
        SortingRule(id: id, kind: kind, name: name, folder: FolderPath(path: folder)!)
    }

    func entry(_ id: String, _ name: String, _ folder: String, kind: String = "from", extra: DetailsStore.Fields = [:]) -> JSONValue {
        .object(extra.merging(["id": .string(id), "kind": .string(kind), "name": .string(name), "folder": .string(folder)]) { _, new in new })
    }

    func write(_ entries: [JSONValue], schema: Int64 = 1, extra: DetailsStore.Fields = [:], to url: URL, modified: Date? = nil) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let fields = extra.merging(["schema": .integer(schema), "rules": .array(entries)]) { _, new in new }
        try DetailsStore.encode(fields).write(to: url)
        if let modified {
            try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: url.path(percentEncoded: false))
        }
    }

    func fields(_ url: URL) throws -> DetailsStore.Fields {
        try JSONDecoder().decode(DetailsStore.Fields.self, from: Data(contentsOf: url))
    }

    @Test func aToRuleIsWrittenFirstSoOlderBuildsTryItFirst() throws {
        let f = try DomFixture()
        let store = RuleStore(folder: f.folder)
        try store.add(rule("a", name: "HKV", "Car"))
        try store.add(rule("b", .to, name: "Example Ventures", "Apartment"))
        #expect(store.read().rules.map(\.id) == ["b", "a"])
        #expect(store.read().rules.first?.fromOrTo?.kind == .to)
    }

    // MARK: Reading

    @Test func aMissingFileIsNoRules() throws {
        let f = try DomFixture()
        #expect(RuleStore(folder: f.folder).read().rules.isEmpty)
    }

    @Test func brokenAndNewerFilesAreNoRulesAndNeverWritten() throws {
        let f = try DomFixture()
        let store = RuleStore(folder: f.folder)
        try FileManager.default.createDirectory(at: f.folder.dataFolder, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: f.folder.rulesURL)
        #expect(store.read().rules.isEmpty)
        #expect(throws: RuleStoreError.broken) { try store.add(rule("a", name: "HKV", "Car")) }
        #expect(try Data(contentsOf: f.folder.rulesURL) == Data("not json".utf8))

        try write([entry("a", "HKV", "Car")], schema: 2, to: f.folder.rulesURL)
        let bytes = try Data(contentsOf: f.folder.rulesURL)
        #expect(store.read().rules.isEmpty)
        #expect(throws: RuleStoreError.newerSchema) { try store.add(rule("b", name: "ADAC", "Car")) }
        #expect(try Data(contentsOf: f.folder.rulesURL) == bytes)
    }

    @Test func aNewerFileIsNotResolvedAgainstItsConflicts() throws {
        let f = try DomFixture()
        try write([entry("a", "HKV", "Car")], schema: 2, to: f.folder.rulesURL)
        let bytes = try Data(contentsOf: f.folder.rulesURL)
        let other = f.temp.url.appending(path: "elsewhere.json")
        try write([entry("b", "ADAC", "Car")], to: other)
        let fake = ConflictVersionsTests.FakeVersions()
        fake.versions = [.init(url: other, modified: current - 60, isLocal: true)]
        let store = RuleStore(folder: f.folder, conflicts: fake.seam(currentModified: current))

        #expect(store.read().rules.isEmpty)
        #expect(fake.resolved.isEmpty)
        #expect(try Data(contentsOf: f.folder.rulesURL) == bytes)
    }

    @Test func anEntryThatDoesNotReadIsSkippedAndDroppedOnTheNextSave() throws {
        let f = try DomFixture()
        try write([
            entry("a", "HKV", "Car/Insurance"),
            entry("b", "ADAC", "Inbox"),
            entry("c", "ADAC", "Car", kind: "about"),
            entry("", "ADAC", "Car"),
            entry("d", " \n ", "Car"),
            .string("odd"),
        ], to: f.folder.rulesURL)
        let store = RuleStore(folder: f.folder)
        #expect(store.read().rules.map(\.id) == ["a"])
        try store.add(rule("e", .to, name: "Example Ventures", "Example Ventures"))
        guard case .array(let rules)? = try fields(f.folder.rulesURL)["rules"] else { Issue.record("rules shape"); return }
        #expect(rules.count == 2)
        #expect(store.read().rules.map(\.id) == ["e", "a"], "Written in rank order: a To rule first")
    }

    @Test func unknownKeysSurviveAWrite() throws {
        let f = try DomFixture()
        try write([entry("a", "HKV", "Car", extra: ["note": .string("kept")])], extra: ["hidden": .bool(true)], to: f.folder.rulesURL)
        try RuleStore(folder: f.folder).add(rule("b", name: "ADAC", "Car"))
        let written = try fields(f.folder.rulesURL)
        #expect(written["hidden"] == .bool(true))
        #expect(written["schema"] == .integer(1))
        guard case .array(let rules)? = written["rules"], case .object(let first)? = rules.first else { Issue.record("rules shape"); return }
        #expect(first["note"] == .string("kept"))
        #expect(first["kind"] == .string("from"))
    }

    // MARK: Changing

    @Test func addUpdateAndRemove() throws {
        let f = try DomFixture()
        let current = current
        let store = RuleStore(folder: f.folder, conflicts: .iCloud) { current }
        try store.add(rule("a", name: "HKV", "Car/Insurance"))
        try store.add(rule("b", .to, name: "Example Ventures", "Example Ventures"))
        try store.add(rule("c", name: "Finanzamt", "Bank & Tax/Tax"))
        #expect(store.read().rules.map(\.id) == ["b", "a", "c"])
        #expect(store.read().rules.allSatisfy { $0.created == current })

        try store.update(rule("a", name: "HKV Group", "Car"))
        let a = try #require(store.read().rule(id: "a"))
        #expect(a.fromOrTo?.name == "HKV Group" && a.folder.path == "Car" && a.created == current)
        #expect(try store.update(rule("zzz", name: "Nobody", "Car")) == nil)
        #expect(store.read().rules.count == 3)

        try store.remove(id: "c")
        #expect(store.read().rules.map(\.id) == ["b", "a"])
    }

    @Test func addingSeveralRulesWritesThemAllPlacedInOrder() throws {
        let f = try DomFixture()
        let current = current
        let store = RuleStore(folder: f.folder, conflicts: .iCloud) { current }
        let words = SortingRule(id: "w", folder: FolderPath(path: "Car")!, when: .init(words: "Schaden"))
        try store.add([rule("p", name: "HKV", "Car"), rule("c", name: "Kestrel", "Car/Insurance"), words])
        #expect(Set(store.read().rules.map(\.id)) == ["p", "c", "w"])
        #expect(store.read().rules.allSatisfy { $0.created == current && $0.source == .owner })
        let file = try fields(f.folder.rulesURL)
        guard case .array(let simple)? = file["rules"], case .array(let doors)? = file["doors"] else { Issue.record("No lists"); return }
        #expect(simple.count == 1, "Only the first: Kestrel now has a door above it")
        #expect(doors.count == 2)
    }

    @Test func addingSeveralRulesToABrokenFileWritesNothing() throws {
        let f = try DomFixture()
        let store = RuleStore(folder: f.folder)
        try FileManager.default.createDirectory(at: f.folder.dataFolder, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: f.folder.rulesURL)
        #expect(throws: RuleStoreError.broken) { try store.add([rule("a", name: "HKV", "Car"), rule("b", name: "ADAC", "Car")]) }
        #expect(try Data(contentsOf: f.folder.rulesURL) == Data("not json".utf8))
    }

    @Test func renameFolderPointsRulesAtTheNewPath() throws {
        let f = try DomFixture()
        let store = RuleStore(folder: f.folder)
        try store.add(rule("a", name: "HKV", "Car/Insurance"))
        try store.add(rule("b", name: "ADAC", "car"))
        try store.add(rule("c", name: "Lichtwerke", "Apartment"))
        try store.renameFolder(from: FolderPath(path: "Car")!, to: FolderPath(path: "Vehicle")!)
        #expect(store.read().rules.map(\.folder.path) == ["Vehicle/Insurance", "Vehicle", "Apartment"])

        let bytes = try Data(contentsOf: f.folder.rulesURL)
        try store.renameFolder(from: FolderPath(path: "Garden")!, to: FolderPath(path: "Yard")!)
        #expect(try Data(contentsOf: f.folder.rulesURL) == bytes)
    }

    // MARK: iCloud

    @Test func aPlaceholderBlocksWrites() throws {
        let f = try DomFixture()
        try FileManager.default.createDirectory(at: f.folder.dataFolder, withIntermediateDirectories: true)
        try Data().write(to: CloudPlaceholder.placeholderURL(for: f.folder.rulesURL))
        let store = RuleStore(folder: f.folder)
        #expect(store.read().rules.isEmpty)
        #expect(throws: RuleStoreError.waitingForICloud) { try store.add(rule("a", name: "HKV", "Car")) }
        #expect(!FileManager.default.fileExists(atPath: f.folder.rulesURL.path(percentEncoded: false)))
    }

    @Test func aNewerVersionNotHereYetBlocksWrites() throws {
        let f = try DomFixture()
        try write([entry("a", "HKV", "Car")], to: f.folder.rulesURL)
        let bytes = try Data(contentsOf: f.folder.rulesURL)
        let fake = ConflictVersionsTests.FakeVersions()
        fake.versions = [.init(url: f.temp.url.appending(path: "elsewhere.json"), modified: current + 60, isLocal: false)]
        let store = RuleStore(folder: f.folder, conflicts: fake.seam(currentModified: current))
        #expect(store.read().rules.map(\.id) == ["a"])
        #expect(throws: RuleStoreError.waitingForICloud) { try store.add(rule("b", name: "ADAC", "Car")) }
        #expect(try Data(contentsOf: f.folder.rulesURL) == bytes)
    }

    @Test func aConflictVersionIsMergedByID() throws {
        let f = try DomFixture()
        try write([entry("a", "HKV", "Car"), entry("b", "ADAC", "Car")], to: f.folder.rulesURL)
        let other = f.temp.url.appending(path: "elsewhere.json")
        try write([entry("b", "ADAC Club", "Car"), entry("a", "HKV", "Car"), entry("c", "Kestrel", "Car/Insurance")], to: other)
        let fake = ConflictVersionsTests.FakeVersions()
        fake.versions = [.init(url: other, modified: current + 60, isLocal: true)]
        let store = RuleStore(folder: f.folder, conflicts: fake.seam(currentModified: current))

        let rules = store.read().rules
        #expect(rules.map(\.id) == ["b", "a", "c"])
        #expect(rules.first?.fromOrTo?.name == "ADAC Club")
        #expect(fake.resolved == [other])
    }

    @Test func anOlderConflictVersionAddsOnlyItsOwnRulesAtTheEnd() throws {
        let f = try DomFixture()
        try write([entry("a", "HKV", "Car"), entry("b", "ADAC", "Car")], to: f.folder.rulesURL)
        let other = f.temp.url.appending(path: "elsewhere.json")
        try write([entry("c", "Kestrel", "Car/Insurance"), entry("b", "ADAC Club", "Car")], to: other)
        let fake = ConflictVersionsTests.FakeVersions()
        fake.versions = [.init(url: other, modified: current - 60, isLocal: true)]
        let store = RuleStore(folder: f.folder, conflicts: fake.seam(currentModified: current))

        let rules = store.read().rules
        #expect(rules.map(\.id) == ["a", "b", "c"])
        #expect(rules[1].fromOrTo?.name == "ADAC")
    }

    @Test func aCopyIsMergedByIDAndLeftInPlace() throws {
        let f = try DomFixture()
        try write([entry("a", "HKV", "Car")], to: f.folder.rulesURL, modified: current - 60)
        let copy = f.folder.dataFolder.appending(path: "rules 2.json")
        try write([entry("a", "HKV Group", "Car"), entry("b", "ADAC", "Car")], to: copy, modified: current)
        let copyBytes = try Data(contentsOf: copy)

        let store = RuleStore(folder: f.folder)
        #expect(store.read().rules.map(\.fromOrTo?.name) == ["HKV Group", "ADAC"])
        try store.add(rule("c", name: "Kestrel", "Car/Insurance"))
        #expect(RuleStore(folder: f.folder).read().rules.map(\.id) == ["a", "b", "c"])
        #expect(try Data(contentsOf: copy) == copyBytes)
    }

    @Test func aCopyWithoutTheFileIsRead() throws {
        let f = try DomFixture()
        try write([entry("a", "HKV", "Car")], to: f.folder.dataFolder.appending(path: "rules 2.json"))
        #expect(RuleStore(folder: f.folder).read().rules.map(\.id) == ["a"])
    }

    // MARK: Removing with tombstones

    @Test func aRemovedRuleACopyStillHasStaysGone() throws {
        let f = try DomFixture()
        let current = current
        let store = RuleStore(folder: f.folder, conflicts: .iCloud) { current }
        try store.add(rule("a", name: "HKV", "Car"))
        try store.add(rule("b", name: "ADAC", "Car"))
        let copy = f.folder.dataFolder.appending(path: "rules 2.json")
        try FileManager.default.copyItem(at: f.folder.rulesURL, to: copy)
        let copyBytes = try Data(contentsOf: copy)

        try RuleStore(folder: f.folder, conflicts: .iCloud) { current + 60 }.remove(id: "b")
        #expect(RuleStore(folder: f.folder).read().rules.map(\.id) == ["a"])
        try store.add(rule("c", name: "Kestrel", "Car/Insurance"))
        #expect(RuleStore(folder: f.folder).read().rules.map(\.id) == ["a", "c"])
        #expect(try Data(contentsOf: copy) == copyBytes)
    }

    @Test func aRemovedRuleAConflictVersionStillHasStaysGone() throws {
        let f = try DomFixture()
        let current = current
        let fake = ConflictVersionsTests.FakeVersions()
        let store = RuleStore(folder: f.folder, conflicts: fake.seam(currentModified: current)) { current }
        try store.add(rule("a", name: "HKV", "Car"))
        try store.add(rule("b", name: "ADAC", "Car"))
        let other = f.temp.url.appending(path: "elsewhere.json")
        try FileManager.default.copyItem(at: f.folder.rulesURL, to: other)
        try RuleStore(folder: f.folder, conflicts: fake.seam(currentModified: current)) { current + 60 }.remove(id: "b")
        fake.versions = [.init(url: other, modified: current + 120, isLocal: true)]

        #expect(store.read().rules.map(\.id) == ["a"])
        #expect(fake.resolved == [other])
        guard case .object(let removed)? = try fields(f.folder.rulesURL)["removed"] else { Issue.record("removed shape"); return }
        #expect(removed.keys.sorted() == ["b"])
    }

    @Test func aNewRuleAfterARemoveIsKept() throws {
        let f = try DomFixture()
        let current = current
        let store = RuleStore(folder: f.folder, conflicts: .iCloud) { current }
        try store.add(rule("a", name: "ADAC", "Car"))
        try FileManager.default.copyItem(at: f.folder.rulesURL, to: f.folder.dataFolder.appending(path: "rules 2.json"))
        let later = RuleStore(folder: f.folder, conflicts: .iCloud) { current + 60 }
        try later.remove(id: "a")
        try later.add(rule("b", name: "ADAC", "Car"))
        #expect(RuleStore(folder: f.folder).read().rules.map(\.id) == ["b"])
    }

    @Test func anOldShapeVersionDoesNotLoseATombstone() throws {
        let f = try DomFixture()
        let current = current
        let fake = ConflictVersionsTests.FakeVersions()
        let store = RuleStore(folder: f.folder, conflicts: fake.seam(currentModified: current)) { current }
        try store.add(rule("a", name: "HKV", "Car"))
        try store.add(rule("b", name: "ADAC", "Car"))
        try store.remove(id: "b")
        let other = f.temp.url.appending(path: "elsewhere.json")
        try write([entry("a", "HKV", "Car"), entry("b", "ADAC", "Car"), entry("c", "Kestrel", "Car/Insurance")], to: other)
        #expect(try fields(other)["removed"] == nil)
        fake.versions = [.init(url: other, modified: current + 60, isLocal: true)]

        #expect(store.read().rules.map(\.id) == ["a", "c"])
        guard case .object(let removed)? = try fields(f.folder.rulesURL)["removed"] else { Issue.record("removed shape"); return }
        #expect(removed.keys.sorted() == ["b"])
    }

    /// Intended: a change made after the removal (on another device, before it synced) is the newest word on that rule.
    @Test func aRuleChangedAfterItsRemovalComesBack() throws {
        let f = try DomFixture()
        let current = current
        let store = RuleStore(folder: f.folder, conflicts: .iCloud) { current }
        try store.add(rule("a", name: "ADAC", "Car"))
        let copy = f.folder.dataFolder.appending(path: "rules 2.json")
        try FileManager.default.copyItem(at: f.folder.rulesURL, to: copy)
        try RuleStore(folder: f.folder, conflicts: .iCloud) { current + 60 }.remove(id: "a")
        try write([entry("a", "ADAC Club", "Car", extra: ["updated": .string((current + 120).formatted(.iso8601))])], to: copy)

        #expect(RuleStore(folder: f.folder).read().rules.map(\.id) == ["a"])
        #expect(RuleStore(folder: f.folder).read().rules.first?.fromOrTo?.name == "ADAC Club")
    }

    @Test func aFileWithoutRemovalsWritesNoTombstones() throws {
        let f = try DomFixture()
        try RuleStore(folder: f.folder).add(rule("a", name: "HKV", "Car"))
        let written = try fields(f.folder.rulesURL)
        #expect(written["removed"] == nil)
        guard case .array(let rules)? = written["rules"], case .object(let first)? = rules.first else { Issue.record("rules shape"); return }
        #expect(first["updated"] != nil)
    }
}
