@testable import DomCore
import Foundation
import Testing

struct TopicListTests {
    let current = Date(timeIntervalSince1970: 1_793_481_243)

    func path(_ path: String) -> FolderPath { FolderPath(path: path)! }

    func fields(_ url: URL) throws -> DetailsStore.Fields {
        try JSONDecoder().decode(DetailsStore.Fields.self, from: Data(contentsOf: url))
    }

    func write(_ list: TopicList, extra: DetailsStore.Fields = [:], to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try DetailsStore.encode(extra.merging(list.fields) { _, list in list }).write(to: url)
    }

    // MARK: Reading

    @Test func missingBrokenAndNewerFilesReadAsStarter() throws {
        let f = try DomFixture()
        let store = TopicStore(folder: f.folder)
        #expect(store.read() == .starter)

        try Data("not json".utf8).write(to: f.folder.topicsURL)
        #expect(store.read() == .starter)

        var newer = TopicList.starter
        newer.topics["Car"]?.append("Parking")
        try write(newer, to: f.folder.topicsURL)
        var fields = try fields(f.folder.topicsURL)
        fields["schema"] = .integer(2)
        let bytes = try DetailsStore.encode(fields)
        try bytes.write(to: f.folder.topicsURL)
        #expect(store.read() == .starter)
        #expect(throws: TopicStoreError.newerSchema) { try store.add(path("Car/Garage")) }
        #expect(try Data(contentsOf: f.folder.topicsURL) == bytes)
    }

    @Test func aBrokenFileIsReplacedByTheNextTopic() throws {
        let f = try DomFixture()
        try Data("not json".utf8).write(to: f.folder.topicsURL)
        try TopicStore(folder: f.folder).add(path("Car/Parking"))
        #expect(TopicStore(folder: f.folder).read().topics["Car"]?.last == "Parking")
    }

    // MARK: Adding

    @Test func addIgnoresCaseAndWritesOnlyOnChange() throws {
        let f = try DomFixture()
        let store = TopicStore(folder: f.folder)
        try store.add(path("Car/insurance"))
        #expect(!FileManager.default.fileExists(atPath: f.folder.topicsURL.path(percentEncoded: false)))

        try store.add(path("Car/Parking"))
        let list = store.read()
        #expect(list.topics["Car"] == ["Insurance", "Repairs & Service", "Tax & Fees", "Purchase & Leasing", "Fines", "Parking"])
        #expect(list.topics["Apartment"] == TopicList.starter.topics["Apartment"])
        #expect(list.workTopics == TopicList.starter.workTopics)
        #expect(list.employerArea == "Work")

        let modified = try FileManager.default.attributesOfItem(atPath: f.folder.topicsURL.path(percentEncoded: false))[.modificationDate] as? Date
        let bytes = try Data(contentsOf: f.folder.topicsURL)
        try store.add(path("Car/PARKING"))
        #expect(try Data(contentsOf: f.folder.topicsURL) == bytes)
        #expect(try FileManager.default.attributesOfItem(atPath: f.folder.topicsURL.path(percentEncoded: false))[.modificationDate] as? Date == modified)
    }

    @Test func onlyTopicLevelFoldersJoin() throws {
        let f = try DomFixture()
        let store = TopicStore(folder: f.folder)
        try store.add(path("Car"))
        try store.add(path("Work/Acme GmbH"))
        try store.add(path("Car/Insurance/Kestrel"))
        #expect(!FileManager.default.fileExists(atPath: f.folder.topicsURL.path(percentEncoded: false)))

        try store.add(path("Work/Acme GmbH/Pension"))
        try store.add(path("Garden/Seeds"))
        let list = store.read()
        #expect(list.workTopics.last == "Pension")
        #expect(list.topics["Garden"] == ["Seeds"])
    }

    @Test func addTopicToAnAreaWithNoTopicsWritesTheListOnly() throws {
        let f = try DomFixture()
        let store = TopicStore(folder: f.folder)
        #expect(try store.addTopic("  Seeds ", to: "Garden") == "Seeds")
        #expect(store.read().topics["Garden"] == ["Seeds"])
        #expect(!FileManager.default.fileExists(atPath: f.folder.root.appending(path: "Garden/Seeds").path(percentEncoded: false)))

        let bytes = try Data(contentsOf: f.folder.topicsURL)
        #expect(try store.addTopic("seeds", to: "garden") == "seeds")
        #expect(try Data(contentsOf: f.folder.topicsURL) == bytes)
        #expect(try store.addTopic("   ", to: "Garden") == nil)
        #expect(try store.addTopic(String(repeating: "x", count: 41), to: "Garden") == nil)
    }

