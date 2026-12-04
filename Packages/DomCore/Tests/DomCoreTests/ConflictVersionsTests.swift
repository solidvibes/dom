@testable import DomCore
import Foundation
import Synchronization
import Testing

/// A details file with an iCloud conflict version from another device.
struct ConflictVersionsTests {
    let id = DocumentID(hex: String(repeating: "1f", count: 32))!
    let current = Date(timeIntervalSince1970: 1_793_481_243)

    final class FakeVersions: Sendable {
        private struct State {
            var versions: [ConflictVersions.Version] = []
            var resolved: [URL] = []
        }

        private let state = Mutex(State())

        var versions: [ConflictVersions.Version] {
            get { state.withLock { $0.versions } }
            set { state.withLock { $0.versions = newValue } }
        }

        var resolved: [URL] { state.withLock { $0.resolved } }

        func seam(currentModified: Date) -> ConflictVersions {
            ConflictVersions(
                unresolved: { _ in self.versions },
                currentModified: { _ in currentModified },
                resolve: { _, url in
                    self.state.withLock { state in
                        state.resolved.append(url)
                        state.versions.removeAll { $0.url == url }
                    }
                }
            )
        }
    }

    func letter(sender: String) -> DocumentDetails {
        var details = DocumentDetails(
            id: id, state: .ready, folder: "Inbox", fileName: "Scan.pdf", fileSize: 24,
            originalFileName: "Scan.pdf", addedAt: current
        )
        details.sender = sender
        return details
    }

    @Test func newerVersionNotHereYetBlocksWrites() throws {
        let temp = try TempFolder()
        let folder = DomFolder(root: temp.url)
        try DetailsStore(folder: folder).write(letter(sender: "Stadtwerke"))
        let before = try Data(contentsOf: folder.detailsURL(for: id))
        let fake = FakeVersions()
        fake.versions = [.init(url: temp.url.appending(path: "elsewhere.json"), modified: current + 60, isLocal: false)]
        let store = DetailsStore(folder: folder, conflicts: fake.seam(currentModified: current))

        #expect(try store.read(id)?.sender == "Stadtwerke")
        #expect(throws: DetailsStore.WaitingForICloud.self) { try store.write(letter(sender: "Lichtwerke")) }
        #expect(try Data(contentsOf: folder.detailsURL(for: id)) == before)
        #expect(fake.resolved.isEmpty)
    }

    @Test func olderVersionNotHereYetDoesNotBlock() throws {
        let temp = try TempFolder()
        let folder = DomFolder(root: temp.url)
        try DetailsStore(folder: folder).write(letter(sender: "Stadtwerke"))
        let fake = FakeVersions()
        fake.versions = [.init(url: temp.url.appending(path: "elsewhere.json"), modified: current - 60, isLocal: false)]
        let store = DetailsStore(folder: folder, conflicts: fake.seam(currentModified: current))

        try store.write(letter(sender: "Lichtwerke"))

        #expect(try store.read(id)?.sender == "Lichtwerke")
        #expect(fake.resolved.isEmpty)
    }

    @Test func onceHereTheNewerVersionIsMergedAndWritesGoOn() throws {
        let temp = try TempFolder()
        let folder = DomFolder(root: temp.url)
        try DetailsStore(folder: folder).write(letter(sender: "Stadtwerke"))
        let other = temp.url.appending(path: "elsewhere.json")
        var edited = letter(sender: "Lichtwerke")
        edited.toDo = "Pay Lichtwerke"
        try DetailsStore.encode(try DetailsStore.fields(of: edited)).write(to: other)
        let fake = FakeVersions()
        fake.versions = [.init(url: other, modified: current + 60, isLocal: true)]
        let store = DetailsStore(folder: folder, conflicts: fake.seam(currentModified: current))

        let merged = try #require(try store.read(id))
        #expect(merged.sender == "Lichtwerke")
        #expect(merged.toDo == "Pay Lichtwerke")
        #expect(fake.resolved == [other])

        var next = merged
        next.subject = "October"
        try store.write(next)
        #expect(try store.read(id)?.toDo == "Pay Lichtwerke")
    }

    @Test func aMergeThatChangesNothingWritesNothing() throws {
        let temp = try TempFolder()
        let folder = DomFolder(root: temp.url)
        try DetailsStore(folder: folder).write(letter(sender: "Stadtwerke"))
        let url = folder.detailsURL(for: id)
        let other = temp.url.appending(path: "elsewhere.json")
        try FileManager.default.copyItem(at: url, to: other)
        let fileNumber = try FileManager.default.attributesOfItem(atPath: url.path(percentEncoded: false))[.systemFileNumber] as? Int
        let fake = FakeVersions()
        fake.versions = [.init(url: other, modified: current - 60, isLocal: true)]
        let store = DetailsStore(folder: folder, conflicts: fake.seam(currentModified: current))

        #expect(try store.read(id)?.sender == "Stadtwerke")
        #expect(fake.resolved == [other])
        #expect(try FileManager.default.attributesOfItem(atPath: url.path(percentEncoded: false))[.systemFileNumber] as? Int == fileNumber)
    }
}
