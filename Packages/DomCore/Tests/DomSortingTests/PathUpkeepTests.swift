import DomCore
@testable import DomSorting
import Foundation
import Testing

struct PathUpkeepTests {
    let h: Harness
    let store: DetailsStore

    init() throws {
        h = try Harness()
        store = DetailsStore(folder: h.folder)
    }

    func url(_ folderName: String, _ name: String) -> URL {
        h.folder.root.appending(path: folderName, directoryHint: .isDirectory).appending(path: name, directoryHint: .notDirectory)
    }

    @discardableResult
    func document(_ folderName: String, _ name: String, state: DocumentState = .ready, text: String = "Made-up electricity bill") throws -> DocumentDetails {
        let file = url(folderName, name)
        try Data(text.utf8).write(to: file)
        var details = DocumentDetails(
            id: try DocumentID.of(fileAt: file), state: state, folder: folderName, fileName: name,
            fileSize: Int64(text.utf8.count), originalFileName: "Scan.pdf", addedAt: Harness.today
        )
        details.sender = "Lichtwerke"
        details.toDo = "Pay Lichtwerke €84.20"
        details.suggestedFolder = "Apartment"
        details.done = Done(renamed: true, tagged: true, reminder: true, event: true)
        try store.write(details)
        return details
    }

    func move(_ from: (String, String), _ to: (String, String)) throws {
        try FileManager.default.moveItem(at: url(from.0, from.1), to: url(to.0, to.1))
    }

    func run() throws -> Int {
        var cache = IDCache()
        return try PathUpkeep(folder: h.folder, store: store).run(idCache: &cache)
    }

    @Test func movedInFinderBecomesFiledAndLosesTheTag() throws {
        let details = try document("Inbox", Harness.sortedName)
        try SuggestionTag.add("Apartment", to: url("Inbox", Harness.sortedName))
        try move(("Inbox", Harness.sortedName), ("Apartment", Harness.sortedName))

        #expect(try run() == 1)
        var expected = details
        expected.state = .filed
        expected.folder = "Apartment"
        #expect(try store.read(details.id) == expected)
        #expect(!SuggestionTag.has("Apartment", url("Apartment", Harness.sortedName)))
        #expect(try run() == 0)
    }

    @Test func renamedAndMovedIsFoundByContent() throws {
        let details = try document("Inbox", Harness.sortedName)
        try move(("Inbox", Harness.sortedName), ("Apartment", "Power October.pdf"))

        #expect(try run() == 1)
        let fixed = try #require(try store.read(details.id))
        #expect(fixed.folder == "Apartment")
        #expect(fixed.fileName == "Power October.pdf")
        #expect(fixed.state == .filed)
        #expect(try FileManager.default.contentsOfDirectory(atPath: url("Apartment", "").path(percentEncoded: false)) == ["Power October.pdf"])
    }

    @Test func renamedInsideInboxIsLeftToTheSorterPass() async throws {
        let details = try document("Inbox", Harness.sortedName)
        try move(("Inbox", Harness.sortedName), ("Inbox", "Power October.pdf"))

        #expect(try run() == 0)
        #expect(try store.read(details.id) == details)
        await h.sorter().sortInbox()
        let fixed = try #require(try store.read(details.id))
        #expect(try FileManager.default.contentsOfDirectory(atPath: url("Inbox", "").path(percentEncoded: false)) == ["Power October.pdf"])
        #expect(fixed.fileName == "Power October.pdf")
        #expect(fixed.state == .ready)
    }

