@testable import DomCore
import Foundation
import Testing

struct InboxWriterTests {
    func domFolder(_ temp: TempFolder) throws -> DomFolder {
        let folder = DomFolder(root: temp.url.appending(path: "Dom", directoryHint: .isDirectory))
        try folder.setUp()
        return folder
    }

    @Test func copiesUnderItsName() throws {
        let temp = try TempFolder()
        let folder = try domFolder(temp)
        let shared = try temp.file("Bill.pdf", "%PDF-1.7 made-up")
        let landed = try InboxWriter.copy(shared, named: "Bill.pdf", into: folder)
        #expect(landed.lastPathComponent == "Bill.pdf")
        #expect(try temp.names(in: folder.inbox) == ["Bill.pdf"])
        #expect(FileManager.default.fileExists(atPath: shared.path(percentEncoded: false)))
    }

    @Test func droppedFolderBecomesItsFilesInPathOrderWithoutHiddenOnes() throws {
        let temp = try TempFolder()
        let old = temp.url.appending(path: "Old mail", directoryHint: .isDirectory)
        let year = old.appending(path: "2019", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: year, withIntermediateDirectories: true)
        try temp.file("Bill.pdf", "%PDF-1.7 made-up", in: old)
        try temp.file("Letter.pdf", "%PDF-1.7 made-up", in: year)
        try temp.file(".DS_Store", "hidden", in: old)
        let single = try temp.file("Single.pdf", "%PDF-1.7 made-up")
        let files = InboxWriter.files(in: [old, single]).map(\.lastPathComponent)
        #expect(files == ["Letter.pdf", "Bill.pdf", "Single.pdf"])
    }

    @Test func copyNeverReplaces() throws {
        let temp = try TempFolder()
        let folder = try domFolder(temp)
        try temp.file("Bill.pdf", "first", in: folder.inbox)
        let shared = try temp.file("Bill.pdf", "second")
        let landed = try InboxWriter.copy(shared, named: "Bill.pdf", into: folder)
        #expect(landed.lastPathComponent == "Bill (2).pdf")
        #expect(try String(contentsOf: folder.inbox.appending(path: "Bill.pdf"), encoding: .utf8) == "first")
        #expect(try String(contentsOf: landed, encoding: .utf8) == "second")
    }

    @Test func writeNeverReplaces() throws {
        let temp = try TempFolder()
        let folder = try domFolder(temp)
        let name = InboxWriter.scanName(at: .now)
        try temp.file(name, "first", in: folder.inbox)
        let landed = try InboxWriter.write(named: name, into: folder) { try Data("second".utf8).write(to: $0) }
        #expect(landed.deletingLastPathComponent().lastPathComponent == DomFolder.inboxName)
        #expect(landed.lastPathComponent.hasSuffix(" (2).pdf"))
        #expect(try String(contentsOf: folder.inbox.appending(path: name), encoding: .utf8) == "first")
        #expect(try String(contentsOf: landed, encoding: .utf8) == "second")
    }

    @Test func beforeMoveSeesTheFileBeforeItLandsInInbox() throws {
        let temp = try TempFolder()
        let folder = try domFolder(temp)
        let name = InboxWriter.scanName(at: .now)
        var seen: (text: String, inInbox: Bool)?
        let landed = try InboxWriter.write(named: name, into: folder) { try Data("made-up scan".utf8).write(to: $0) } beforeMove: { url in
            seen = (
                (try? String(contentsOf: url, encoding: .utf8)) ?? "",
                FileManager.default.fileExists(atPath: folder.inbox.appending(path: name).path(percentEncoded: false))
            )
        }
        #expect(seen?.text == "made-up scan")
        #expect(seen?.inInbox == false)
        #expect(landed.lastPathComponent == name)
    }