    @Test func addTopicToTheEmployerAreaAddsAWorkTopic() throws {
        let f = try DomFixture()
        let store = TopicStore(folder: f.folder)
        try store.addTopic("Pension", to: "work")
        let list = store.read()
        #expect(list.workTopics.last == "Pension")
        #expect(list.topics["work"] == nil)
        #expect(list.topics["Work"] == nil)
    }

    @Test func addTopicWaitsForICloud() throws {
        let f = try DomFixture()
        try Data().write(to: CloudPlaceholder.placeholderURL(for: f.folder.topicsURL))
        #expect(throws: TopicStoreError.waitingForICloud) { try TopicStore(folder: f.folder).addTopic("Parking", to: "Car") }
        #expect(!FileManager.default.fileExists(atPath: f.folder.topicsURL.path(percentEncoded: false)))
    }

    @Test func anUnknownTopLevelKeySurvivesAWrite() throws {
        let f = try DomFixture()
        try write(.starter, extra: ["hidden": .array([.string("Fines")])], to: f.folder.topicsURL)
        try TopicStore(folder: f.folder).add(path("Car/Parking"))
        let written = try fields(f.folder.topicsURL)
        #expect(written["hidden"] == .array([.string("Fines")]))
        #expect(written["schema"] == .integer(1))
    }

    @Test func renameAreaMovesTopicsAndTheEmployerArea() throws {
        let f = try DomFixture()
        let store = TopicStore(folder: f.folder)
        try store.renameArea("Car", to: "Vehicle")
        try store.renameArea("Work", to: "Jobs")
        let list = store.read()
        #expect(list.topics["Car"] == nil)
        #expect(list.topics["Vehicle"] == TopicList.starter.topics["Car"])
        #expect(list.employerArea == "Jobs")
        try store.renameArea("Garden", to: "Yard")
        #expect(store.read() == list)
    }

    // MARK: Removing and renaming

    @Test func aRemovedTopicIsNotListedNotAPlaceAndItsFolderIsNotOld() throws {
        let f = try DomFixture()
        let store = TopicStore(folder: f.folder)
        try store.removeTopic("fines", from: "car")
        let list = store.read()
        #expect(list.topics["Car"]?.contains("Fines") == true)
        #expect(list.tombstones["Car"]?.removedNames == ["fines"])
        #expect(list.topics(in: path("Car"))?.contains("Fines") == false)
        let folders = ["Car", "Car/Fines", "Car/Fines/Old"]
        #expect(!list.places(in: folders).map(\.path).contains("Car/Fines"))
        #expect(!list.isOldFolder(path("Car/Fines"), folders: folders))
        #expect(list.isOldFolder(path("Car/Fines/Old"), folders: folders))
        #expect(!list.isOnList(path("Car/Fines"), folders: folders))
    }

    @Test func removingAWorkTopicTombstonesItForEveryEmployer() throws {
        let f = try DomFixture()
        let store = TopicStore(folder: f.folder)
        try store.removeTopic("Expenses", from: "Work")
        let list = store.read()
        #expect(list.workTombstones.removedNames == ["Expenses"])
        #expect(list.listedWorkTopics == ["Payroll", "Contract", "Certificates"])
        #expect(list.topics(in: path("Work/Acme GmbH")) == ["Payroll", "Contract", "Certificates"])
        #expect(!list.isOldFolder(path("Work/Acme GmbH/Expenses"), folders: ["Work", "Work/Acme GmbH", "Work/Acme GmbH/Expenses"]))
    }

    @Test func addingAgainLiftsTheRemovalFromSettingsOrAMadeFolder() throws {
        let f = try DomFixture()
        let store = TopicStore(folder: f.folder)
        try store.removeTopic("Fines", from: "Car")
        try store.removeTopic("Payroll", from: "Work")
        try store.addTopic("FINES", to: "Car")
        try store.add(path("Work/Acme GmbH/Payroll"))
        let list = store.read()
        #expect(list.topics["Car"] == TopicList.starter.topics["Car"])
        #expect(list.tombstones.values.allSatisfy { $0.removedNames.isEmpty })
        #expect(list.workTombstones.removedNames.isEmpty)
        let written = try fields(f.folder.topicsURL)
        #expect(written["removed"] == nil)
        #expect(written["removedWorkTopics"] == nil)
    }

    @Test func removingATopicNotListedWritesNothing() throws {
        let f = try DomFixture()
        try TopicStore(folder: f.folder).removeTopic("Parking", from: "Car")
        #expect(!FileManager.default.fileExists(atPath: f.folder.topicsURL.path(percentEncoded: false)))
    }

