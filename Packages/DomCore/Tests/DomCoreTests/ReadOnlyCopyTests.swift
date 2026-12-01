import DomCore
import Foundation
import Testing

struct ReadOnlyCopyTests {
    let id = DocumentID(hex: String(repeating: "ab", count: 32))!

    private func state(of url: URL) throws -> (Data, DocumentID, Date?, Int?) {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path(percentEncoded: false))
        return (
            try Data(contentsOf: url), try DocumentID.of(fileAt: url), attributes[.modificationDate] as? Date,
            attributes[.posixPermissions] as? Int
        )
    }

    @Test func copyIsReadOnlyAndOriginalUnchanged() throws {
        let dom = try TempFolder()
        let temp = try TempFolder()
        let original = try dom.file("2026-10-28 · Lichtwerke · Electricity bill.pdf", "Made-up letter, page 1")
        let before = try state(of: original)

        let copy = try ReadOnlyCopy(temporaryDirectory: temp.url).make(of: original, id: id)

        #expect(copy.path(percentEncoded: false).hasPrefix(temp.url.appending(path: "Dom Open").path(percentEncoded: false)))
        #expect(copy.lastPathComponent == original.lastPathComponent)
        let permissions = try FileManager.default.attributesOfItem(atPath: copy.path(percentEncoded: false))[.posixPermissions] as? Int
        #expect(permissions == 0o444)
        #expect(try Data(contentsOf: copy) == before.0)
        let after = try state(of: original)
        #expect(after.0 == before.0)
        #expect(after.1 == before.1)
        #expect(after.2 == before.2)
        #expect(after.3 == before.3)
    }

    @Test func openingTheSameLetterTwiceWorks() throws {
        let dom = try TempFolder()
        let temp = try TempFolder()
        let original = try dom.file("Letter.pdf", "first")
        let copies = ReadOnlyCopy(temporaryDirectory: temp.url)
        let first = try copies.make(of: original, id: id)
        try Data("second".utf8).write(to: original)
        let second = try copies.make(of: original, id: id)
        #expect(first == second)
        #expect(try String(contentsOf: second, encoding: .utf8) == "second")
    }

    @Test func ownFilesAreKeptApartByPlace() throws {
        let dom = try TempFolder()
        let temp = try TempFolder()
        let work = dom.url.appending(path: "Work", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        let one = try dom.file("Lease.pdf", "one")
        let two = try dom.file("Lease.pdf", "two", in: work)
        let copies = ReadOnlyCopy(temporaryDirectory: temp.url)
        let first = try copies.make(of: one)
        let second = try copies.make(of: two)
        #expect(first != second)
        #expect(try String(contentsOf: first, encoding: .utf8) == "one")
        #expect(try String(contentsOf: second, encoding: .utf8) == "two")
    }

    @Test func clearRemovesOnlyDomOpen() throws {
        let dom = try TempFolder()
        let temp = try TempFolder()
        let original = try dom.file("Letter.pdf")
        let neighbour = try temp.file("Someone else's file.txt")
        let copies = ReadOnlyCopy(temporaryDirectory: temp.url)
        _ = try copies.make(of: original, id: id)

        copies.clear()

        #expect(try temp.names() == [neighbour.lastPathComponent])
        #expect(FileManager.default.fileExists(atPath: original.path(percentEncoded: false)))
        copies.clear()
    }
}