    @Test func scanNames() throws {
        let date = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 10, day: 31, hour: 21, minute: 14, second: 8)))
        #expect(InboxWriter.scanName(at: date) == "Scan 2026-10-31 at 21.14.08.pdf")
        #expect(InboxWriter.photosName(at: date) == "Photos 2026-10-31 at 21.14.08.pdf")
    }

    @Test func safeNames() {
        #expect(InboxWriter.safeName("../.hidden.pdf") == "-.hidden.pdf")
        #expect(InboxWriter.safeName(".hidden.pdf") == "hidden.pdf")
        #expect(InboxWriter.safeName("a/b:c.pdf") == "a-b-c.pdf")
        #expect(InboxWriter.safeName("  ") == "Shared file")
        #expect(InboxWriter.safeName("..") == "Shared file")
        #expect(InboxWriter.safeName("Bill\n\u{0}.pdf") == "Bill.pdf")
        #expect(InboxWriter.safeName("Bill\u{202E}fdp.exe") == "Billfdp.exe")
        let long = InboxWriter.safeName(String(repeating: "ä", count: 300) + ".pdf")
        #expect(long.utf8.count <= 200)
        #expect(long.hasSuffix("ä.pdf"))
    }

    @Test func acceptsPDFsAndImagesOnly() throws {
        let temp = try TempFolder()
        #expect(try InboxWriter.kind(of: temp.file("Bill.pdf", "%PDF-1.7 made-up")) == .pdf)
        let photo = temp.url.appending(path: "Letter.jpg")
        try ImageToPDFTests().makeJPEG(width: 60, height: 80, at: photo)
        #expect(try InboxWriter.kind(of: photo) == .image)
        #expect(throws: InboxWriterError.notPDFOrImage) { try InboxWriter.kind(of: temp.file("Fake.pdf", "<html>")) }
        #expect(throws: InboxWriterError.notPDFOrImage) { try InboxWriter.kind(of: temp.file("Fake.HEIC", "<html>")) }
        #expect(throws: InboxWriterError.notPDFOrImage) { try InboxWriter.kind(of: temp.url) }
        #expect(throws: InboxWriterError.notPDFOrImage) { try InboxWriter.kind(of: temp.file("Notes.txt")) }
        #expect(throws: InboxWriterError.notPDFOrImage) { try InboxWriter.kind(of: temp.file("noextension")) }
    }

    @Test func refusesOver100MB() throws {
        let temp = try TempFolder()
        let file = try temp.file("Huge.pdf", "%PDF-1.7")
        let handle = try FileHandle(forWritingTo: file)
        try handle.truncate(atOffset: UInt64(InboxWriter.maxFileSize) + 1)
        try handle.close()
        #expect(throws: InboxWriterError.tooLarge) { try InboxWriter.kind(of: file) }
    }

    @Test func addDroppedCopiesPDFsAndPhotosAndLeavesTheOriginals() throws {
        let temp = try TempFolder()
        let folder = try domFolder(temp)
        let old = temp.url.appending(path: "Old mail", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: old, withIntermediateDirectories: true)
        let bill = try temp.file("Bill.pdf", "%PDF-1.7 made-up", in: old)
        let notes = try temp.file("Notes.txt", "made-up notes", in: old)
        let single = try temp.file("Letter.pdf", "%PDF-1.7 made-up letter")

        let result = InboxWriter.addDropped([old, single], into: folder)
        #expect(result.added == 2)
        #expect(result.skipped == 1)
        #expect(try temp.names(in: folder.inbox) == ["Bill.pdf", "Letter.pdf"])
        for original in [bill, notes, single] {
            #expect(FileManager.default.fileExists(atPath: original.path(percentEncoded: false)))
        }
    }

    @Test func addDroppedShowsEachAcceptedFileBeforeItsCopyLands() throws {
        let temp = try TempFolder()
        let folder = try domFolder(temp)
        let letter = try temp.file("Letter.pdf", "%PDF-1.7 made-up letter")
        let notes = try temp.file("Notes.txt", "made-up notes")
        var seen: [(String, InboxWriter.Kind, Bool)] = []
        _ = InboxWriter.addDropped([letter, notes], into: folder) { file, kind in
            let landed = FileManager.default.fileExists(atPath: folder.inbox.appending(path: file.lastPathComponent).path(percentEncoded: false))
            seen.append((file.lastPathComponent, kind, landed))
        }
        #expect(seen.count == 1)
        #expect(seen.first?.0 == "Letter.pdf")
        #expect(seen.first?.1 == .pdf)
        #expect(seen.first?.2 == false, "Seen before it is in Inbox")
    }

    @Test func addDroppedLeavesFilesAlreadyInTheDomFolderUncounted() throws {
        let temp = try TempFolder()
        let folder = try domFolder(temp)
        let filed = try temp.file("Filed.pdf", "%PDF-1.7 made-up", in: folder.root.appending(path: "Car", directoryHint: .isDirectory))
        let waiting = try temp.file("Waiting.pdf", "%PDF-1.7 made-up", in: folder.inbox)

        let result = InboxWriter.addDropped([filed, waiting, folder.root], into: folder)
        #expect(result.added == 0)
        #expect(result.skipped == 0)
        #expect(try temp.names(in: folder.inbox) == ["Waiting.pdf"])
        #expect(try temp.names(in: folder.root.appending(path: "Car", directoryHint: .isDirectory)) == ["Filed.pdf"])
    }

    @Test func acceptableKeepsPDFsAndPhotosFromFoldersAndCountsTheRest() throws {
        let temp = try TempFolder()
        let old = temp.url.appending(path: "Old mail", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: old, withIntermediateDirectories: true)
        try temp.file("Bill.pdf", "%PDF-1.7 made-up", in: old)
        try temp.file("Notes.txt", "made-up notes", in: old)
        try temp.file(".DS_Store", "hidden", in: old)
        let fake = try temp.file("Fake.pdf", "not a pdf")
        let single = try temp.file("Letter.pdf", "%PDF-1.7 made-up letter")

        let result = InboxWriter.acceptable(in: [old, fake, single])
        #expect(result.files.map(\.lastPathComponent) == ["Bill.pdf", "Letter.pdf"])
        #expect(result.skipped == 2)
    }
}
