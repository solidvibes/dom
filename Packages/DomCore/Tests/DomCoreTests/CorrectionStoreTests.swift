@testable import DomCore
import Foundation
import Testing

struct CorrectionStoreTests {
    let id = DocumentID(hex: String(repeating: "2c", count: 32))!
    let early = Date(timeIntervalSince1970: 1_793_000_000)
    let late = Date(timeIntervalSince1970: 1_793_000_100)

    func folder() throws -> (DomFolder, TempFolder) {
        let temp = try TempFolder()
        return (DomFolder(root: temp.url.appending(path: "Dom", directoryHint: .isDirectory)), temp)
    }

    @Test func noFileIsNoCorrections() throws {
        let (folder, _) = try folder()
        #expect(CorrectionStore(folder: folder).find(id) == .none)
        #expect(CorrectionStore(folder: folder).read(id).isEmpty)
    }

    @Test func aFieldIsSetAndReadBackWithTheOthersKept() throws {
        let (folder, _) = try folder()
        let store = CorrectionStore(folder: folder)
        try store.set(.iban, to: .string("DE02120300000000202051"), for: id, at: early)
        try store.set(.amount, to: Corrections.json(Amount(minor: 4915, currency: "EUR")), for: id, at: late)
        try store.set(.amount, to: .null, for: id, at: late.addingTimeInterval(1))

        let read = store.read(id)
        #expect(read.text(.iban) == .value("DE02120300000000202051"))
        #expect(read.amount() == .removed)
        #expect(read.entry(.amount)?.updated == late.addingTimeInterval(1))
        let json = try String(contentsOf: folder.correctionsURL(for: id), encoding: .utf8)
        #expect(json.contains("\"schema\" : 1"))
    }

    @Test func aBrokenFileIsNeverRewritten() throws {
        let (folder, _) = try folder()
        try FileManager.default.createDirectory(at: folder.correctionsFolder, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: folder.correctionsURL(for: id))
        let store = CorrectionStore(folder: folder)

        #expect(store.find(id) == .unreadable)
        #expect(throws: CorrectionStoreError.unreadable) { try store.set(.sender, to: .string("X"), for: id) }
        #expect(try String(contentsOf: folder.correctionsURL(for: id), encoding: .utf8) == "not json")
    }

    @Test func aNewerSchemaIsNeverRewritten() throws {
        let (folder, _) = try folder()
        try FileManager.default.createDirectory(at: folder.correctionsFolder, withIntermediateDirectories: true)
        let newer = #"{"schema": 2, "id": "x", "fields": {}}"#
        try Data(newer.utf8).write(to: folder.correctionsURL(for: id))
        let store = CorrectionStore(folder: folder)

        #expect(store.find(id) == .unreadable)
        #expect(throws: CorrectionStoreError.unreadable) { try store.set(.sender, to: .string("X"), for: id) }
        #expect(try String(contentsOf: folder.correctionsURL(for: id), encoding: .utf8) == newer)
    }

    @Test func aPlaceholderIsDownloadingNotNone() throws {
        let (folder, _) = try folder()
        try FileManager.default.createDirectory(at: folder.correctionsFolder, withIntermediateDirectories: true)
        try Data().write(to: CloudPlaceholder.placeholderURL(for: folder.correctionsURL(for: id)))
        let store = CorrectionStore(folder: folder)

        #expect(store.find(id) == .downloading)
        #expect(throws: CorrectionStoreError.waitingForICloud) { try store.set(.sender, to: .string("X"), for: id) }
    }

    @Test func copiesMergePerFieldNewestWinning() throws {
        let (folder, _) = try folder()
        let store = CorrectionStore(folder: folder)
        try store.set(.sender, to: .string("Older"), for: id, at: early)
        try store.set(.iban, to: .string("DE02120300000000202051"), for: id, at: early)
        var copy = Corrections()
        copy.set(.sender, to: .string("Newer"), at: late)
        copy.set(.reference, to: .string("123456"), at: early)
        try copy.encoded(for: id).write(to: folder.correctionsFolder.appending(path: "\(id.hex) 2.json", directoryHint: .notDirectory))

        let read = store.read(id)
        #expect(read.text(.sender) == .value("Newer"))
        #expect(read.text(.iban) == .value("DE02120300000000202051"))
        #expect(read.text(.reference) == .value("123456"))
    }

    @Test func aConflictVersionMergesAndIsResolved() throws {
        let (folder, temp) = try folder()
        try CorrectionStore(folder: folder).set(.sender, to: .string("Older"), for: id, at: early)
        var other = Corrections()
        other.set(.sender, to: .string("Newer"), at: late)
        other.set(.recipient, to: .string("Beispiel GmbH"), at: early)
        let versionURL = try temp.file("version.json", "")
        try other.encoded(for: id).write(to: versionURL)
        let versions = ConflictVersionsTests.FakeVersions()
        versions.versions = [ConflictVersions.Version(url: versionURL, modified: late, isLocal: true)]
        let store = CorrectionStore(folder: folder, conflicts: versions.seam(currentModified: early))

        let read = store.read(id)
        #expect(read.text(.sender) == .value("Newer"))
        #expect(read.text(.recipient) == .value("Beispiel GmbH"))
        #expect(versions.resolved == [versionURL])
    }

    @Test func aVersionNotHereYetWaits() throws {
        let (folder, temp) = try folder()
        try CorrectionStore(folder: folder).set(.sender, to: .string("Older"), for: id, at: early)
        let versions = ConflictVersionsTests.FakeVersions()
        versions.versions = [ConflictVersions.Version(url: try temp.file("v.json", ""), modified: late, isLocal: false)]
        let store = CorrectionStore(folder: folder, conflicts: versions.seam(currentModified: early))

        #expect(store.find(id) == .downloading)
        #expect(throws: CorrectionStoreError.waitingForICloud) { try store.set(.sender, to: .string("X"), for: id) }
    }
}