    @Test func onlyDownloadedPDFsOfTheSameSizeAreHashed() throws {
        let details = try document("Inbox", Harness.sortedName)
        try FileManager.default.removeItem(at: url("Inbox", Harness.sortedName))
        // Unreadable files: hashing any of them would throw.
        let sameSizePhoto = try write("Health", "Photo.jpg", "Made-up electricity bill")
        let otherSize = try write("Car", "Longer.pdf", "A longer made-up letter, not the bill")
        try write("Other", ".Scan.pdf.icloud", "")
        for file in [sameSizePhoto, otherSize] {
            try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: file.path(percentEncoded: false))
        }
        defer {
            for file in [sameSizePhoto, otherSize] {
                try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path(percentEncoded: false))
            }
        }

        #expect(try run() == 0)
        #expect(try store.read(details.id) == details)
    }

    @Test func ownFilesAndOtherDocumentsAreLeftAlone() throws {
        let filed = try document("Car", "2026-09-01 · ADAC · Membership.pdf", state: .filed, text: "A made-up membership")
        let needsLook = try document("Inbox", "Scan.pdf", state: .needsLook, text: "A made-up locked letter")
        let gone = try document("Inbox", "Gone.pdf", text: "A made-up letter the owner took out")
        try FileManager.default.removeItem(at: url("Inbox", "Gone.pdf"))
        try write("Health", "My own notes.pdf", "The owner's own made-up notes")
        try SuggestionTag.add("Health", to: url("Health", "My own notes.pdf"))

        #expect(try run() == 0)
        #expect(try store.read(filed.id) == filed)
        #expect(try store.read(needsLook.id) == needsLook)
        #expect(try store.read(gone.id) == gone)
        #expect(SuggestionTag.has("Health", url("Health", "My own notes.pdf")))
    }

    @Test func filedOnTheIPhoneLosesTheTag() throws {
        try document("Apartment", Harness.sortedName, state: .filed)
        try SuggestionTag.add("Apartment", to: url("Apartment", Harness.sortedName))
        try SuggestionTag.add("Important", to: url("Apartment", Harness.sortedName))

        #expect(try run() == 0)
        let tags = try url("Apartment", Harness.sortedName).resourceValues(forKeys: [.tagNamesKey]).tagNames
        #expect(tags == ["Important"])
    }

    @Test func moveBetweenSubfoldersIsFollowed() throws {
        let work = h.folder.root.appending(path: "Work", directoryHint: .isDirectory)
        for name in ["Norvik GmbH", "Payroll"] {
            try FileManager.default.createDirectory(at: work.appending(path: name), withIntermediateDirectories: true)
        }
        let details = try document("Work/Norvik GmbH", Harness.sortedName, state: .filed)
        try move(("Work/Norvik GmbH", Harness.sortedName), ("Work/Payroll", Harness.sortedName))

        #expect(try run() == 1)
        #expect(try store.read(details.id)?.folder == "Work/Payroll")
        #expect(try run() == 0)
    }

    @Test func labelsAreMirroredAndARemovedLabelLosesOnlyDomsTag() throws {
        var details = try document("Apartment", Harness.sortedName, state: .filed)
        let file = url("Apartment", Harness.sortedName)
        try (file as NSURL).setResourceValue(["Important"], forKey: .tagNamesKey)
        details.labels = ["Lichtwerke", "Electricity"]
        try store.write(details)

        #expect(try run() == 1)
        #expect(try store.read(details.id)?.labelTags == ["Lichtwerke", "Electricity"])
        #expect(try tags(file) == ["Important", "Lichtwerke", "Electricity"])
        #expect(try run() == 0)

        details = try #require(try store.read(details.id))
        details.labels = ["Electricity"]
        try store.write(details)
        #expect(try run() == 1)
        #expect(try store.read(details.id)?.labelTags == ["Electricity"])
        #expect(try tags(file) == ["Important", "Electricity"])
    }

    @Test func writesOnlyItsThreeFields() throws {
        let details = try document("Inbox", Harness.sortedName)
        var fields = try JSONDecoder().decode(DetailsStore.Fields.self, from: Data(contentsOf: h.folder.detailsURL(for: details.id)))
        fields["fromANewerApp"] = .string("made-up")
        try JSONEncoder().encode(fields).write(to: h.folder.detailsURL(for: details.id))
        try move(("Inbox", Harness.sortedName), ("Apartment", Harness.sortedName))

        _ = try run()
        let written = try JSONDecoder().decode(DetailsStore.Fields.self, from: Data(contentsOf: h.folder.detailsURL(for: details.id)))
        let changed = Set(written.keys.filter { written[$0] != fields[$0] })
        #expect(changed == ["folder", "state"])
        #expect(written["fromANewerApp"] == .string("made-up"))
    }

    @Test func sorterWritesItsHeartbeat() async throws {
        let before = ReaderHeartbeat(hostName: "Made-up MacBook", heartbeat: .distantPast, lastReadAt: Date(timeIntervalSince1970: 1_700_000_000))
        try before.write(in: h.folder)
        let sorter = h.sorter()
        await sorter.sortInbox()
        let started = try #require(ReaderHeartbeat.read(in: h.folder))
        #expect(started.heartbeat == Harness.today)
        #expect(started.lastReadAt == before.lastReadAt)
        #expect(started.model == "mistral")

        try h.inboxFile("Scan.pdf", "Made-up electricity bill")
        await sorter.sortInbox()
        #expect(ReaderHeartbeat.read(in: h.folder)?.lastReadAt == Harness.today)
        #expect(ReaderStatus(ReaderHeartbeat.read(in: h.folder), now: Harness.today) == .on(lastReadAt: Harness.today))
    }

    @Test func sorterFixesPathsOnItsFirstPass() async throws {
        let details = try document("Inbox", Harness.sortedName)
        try move(("Inbox", Harness.sortedName), ("Apartment", Harness.sortedName))
        await h.sorter().sortInbox()
        #expect(try store.read(details.id)?.state == .filed)
        #expect(try store.read(details.id)?.folder == "Apartment")
    }

    private func tags(_ file: URL) throws -> [String] {
        var file = file
        file.removeAllCachedResourceValues()
        return try file.resourceValues(forKeys: [.tagNamesKey]).tagNames ?? []
    }

    @discardableResult
    private func write(_ folderName: String, _ name: String, _ text: String) throws -> URL {
        let file = url(folderName, name)
        try Data(text.utf8).write(to: file)
        return file
    }
}
