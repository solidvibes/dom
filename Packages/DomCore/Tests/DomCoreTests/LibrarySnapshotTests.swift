@testable import DomCore
import Foundation
import Testing

struct LibrarySnapshotTests {
    @Test func readsTheFolderWithItsListsAndHeartbeat() throws {
        let t = try TidyFixture()
        try t.letter("Kestrel 2019.pdf")
        try t.writeGuesses()
        try t.f.document("Inbox", DomFixture.billName)
        try TopicStore(folder: t.f.folder).addTopic("Dentist", to: "Health")
        let rule = SortingRule(kind: .from, name: "Lichtwerke", folder: FolderPath(path: "Apartment")!)
        try RuleStore(folder: t.f.folder).add(rule)
        try ReaderHeartbeat(hostName: "Made-up Mac", heartbeat: Date(timeIntervalSince1970: 1_793_481_243), lastReadAt: nil)
            .write(in: t.f.folder)

        let snapshot = try #require(LibrarySnapshot.read(Library(folder: t.f.folder), index: SearchIndex()))
        #expect(snapshot.library.inbox.map(\.fileName) == [DomFixture.billName])
        #expect(snapshot.index.search("lichtwerke").map(\.item.fileName).contains(DomFixture.billName))
        #expect(snapshot.topics.topics(in: FolderPath(path: "Health")!)?.contains("Dentist") == true)
        #expect(snapshot.rules.rules == [rule])
        #expect(snapshot.tidySuggestions.map(\.from.path) == ["Car/Kestrel"])
        #expect(snapshot.heartbeat?.hostName == "Made-up Mac")
    }

    @Test func readsTheFilingRequestsOfInboxLetters() throws {
        let t = try TidyFixture()
        let unread = try #require(DocumentID(hex: String(repeating: "ab", count: 32)))
        let elsewhere = try #require(DocumentID(hex: String(repeating: "cd", count: 32)))
        let asked = Date(timeIntervalSince1970: 1_793_481_243)
        let store = FileRequestStore(folder: t.f.folder)
        try store.write(FileRequest(folder: "Apartment/Insurance", asked: asked), for: unread)
        try store.write(FileRequest(folder: "Car", asked: asked), for: elsewhere)

        let snapshot = try #require(LibrarySnapshot.read(Library(folder: t.f.folder), index: SearchIndex(), letters: [unread]))
        #expect(snapshot.fileRequests == [unread: FileRequest(folder: "Apartment/Insurance", asked: asked)])
    }

    @Test func aFolderThatCantBeReadGivesNothing() throws {
        let temp = try TempFolder()
        let notAFolder = try temp.file("Dom")
        #expect(LibrarySnapshot.read(Library(folder: DomFolder(root: notAFolder)), index: SearchIndex()) == nil)
    }
}
