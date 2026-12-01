import CryptoKit
import DomCore
@testable import DomSorting
import Foundation
import Testing

struct ThumbnailUpkeepTests {
    let h: Harness
    let store: DetailsStore

    init() throws {
        h = try Harness()
        store = DetailsStore(folder: h.folder)
    }

    /// A real one-page PDF with its details; `line` makes each letter's content, and so its ID, its own.
    @discardableResult
    func letter(_ folderName: String, _ name: String, state: DocumentState = .filed, line: String) throws -> DocumentID {
        let folderURL = h.folder.root.appending(path: folderName, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: true)
        let url = folderURL.appending(path: name, directoryHint: .notDirectory)
        try TextReaderTests.makePDF([.text(TextReaderTests.englishLetter + [line])], at: url)
        let id = try DocumentID.of(fileAt: url)
        let details = DocumentDetails(
            id: id, state: state, folder: folderName, fileName: name,
            fileSize: Int64(try Data(contentsOf: url).count), originalFileName: name, addedAt: Harness.today
        )
        try store.write(details)
        return id
    }

    func hasThumbnail(_ id: DocumentID) -> Bool {
        FileManager.default.fileExists(atPath: h.folder.thumbnailURL(for: id).path(percentEncoded: false))
    }

    func run() throws -> (made: Int, removed: Int) {
        var unrenderable = Set<DocumentID>()
        return try ThumbnailUpkeep(folder: h.folder).run(unrenderable: &unrenderable)
    }

    /// Every file outside `.dom/thumbs/` with a hash of its bytes.
    func snapshot() throws -> [String: String] {
        let root = h.folder.root.standardizedFileURL.path(percentEncoded: false)
        let enumerator = try #require(FileManager.default.enumerator(at: h.folder.root, includingPropertiesForKeys: [.isRegularFileKey]))
        var files: [String: String] = [:]
        for case let url as URL in enumerator where (try url.resourceValues(forKeys: [.isRegularFileKey])).isRegularFile == true {
            let path = String(url.standardizedFileURL.path(percentEncoded: false).dropFirst(root.count))
            guard !path.contains(".dom/thumbs/") else { continue }
            files[path] = SHA256.hash(data: try Data(contentsOf: url)).description
        }
        return files
    }

    @Test func fillsInInboxNeedsALookAndFiledFolders() throws {
        let ready = try letter("Inbox", "Ready.pdf", state: .ready, line: "ready")
        let needsLook = try letter("Inbox", "Look.pdf", state: .needsLook, line: "look")
        let filed = try letter("Work/Norvik GmbH", "Payslip.pdf", line: "filed")
        try h.inboxFile("Own note.pdf", "A file without details")

        #expect(try run() == (made: 3, removed: 0))
        #expect(hasThumbnail(ready) && hasThumbnail(needsLook) && hasThumbnail(filed))
        #expect(try h.folder.thumbnailIDs().count == 3)
        #expect(try run() == (made: 0, removed: 0))
    }

    @Test func skipsLettersNotDownloaded() throws {
        let id = try letter("Apartment", "Bill.pdf", line: "bill")
        let apartment = h.folder.root.appending(path: "Apartment", directoryHint: .isDirectory)
        try FileManager.default.moveItem(at: apartment.appending(path: "Bill.pdf"), to: apartment.appending(path: ".Bill.pdf.icloud"))

        #expect(try run() == (made: 0, removed: 0))
        #expect(!hasThumbnail(id))
    }

    @Test func atMostFiftyPerPass() throws {
        for index in 0..<51 {
            try letter("Apartment", "Bill \(index).pdf", line: "bill \(index)")
        }
        #expect(try run().made == 50)
        #expect(try run().made == 1)
    }

    @Test func removesOnlyThumbnailsWhoseDetailsAreGone() throws {
        let kept = try letter("Apartment", "Bill.pdf", line: "kept")
        let gone = DocumentID(hex: String(repeating: "4d", count: 32))!
        try h.folder.writeThumbnail(Data("orphan".utf8), for: gone)
        let note = h.folder.thumbnailsFolder.appending(path: "notes.txt")
        try Data("not a thumbnail".utf8).write(to: note)

        #expect(try run() == (made: 1, removed: 1))
        #expect(hasThumbnail(kept))
        #expect(!hasThumbnail(gone))
        #expect(FileManager.default.fileExists(atPath: note.path(percentEncoded: false)))
    }

    @Test func keepsThumbnailsWhenNoDetailsAreFoundOrOnlyPlaceholders() throws {
        let first = DocumentID(hex: String(repeating: "5e", count: 32))!
        let second = DocumentID(hex: String(repeating: "6f", count: 32))!
        try h.folder.writeThumbnail(Data("one".utf8), for: first)
        try h.folder.writeThumbnail(Data("two".utf8), for: second)
        #expect(try run() == (made: 0, removed: 0))
        #expect(hasThumbnail(first) && hasThumbnail(second))

        let details = h.folder.detailsURL(for: first)
        try Data().write(to: details.deletingLastPathComponent().appending(path: ".\(details.lastPathComponent).icloud"))
        #expect(try run() == (made: 0, removed: 1))
        #expect(hasThumbnail(first) && !hasThumbnail(second))
    }

    @Test func neverTouchesAnythingOutsideThumbs() throws {
        try letter("Inbox", "Ready.pdf", state: .ready, line: "ready")
        try letter("Work", "Contract.pdf", line: "contract")
        try h.inboxFile("Broken.pdf", "Not really a PDF")
        let before = try snapshot()
        #expect(before.keys.contains("Inbox/Ready.pdf") && before.keys.contains("Inbox/Broken.pdf"))

        _ = try run()
        #expect(try snapshot() == before)
    }

    @Test func aPDFWithoutAPictureIsNotTriedAgain() throws {
        let url = try h.inboxFile("Broken.pdf", "Not really a PDF")
        let id = try DocumentID.of(fileAt: url)
        try store.write(DocumentDetails(
            id: id, state: .needsLook, folder: "Inbox", fileName: "Broken.pdf", fileSize: 16, originalFileName: "Broken.pdf",
            addedAt: Harness.today
        ))
        var unrenderable = Set<DocumentID>()
        #expect(try ThumbnailUpkeep(folder: h.folder).run(unrenderable: &unrenderable) == (made: 0, removed: 0))
        #expect(unrenderable == [id])
    }
}