    @Test func renameAddsTheNewNameAndTombstonesTheOld() throws {
        let f = try DomFixture()
        let store = TopicStore(folder: f.folder)
        try store.renameTopic("Insurance", to: "Car insurance", in: "Car")
        let list = store.read()
        #expect(list.topics(in: path("Car")) == ["Repairs & Service", "Tax & Fees", "Purchase & Leasing", "Fines", "Car insurance"])
        #expect(list.tombstones["Car"]?.removedNames == ["Insurance"])
    }

    @Test func aSiblingWithTheOldNameDoesNotBringItBack() throws {
        let f = try DomFixture()
        try write(.starter, to: f.folder.dataFolder.appending(path: "topics 2.json"))
        let store = TopicStore(folder: f.folder)
        try store.renameTopic("Insurance", to: "Car insurance", in: "Car")
        try store.addTopic("Parking", to: "Car")
        let listed = store.read().topics(in: path("Car")) ?? []
        #expect(!listed.contains("Insurance"))
        #expect(listed.contains("Car insurance"))
        #expect(listed.contains("Parking"))
    }

    @Test func aConflictVersionWithTheOldNameDoesNotBringItBack() throws {
        let f = try DomFixture()
        let fake = ConflictVersionsTests.FakeVersions()
        let store = TopicStore(folder: f.folder, conflicts: fake.seam(currentModified: current))
        var renamed = TopicList.starter
        _ = renamed.renameTopic("Insurance", to: "Car insurance", in: "Car", at: current)
        try write(renamed, to: f.folder.topicsURL)
        let other = f.temp.url.appending(path: "elsewhere.json")
        try write(.starter, to: other)
        fake.versions = [.init(url: other, modified: current + 60, isLocal: true)]

        let listed = store.read().topics(in: path("Car")) ?? []
        #expect(!listed.contains("Insurance"))
        #expect(listed.contains("Car insurance"))
        #expect(fake.resolved == [other])
    }

    /// An older Dom writes the list without knowing `removed`: its version keeps no tombstone, the newer one does.
    @Test func anOldShapeAndANewShapeVersionMergeWithoutLosingATombstone() throws {
        let f = try DomFixture()
        let fake = ConflictVersionsTests.FakeVersions()
        let store = TopicStore(folder: f.folder, conflicts: fake.seam(currentModified: current))
        var newShape = TopicList.starter
        _ = newShape.removeTopic("Fines", from: "Car", at: current)
        _ = newShape.removeTopic("Expenses", from: "Work", at: current)
        try write(newShape, to: f.folder.topicsURL)
        var oldShape = TopicList.starter
        oldShape.topics["Health"]?.append("Dentist")
        let other = f.temp.url.appending(path: "elsewhere.json")
        try write(oldShape, to: other)
        #expect(try fields(other)["removed"] == nil)
        fake.versions = [.init(url: other, modified: current + 60, isLocal: true)]

        let list = store.read()
        #expect(list.topics(in: path("Car"))?.contains("Fines") == false)
        #expect(list.listedWorkTopics.contains("Expenses") == false)
        #expect(list.topics(in: path("Health"))?.last == "Dentist")
        let written = try #require(TopicList(fields: try fields(f.folder.topicsURL)))
        #expect(written.tombstones["Car"]?.removedNames == ["Fines"])
        #expect(written.workTombstones.removedNames == ["Expenses"])
    }

    /// Rename A → B, then B → A; a copy saved in between still holds A's tombstone. The newest change per name wins:
    /// A is listed again (its restore is newer), B stays removed, and A's made folder is a place, not old.
    @Test func renamingBackWinsOverACopyFromInBetween() throws {
        let f = try DomFixture()
        let fake = ConflictVersionsTests.FakeVersions()
        let current = current
        let store = TopicStore(folder: f.folder, conflicts: fake.seam(currentModified: current)) { current }
        let later = TopicStore(folder: f.folder, conflicts: fake.seam(currentModified: current)) { current + 60 }
        try store.renameTopic("Insurance", to: "Car insurance", in: "Car")
        let between = f.temp.url.appending(path: "between.json")
        try FileManager.default.copyItem(at: f.folder.topicsURL, to: between)
        try FileManager.default.copyItem(at: f.folder.topicsURL, to: f.folder.dataFolder.appending(path: "topics 2.json"))
        try later.renameTopic("Car insurance", to: "Insurance", in: "Car")
        fake.versions = [.init(url: between, modified: current + 120, isLocal: true)]

        let list = store.read()
        let listed = list.topics(in: path("Car")) ?? []
        #expect(listed.contains("Insurance"))
        #expect(!listed.contains("Car insurance"))
        let folders = ["Car", "Car/Insurance"]
        #expect(list.places(in: folders).map(\.path).contains("Car/Insurance"))
        #expect(!list.isOldFolder(path("Car/Insurance"), folders: folders))

        try store.addTopic("Parking", to: "Car")
        let written = try #require(TopicList(fields: try fields(f.folder.topicsURL)))
        #expect(written.topics(in: path("Car"))?.contains("Insurance") == true)
        #expect(written.tombstones["Car"]?.removedNames == ["Car insurance"])
    }

