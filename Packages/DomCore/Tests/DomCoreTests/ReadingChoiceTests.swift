@testable import DomCore
import Foundation
import Testing

struct ReadingChoiceTests {
    private func store() throws -> (ReadingChoiceStore, TempFolder) {
        let temp = try TempFolder()
        let folder = DomFolder(root: temp.url)
        try folder.setUp()
        return (ReadingChoiceStore(folder: folder), temp)
    }

    private func json(_ store: ReadingChoiceStore) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: store.folder.readingChoiceURL)) as? [String: Any])
    }

    @Test func defaultsKeepHealthAndMePapersOffline() {
        let choice = ReadingChoice()
        #expect(choice.reader == nil)
        #expect(choice.excludedFolders == ["Health"])
        #expect(choice.mePapersExcluded)
    }

    @Test func aReaderThisBuildDoesntKnowReadsAsNotChosen() throws {
        let data = Data(#"{"schema": 1, "reader": "gpt", "macReader": "builtIn", "excludedFolders": ["Health"], "mePapersExcluded": true}"#.utf8)
        let choice = try JSONDecoder().decode(ReadingChoice.self, from: data)
        #expect(choice.reader == nil)
        #expect(choice.macReader == .builtIn)
    }

    @Test func missingExclusionsReadAsTheDefaults() throws {
        let choice = try JSONDecoder().decode(ReadingChoice.self, from: Data(#"{"reader": "mistral"}"#.utf8))
        #expect(choice.reader == .mistral)
        #expect(choice.excludedFolders == ["Health"])
        #expect(choice.mePapersExcluded)
    }

    @Test func noFileIsNoChoice() throws {
        let (store, temp) = try store()
        _ = temp
        #expect(store.read() == nil)
    }

    @Test func writesAndReadsTheChoice() throws {
        let (store, temp) = try store()
        _ = temp
        let choice = ReadingChoice(
            reader: .claude, macReader: .ollama, ollamaModel: "made-up-model", excludedFolders: ["Health", "Bank & Tax"], mePapersExcluded: false
        )
        try store.write(choice)
        #expect(store.read() == choice)
        let fields = try json(store)
        #expect(fields["schema"] as? Int == 1)
        #expect(fields["reader"] as? String == "claude")
        #expect(Set(fields.keys) == ["schema", "reader", "macReader", "ollamaModel", "excludedFolders", "mePapersExcluded"])
    }

    @Test func aWriteKeepsKeysAndAReaderThisBuildDoesntKnow() throws {
        let (store, temp) = try store()
        _ = temp
        try Data(#"{"schema": 1, "reader": "gpt", "later": {"a": 1}, "excludedFolders": ["Health"]}"#.utf8).write(to: store.folder.readingChoiceURL)
        var choice = try #require(store.read())
        choice.excludedFolders.append("Work")
        try store.write(choice)
        let fields = try json(store)
        #expect(fields["reader"] as? String == "gpt")
        #expect(fields["later"] != nil)
        #expect(store.read()?.excludedFolders == ["Health", "Work"])
    }

    @Test(arguments: [
        (#"not json"#, ReadingChoiceStoreError.broken),
        (#"{"excludedFolders": "Health"}"#, .broken),
        (#"{"schema": 2, "reader": "mistral"}"#, .newerSchema),
    ])
    func aBrokenOrNewerFileIsNoChoiceAndNeverRewritten(text: String, error: ReadingChoiceStoreError) throws {
        let (store, temp) = try store()
        _ = temp
        try Data(text.utf8).write(to: store.folder.readingChoiceURL)
        #expect(store.read() == nil)
        #expect(throws: error) { try store.write(ReadingChoice(reader: .claude)) }
        #expect(try Data(contentsOf: store.folder.readingChoiceURL) == Data(text.utf8))
    }

    @Test func aFileStillInICloudIsNoChoiceAndBlocksWrites() throws {
        let (store, temp) = try store()
        _ = temp
        try Data().write(to: CloudPlaceholder.placeholderURL(for: store.folder.readingChoiceURL))
        #expect(store.read() == nil)
        #expect(throws: ReadingChoiceStoreError.waitingForICloud) { try store.write(ReadingChoice(reader: .claude)) }
    }

    @Test func theConflictVersionChangedLastWins() throws {
        let temp = try TempFolder()
        let folder = DomFolder(root: temp.url)
        try folder.setUp()
        try ReadingChoiceStore(folder: folder).write(ReadingChoice(reader: .mistral))
        let other = temp.url.appending(path: "other.json")
        try Data(#"{"schema": 1, "reader": "apple", "excludedFolders": ["Health", "Work"], "mePapersExcluded": true}"#.utf8).write(to: other)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let fake = ConflictVersionsTests.FakeVersions()
        fake.versions = [.init(url: other, modified: now + 60, isLocal: true)]
        let store = ReadingChoiceStore(folder: folder, conflicts: fake.seam(currentModified: now))

        #expect(store.read() == ReadingChoice(reader: .apple, excludedFolders: ["Health", "Work"]))
        #expect(fake.resolved == [other])
    }

    @Test func aConflictNeverDropsAnExclusion() throws {
        let temp = try TempFolder()
        let folder = DomFolder(root: temp.url)
        try folder.setUp()
        try ReadingChoiceStore(folder: folder).write(ReadingChoice(reader: .mistral, excludedFolders: ["Health", "Bank & Tax"]))
        let other = temp.url.appending(path: "other.json")
        try Data(#"{"schema": 1, "reader": "claude", "excludedFolders": ["Work"], "mePapersExcluded": false}"#.utf8).write(to: other)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let fake = ConflictVersionsTests.FakeVersions()
        fake.versions = [.init(url: other, modified: now + 60, isLocal: true)]
        let store = ReadingChoiceStore(folder: folder, conflicts: fake.seam(currentModified: now))

        #expect(store.read() == ReadingChoice(reader: .claude, excludedFolders: ["Work", "Health", "Bank & Tax"], mePapersExcluded: true))
    }

    @Test func aNewerConflictVersionNotHereYetBlocksWrites() throws {
        let temp = try TempFolder()
        let folder = DomFolder(root: temp.url)
        try folder.setUp()
        try ReadingChoiceStore(folder: folder).write(ReadingChoice(reader: .mistral))
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let fake = ConflictVersionsTests.FakeVersions()
        fake.versions = [.init(url: temp.url.appending(path: "elsewhere.json"), modified: now + 60, isLocal: false)]
        let store = ReadingChoiceStore(folder: folder, conflicts: fake.seam(currentModified: now))

        #expect(store.read() == nil)
        #expect(throws: ReadingChoiceStoreError.waitingForICloud) { try store.write(ReadingChoice(reader: .claude)) }
    }

    @Test func renameSwapsTheNameAndChangingCaseKeepsOne() throws {
        let (store, temp) = try store()
        _ = temp
        try store.write(ReadingChoice(excludedFolders: ["Health", "Car", "Work"]))
        try store.addRenamed(from: "Car", to: "Vehicle")
        #expect(store.read()?.excludedFolders == ["Health", "Vehicle", "Car", "Work"])
        try store.removeRenamed(from: "Car", to: "Vehicle")
        #expect(store.read()?.excludedFolders == ["Health", "Vehicle", "Work"])

        try store.addRenamed(from: "work", to: "Work")
        try store.removeRenamed(from: "work", to: "Work")
        #expect(store.read()?.excludedFolders == ["Health", "Vehicle", "Work"])
    }

    @Test func renamingAFolderOffTheListWritesNothing() throws {
        let (store, temp) = try store()
        _ = temp
        try store.addRenamed(from: "Car", to: "Vehicle")
        #expect(!FileManager.default.fileExists(atPath: store.folder.readingChoiceURL.path(percentEncoded: false)))
        try store.write(ReadingChoice())
        try store.addRenamed(from: "Car", to: "Vehicle")
        try store.removeRenamed(from: "Car", to: "Vehicle")
        #expect(store.read()?.excludedFolders == ["Health"])
    }

    @Test func createWritesOnlyWhenNoFileIsThere() throws {
        let (store, temp) = try store()
        _ = temp
        #expect(try store.create(ReadingChoice(reader: .ollama, ollamaModel: "made-up-model")))
        #expect(store.read()?.reader == .ollama)
        #expect(try !store.create(ReadingChoice(reader: .builtIn)))
        #expect(store.read()?.reader == .ollama, "Another device's file is never replaced")
    }

    @Test func createLeavesABrokenFileOrAPlaceholderAlone() throws {
        let (store, temp) = try store()
        _ = temp
        try Data("{".utf8).write(to: store.folder.readingChoiceURL)
        #expect(try !store.create(ReadingChoice(reader: .builtIn)))
        #expect(try Data(contentsOf: store.folder.readingChoiceURL) == Data("{".utf8))

        let (other, otherTemp) = try self.store()
        _ = otherTemp
        try Data().write(to: CloudPlaceholder.placeholderURL(for: other.folder.readingChoiceURL))
        #expect(try !other.create(ReadingChoice(reader: .builtIn)))
        #expect(!FileManager.default.fileExists(atPath: other.folder.readingChoiceURL.path(percentEncoded: false)))
    }

    @Test func removingTheChosenKeyFallsBackToApplesAIElseDomsOwn() {
        let choice = ReadingChoice(reader: .mistral, excludedFolders: ["Health", "Bank & Tax"], mePapersExcluded: false)
        #expect(choice.removingKey(of: .mistral, appleReady: true).reader == .apple)
        #expect(choice.removingKey(of: .mistral, appleReady: false).reader == .builtIn)
        #expect(choice.removingKey(of: .mistral, appleReady: true).excludedFolders == ["Health", "Bank & Tax"])
        #expect(choice.removingKey(of: .claude, appleReady: true) == choice, "Another AI's key: the choice stays")
    }
}

struct ReadWithPlaceTests {
    @Test func oldDetailsHaveNoPlaceAndAnUnknownPlaceReadsAsNone() throws {
        let old = try JSONDecoder().decode(ReadWith.self, from: Data(#"{"model": "made-up", "ocr": false}"#.utf8))
        #expect(old == ReadWith(model: "made-up", ocr: false))
        let later = try JSONDecoder().decode(ReadWith.self, from: Data(#"{"model": "made-up", "ocr": true, "place": "watch"}"#.utf8))
        #expect(later == ReadWith(model: "made-up", ocr: true))
    }

    @Test func placeRoundTrips() throws {
        let read = ReadWith(model: "Mistral (online)", ocr: false, place: .iPhone)
        #expect(try JSONDecoder().decode(ReadWith.self, from: JSONEncoder().encode(read)) == read)
    }
}