    /// A first-shape copy lists removals as plain names (an unknown, oldest time): a dated restore beats it, and a
    /// removal it holds that was never restored stays.
    @Test func aFirstShapeRemovalLosesToANewerRestoreOnly() throws {
        let f = try DomFixture()
        let fake = ConflictVersionsTests.FakeVersions()
        let store = TopicStore(folder: f.folder, conflicts: fake.seam(currentModified: current)) { current }
        var newShape = TopicList.starter
        _ = newShape.removeTopic("Fines", from: "Car", at: current - 60)
        _ = newShape.addTopic("Fines", to: "Car", at: current)
        _ = newShape.removeTopic("Payroll", from: "Work", at: current - 60)
        _ = newShape.addTopic("Payroll", to: "Work", at: current)
        try write(newShape, to: f.folder.topicsURL)
        let other = f.temp.url.appending(path: "elsewhere.json")
        try write(.starter, extra: [
            "removed": .object(["Car": .array([.string("Fines"), .string("Tax & Fees")])]),
            "removedWorkTopics": .array([.string("Payroll")]),
        ], to: other)
        fake.versions = [.init(url: other, modified: current + 60, isLocal: true)]

        let list = store.read()
        #expect(list.topics(in: path("Car"))?.contains("Fines") == true)
        #expect(list.topics(in: path("Car"))?.contains("Tax & Fees") == false)
        #expect(list.listedWorkTopics.contains("Payroll"))
        let written = try #require(TopicList(fields: try fields(f.folder.topicsURL)))
        #expect(written.tombstones["Car"]?.removedNames == ["Tax & Fees"])
        #expect(written.workTombstones.removedNames.isEmpty)
    }

    @Test func checkWritableThrowsWhileWaitingOrNewer() throws {
        let f = try DomFixture()
        let store = TopicStore(folder: f.folder)
        try store.checkWritable()
        try Data().write(to: CloudPlaceholder.placeholderURL(for: f.folder.topicsURL))
        #expect(throws: TopicStoreError.waitingForICloud) { try store.checkWritable() }
        #expect(throws: TopicStoreError.waitingForICloud) { try store.removeTopic("Fines", from: "Car") }
    }

    @Test func renamingAnAreaMovesItsRemovals() throws {
        let f = try DomFixture()
        let store = TopicStore(folder: f.folder)
        try store.removeTopic("Fines", from: "Car")
        try store.renameArea("Car", to: "Vehicle")
        let list = store.read()
        #expect(list.tombstones["Vehicle"]?.removedNames == ["Fines"])
        #expect(list.topics(in: path("Vehicle"))?.contains("Fines") == false)
    }

    // MARK: iCloud

    @Test func aConflictVersionIsUnionedOnReadAndOnWrite() throws {
        let f = try DomFixture()
        let fake = ConflictVersionsTests.FakeVersions()
        let store = TopicStore(folder: f.folder, conflicts: fake.seam(currentModified: current))
        var mine = TopicList.starter
        mine.topics["Car"]?.append("Parking")
        try write(mine, to: f.folder.topicsURL)
        var theirs = TopicList.starter
        theirs.topics["Health"]?.append("Dentist")
        theirs.workTopics.append("Pension")
        let other = f.temp.url.appending(path: "elsewhere.json")
        try write(theirs, to: other)
        fake.versions = [.init(url: other, modified: current - 60, isLocal: true)]

        let read = store.read()
        #expect(read.topics["Car"]?.last == "Parking")
        #expect(read.topics["Health"]?.last == "Dentist")
        #expect(read.workTopics.last == "Pension")
        #expect(fake.resolved == [other])

        try write(mine, to: f.folder.topicsURL)
        fake.versions = [.init(url: other, modified: current + 60, isLocal: true)]
        try store.add(path("Car/Garage"))
        let written = TopicStore(folder: f.folder).read()
        #expect(written.topics["Car"]?.suffix(2) == ["Parking", "Garage"])
        #expect(written.topics["Health"]?.last == "Dentist")
    }

    @Test func aNewerVersionNotHereYetBlocksTheWrite() throws {
        let f = try DomFixture()
        try write(.starter, to: f.folder.topicsURL)
        let bytes = try Data(contentsOf: f.folder.topicsURL)
        let fake = ConflictVersionsTests.FakeVersions()
        fake.versions = [.init(url: f.temp.url.appending(path: "elsewhere.json"), modified: current + 60, isLocal: false)]
        let store = TopicStore(folder: f.folder, conflicts: fake.seam(currentModified: current))

        #expect(store.read() == .starter)
        #expect(throws: TopicStoreError.waitingForICloud) { try store.add(path("Car/Parking")) }
        #expect(try Data(contentsOf: f.folder.topicsURL) == bytes)
    }

    @Test func aSiblingIsUnionedInAndLeftInPlace() throws {
        let f = try DomFixture()
        try write(.starter, to: f.folder.topicsURL)
        var sibling = TopicList.starter
        sibling.topics["Car"]?.append("Parking")
        let siblingURL = f.folder.dataFolder.appending(path: "topics 2.json")
        try write(sibling, to: siblingURL)
        let siblingBytes = try Data(contentsOf: siblingURL)

        let store = TopicStore(folder: f.folder)
        #expect(store.read().topics["Car"]?.last == "Parking")
        try store.add(path("Health/Dentist"))
        let written = try #require(TopicList(fields: try fields(f.folder.topicsURL)))
        #expect(written.topics["Car"]?.last == "Parking")
        #expect(written.topics["Health"]?.last == "Dentist")
        #expect(try Data(contentsOf: siblingURL) == siblingBytes)
    }

    @Test func onlyAPlaceholderHereReadsStarterAndWritesNothing() throws {
        let f = try DomFixture()
        let placeholder = CloudPlaceholder.placeholderURL(for: f.folder.topicsURL)
        try Data().write(to: placeholder)
        let store = TopicStore(folder: f.folder)
        #expect(store.read() == .starter)
        #expect(throws: TopicStoreError.waitingForICloud) { try store.add(path("Car/Parking")) }
        #expect(!FileManager.default.fileExists(atPath: f.folder.topicsURL.path(percentEncoded: false)))
    }

    // MARK: Places

    @Test func aFolderMadeInFinderInAnotherCaseIsThePlace() throws {
        let folders = ["Car", "Car/insurance", "Car/Kestrel"]
        let list = TopicList.starter
        #expect(list.places(in: folders).map(\.path) == [
            "Car", "Car/insurance", "Car/Repairs & Service", "Car/Tax & Fees", "Car/Purchase & Leasing", "Car/Fines",
        ])
        #expect(list.isOnList(path("Car/Insurance"), folders: folders))
        #expect(!list.isOldFolder(path("Car/insurance"), folders: folders))
        #expect(list.isOldFolder(path("Car/Kestrel"), folders: folders))
    }

    @Test func placesForADiskWithAnEmployer() throws {
        let folders = ["Other", "Work", "Work/Norvik GmbH", "Work/Norvik GmbH/Misc"]
        #expect(TopicList.starter.places(in: folders).map(\.path) == [
            "Other", "Work", "Work/Norvik GmbH",
            "Work/Norvik GmbH/Payroll", "Work/Norvik GmbH/Contract", "Work/Norvik GmbH/Expenses", "Work/Norvik GmbH/Certificates",
        ])
    }

    @Test func oldFolders() throws {
        let folders = ["Car", "Car/Kestrel", "Car/Insurance", "Car/Insurance/Kestrel", "Work", "Work/Norvik GmbH", "Work/Norvik GmbH/Misc"]
        let list = TopicList.starter
        for old in ["Car/Kestrel", "Car/Insurance/Kestrel", "Work/Norvik GmbH/Misc"] {
            #expect(list.isOldFolder(path(old), folders: folders), "\(old)")
        }
        for notOld in ["Car", "Work/Norvik GmbH", "Car/Insurance", "Work/Norvik GmbH/Payroll"] {
            #expect(!list.isOldFolder(path(notOld), folders: folders), "\(notOld)")
        }
    }

    @Test func anAddedTopFolderHasNoTopics() throws {
        let folders = ["Car", "Garden", "Garden/Tools"]
        let list = TopicList.starter
        #expect(list.topics(in: path("Garden")) == [])
        #expect(list.places(in: folders).map(\.path).filter { $0.hasPrefix("Garden") } == ["Garden", "Garden/Tools"])
        #expect(!list.isOldFolder(path("Garden/Tools"), folders: folders))
        #expect(list.isOldFolder(path("Garden/Tools/Old"), folders: folders + ["Garden/Tools/Old"]))
        #expect(list.topics(in: path("Work")) == nil)
        #expect(list.topics(in: path("Work/Norvik GmbH")) == list.workTopics)
        #expect(list.topics(in: path("Car/Insurance")) == nil)
    }

    @Test func foldersTheOwnerMadeAreOfferedExceptWhereDomMadeSenderFolders() throws {
        let folders = [
            "Example Ventures UG", "Example Ventures UG/Steuer", "Example Ventures UG/Steuer/2024", "Example Ventures UG/Removed",
            "Car", "Car/Kestrel", "Other", "Other/Kestrel", "Work", "Work/Norvik GmbH", "Work/Norvik GmbH/Misc",
        ]
        var list = TopicList.starter
        _ = list.addTopic("Removed", to: "Example Ventures UG", at: current)
        _ = list.removeTopic("Removed", from: "Example Ventures UG", at: current.addingTimeInterval(1))
        let places = list.places(in: folders).map(\.path)
        #expect(places.filter { $0.hasPrefix("Example") } == ["Example Ventures UG", "Example Ventures UG/Steuer"])
        #expect(!list.isOldFolder(path("Example Ventures UG/Steuer"), folders: folders))
        #expect(list.isOldFolder(path("Example Ventures UG/Steuer/2024"), folders: folders))
        #expect(!places.contains("Car/Kestrel") && !places.contains("Other/Kestrel"))
        #expect(list.isOldFolder(path("Car/Kestrel"), folders: folders))
        #expect(list.isOldFolder(path("Other/Kestrel"), folders: folders))
        #expect(list.topics(in: path("Example Ventures UG"))?.isEmpty == true, "Own folders are places, never listed topics")
    }

    // MARK: Company topics

    @Test func companyTopicsAreOfferedOnlyToATopFolderThatNeverHadTopics() throws {
        var list = TopicList.starter
        #expect(list.offersCompanyTopics("Example Ventures UG"))
        #expect(list.offersCompanyTopics("example ventures ug"))
        #expect(!list.offersCompanyTopics("Work"), "The employer area")
        #expect(!list.offersCompanyTopics("Other"))
        #expect(!list.offersCompanyTopics("Car"), "It lists topics")
        _ = list.addTopic("Tax", to: "Example Ventures UG", at: current)
        #expect(!list.offersCompanyTopics("Example Ventures UG"))
        var removed = TopicList.starter
        _ = removed.addTopic("Tax", to: "Garden", at: current)
        _ = removed.removeTopic("Tax", from: "Garden", at: current.addingTimeInterval(1))
        #expect(!removed.offersCompanyTopics("Garden"), "A folder whose topics you removed isn't nagged")
    }

    @Test func addTopicsIsOneWriteForAllSixAndMakesNoFolder() throws {
        let f = try DomFixture()
        let store = TopicStore(folder: f.folder)
        try store.addTopics(TopicList.companyTopics, to: "Example Ventures UG")
        let list = store.read()
        #expect(list.topics(in: path("Example Ventures UG")) == TopicList.companyTopics)
        #expect(!list.offersCompanyTopics("Example Ventures UG"))
        #expect(!FileManager.default.fileExists(atPath: f.folder.root.appending(path: "Example Ventures UG").path(percentEncoded: false)))
        let written = try Data(contentsOf: f.folder.topicsURL)
        try store.addTopics(TopicList.companyTopics, to: "example ventures ug")
        #expect(try Data(contentsOf: f.folder.topicsURL) == written, "Nothing new, nothing written")
        try store.addTopics(["Tax", "Garden"], to: "Example Ventures UG")
        #expect(store.read().topics(in: path("Example Ventures UG")) == TopicList.companyTopics + ["Garden"])
    }

    @Test func addTopicsLiftsARemovalAndSkipsEmptyNames() throws {
        let f = try DomFixture()
        let store = TopicStore(folder: f.folder)
        try store.addTopics(["Tax", "Bank"], to: "Garden")
        try store.removeTopic("Tax", from: "Garden")
        #expect(store.read().topics(in: path("Garden")) == ["Bank"])
        try store.addTopics(["Tax", "  "], to: "Garden")
        #expect(store.read().topics(in: path("Garden")) == ["Tax", "Bank"])
    }

    // MARK: Notes

    @Test func aNoteIsCleanedToOneLineOf150CharactersAndSavedUnderItsKey() throws {
        let f = try DomFixture()
        let store = TopicStore(folder: f.folder)
        try store.setNote("  All car\n  insurance,\talso breakdown cover.  ", forKey: "Car/Insurance")
        #expect(store.read().note(for: path("Car/Insurance")) == "All car insurance, also breakdown cover.")

        try store.setNote(String(repeating: "a", count: 200), forKey: "Car")
        #expect(store.read().note(for: path("Car"))?.count == TopicList.maxNoteLength)
        #expect(TopicList.cleanNote("one\ntwo   three") == "one two three")
    }

    @Test func anEmptyNoteRemovesItAndAnUnchangedOneWritesNothing() throws {
        let f = try DomFixture()
        let store = TopicStore(folder: f.folder)
        try store.setNote("", forKey: "Car")
        #expect(!FileManager.default.fileExists(atPath: f.folder.topicsURL.path(percentEncoded: false)))

        try store.setNote("Everything about the car.", forKey: "Car")
        let bytes = try Data(contentsOf: f.folder.topicsURL)
        try store.setNote("Everything about the car.", forKey: "car")
        #expect(try Data(contentsOf: f.folder.topicsURL) == bytes)

        try store.setNote("   ", forKey: "Car")
        #expect(store.read().note(for: path("Car")) == nil)
    }

    @Test func keysCoverTopFoldersTopicsEmployersAndOneSharedKeyPerWorkTopic() {
        let list = TopicList.starter
        #expect(list.noteKey(for: path("Car")) == "Car")
        #expect(list.noteKey(for: path("Car/Insurance")) == "Car/Insurance")
        #expect(list.noteKey(for: path("Work/Norvik GmbH")) == "Work/Norvik GmbH")
        #expect(list.noteKey(for: path("Work/Norvik GmbH/Payroll")) == "Work/*/Payroll")
        #expect(list.noteKey(for: path("Work/Other GmbH/Payroll")) == "Work/*/Payroll")
        #expect(list.noteKey(topic: "Payroll", in: "Work") == "Work/*/Payroll")
        #expect(list.noteKey(for: path("Car/Insurance/Kestrel")) == nil)
    }

    @Test func aWorkTopicNoteIsSharedByEveryEmployer() throws {
        let f = try DomFixture()
        let store = TopicStore(folder: f.folder)
        try store.setNote("Payslips and salary statements.", forKey: "Work/*/Payroll")
        let list = store.read()
        #expect(list.note(for: path("Work/Norvik GmbH/Payroll")) == "Payslips and salary statements.")
        #expect(list.note(for: path("Work/Other GmbH/Payroll")) == "Payslips and salary statements.")
        #expect(list.note(for: path("Work/Norvik GmbH")) == nil)
    }

    @Test func onlyFoldersThatArePlacesCanHaveANote() {
        let folders = ["Car", "Car/Insurance", "Car/Kestrel", "Work", "Work/Norvik GmbH", "Work/Norvik GmbH/Payroll", "Work/Norvik GmbH/Misc"]
        let list = TopicList.starter
        for name in ["Car", "Car/Insurance", "Work", "Work/Norvik GmbH", "Work/Norvik GmbH/Payroll"] {
            #expect(list.canHaveNote(path(name), folders: folders), "\(name)")
        }
        for name in ["Car/Kestrel", "Work/Norvik GmbH/Misc"] {
            #expect(!list.canHaveNote(path(name), folders: folders), "\(name)")
        }
    }

    @Test func theNewestNoteWinsPerKeyAndARemovalWinsWhenNewest() throws {
        var mine = TopicList.starter
        _ = mine.setNote("Old words.", forKey: "Car", at: current)
        _ = mine.setNote("Mine.", forKey: "Health", at: current + 60)
        _ = mine.setNote("Kept.", forKey: "Apartment", at: current)
        var theirs = TopicList.starter
        _ = theirs.setNote("New words.", forKey: "car", at: current + 30)
        _ = theirs.setNote("Theirs.", forKey: "Health", at: current)
        _ = theirs.setNote("Gone.", forKey: "Apartment", at: current)
        _ = theirs.setNote("", forKey: "Apartment", at: current + 30)
        _ = theirs.setNote("Only theirs.", forKey: "Bank & Tax", at: current)
        mine.formUnion(theirs)
        #expect(mine.note(forKey: "Car") == "New words.")
        #expect(mine.note(forKey: "Health") == "Mine.")
        #expect(mine.note(forKey: "Apartment") == nil)
        #expect(mine.note(forKey: "Bank & Tax") == "Only theirs.")
        #expect(mine.notes.keys.filter { $0.lowercased() == "car" }.count == 1)
    }

    @Test func conflictVersionsAndSiblingCopiesMergeNotesNewestPerKey() throws {
        let f = try DomFixture()
        let fake = ConflictVersionsTests.FakeVersions()
        let store = TopicStore(folder: f.folder, conflicts: fake.seam(currentModified: current))
        var mine = TopicList.starter
        _ = mine.setNote("Mine.", forKey: "Car", at: current)
        try write(mine, to: f.folder.topicsURL)
        var theirs = TopicList.starter
        _ = theirs.setNote("Theirs.", forKey: "Car", at: current + 60)
        _ = theirs.setNote("Health words.", forKey: "Health", at: current)
        let other = f.temp.url.appending(path: "elsewhere.json")
        try write(theirs, to: other)
        fake.versions = [.init(url: other, modified: current + 60, isLocal: true)]
        #expect(store.read().note(forKey: "Car") == "Theirs.")
        #expect(store.read().note(forKey: "Health") == "Health words.")

        var sibling = TopicList.starter
        _ = sibling.setNote("From a copy.", forKey: "Apartment", at: current)
        try write(sibling, to: f.folder.dataFolder.appending(path: "topics 2.json"))
        fake.versions = []
        #expect(TopicStore(folder: f.folder).read().note(forKey: "Apartment") == "From a copy.")
    }

    @Test func renamingATopicOrAnAreaMovesItsNotes() throws {
        let f = try DomFixture()
        let store = TopicStore(folder: f.folder)
        try store.setNote("Car words.", forKey: "Car")
        try store.setNote("Insurance words.", forKey: "Car/Insurance")
        try store.setNote("Payroll words.", forKey: "Work/*/Payroll")
        try store.setNote("Employer words.", forKey: "Work/Norvik GmbH")

        try store.renameTopic("Insurance", to: "Car insurance", in: "Car")
        try store.renameTopic("Payroll", to: "Payslips", in: "Work")
        var list = store.read()
        #expect(list.note(forKey: "Car/Car insurance") == "Insurance words.")
        #expect(list.note(forKey: "Car/Insurance") == nil)
        #expect(list.note(forKey: "Work/*/Payslips") == "Payroll words.")
        #expect(list.note(forKey: "Work/*/Payroll") == nil)

        try store.renameArea("Car", to: "Vehicle")
        try store.renameArea("Work", to: "Jobs")
        list = store.read()
        #expect(list.note(forKey: "Vehicle") == "Car words.")
        #expect(list.note(forKey: "Vehicle/Car insurance") == "Insurance words.")
        #expect(list.note(forKey: "Jobs/*/Payslips") == "Payroll words.")
        #expect(list.note(forKey: "Jobs/Norvik GmbH") == "Employer words.")
        #expect(list.note(forKey: "Car") == nil)
        #expect(list.note(forKey: "Car/Car insurance") == nil)
    }

    @Test func aRenamedTopicsOldNoteDoesNotComeBackFromAnOlderCopy() throws {
        var older = TopicList.starter
        _ = older.setNote("Words.", forKey: "Car/Insurance", at: current)
        var renamed = older
        _ = renamed.renameTopic("Insurance", to: "Car insurance", in: "Car", at: current + 60)
        renamed.formUnion(older)
        #expect(renamed.note(forKey: "Car/Insurance") == nil)
        #expect(renamed.note(forKey: "Car/Car insurance") == "Words.")
    }

    @Test func renamingBackBringsTheNoteBack() throws {
        let f = try DomFixture()
        let store = TopicStore(folder: f.folder)
        try store.setNote("Words.", forKey: "Car/Insurance")
        try store.renameTopic("Insurance", to: "Car insurance", in: "Car")
        try store.renameTopic("Car insurance", to: "Insurance", in: "Car")
        #expect(store.read().note(forKey: "Car/Insurance") == "Words.")
        #expect(store.read().note(forKey: "Car/Car insurance") == nil)
    }

    @Test func notesRoundTripAndKeysDomDoesNotKnowAreKept() throws {
        let f = try DomFixture()
        let store = TopicStore(folder: f.folder)
        var fields = TopicList.starter.fields
        fields["futureKey"] = .string("kept")
        fields["notes"] = .object([
            "Car": .object(["text": .string("Words."), "updated": .string("2026-12-04T10:00:00.000Z")]),
            "Broken": .string("not an entry"),
            "NoText": .object(["updated": .string("2026-12-04T10:00:00.000Z")]),
        ])
        try DetailsStore.encode(fields).write(to: f.folder.topicsURL)
        #expect(store.read().note(forKey: "Car") == "Words.")
        #expect(store.read().notes.count == 1)

        try store.setNote("Health words.", forKey: "Health")
        let written = try self.fields(f.folder.topicsURL)
        #expect(written["futureKey"] == .string("kept"))
        guard case .object(let notes)? = written["notes"], case .object(let car)? = notes["Car"] else {
            Issue.record("no notes object")
            return
        }
        #expect(car["text"] == .string("Words."))
        #expect(notes["Health"] != nil)
        #expect(TopicList.starter.fields["notes"] == nil)
    }
}
