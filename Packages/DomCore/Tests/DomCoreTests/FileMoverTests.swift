import DomCore
import Foundation
import Testing

struct FileMoverTests {
    @Test func movesToFreeName() throws {
        let temp = try TempFolder()
        let source = try temp.file("Scan.pdf")
        let result = try FileMover.move(source, to: temp.url.appending(path: "2026-10-28 · Lichtwerke · Bill.pdf"))
        #expect(result.lastPathComponent == "2026-10-28 · Lichtwerke · Bill.pdf")
        #expect(try temp.names() == ["2026-10-28 · Lichtwerke · Bill.pdf"])
    }

    @Test func neverReplaces() throws {
        let temp = try TempFolder()
        try temp.file("Bill.pdf", "first")
        try temp.file("Bill (2).pdf", "second")
        let source = try temp.file("Scan.pdf", "third")
        let result = try FileMover.move(source, to: temp.url.appending(path: "Bill.pdf"))
        #expect(result.lastPathComponent == "Bill (3).pdf")
        #expect(try String(contentsOf: temp.url.appending(path: "Bill.pdf"), encoding: .utf8) == "first")
        #expect(try String(contentsOf: temp.url.appending(path: "Bill (2).pdf"), encoding: .utf8) == "second")
        #expect(try String(contentsOf: result, encoding: .utf8) == "third")
    }

    @Test func anICloudPlaceholderCountsAsTaken() throws {
        let temp = try TempFolder()
        try temp.file(".Bill.pdf.icloud", "placeholder")
        let source = try temp.file("Scan.pdf", "scan")
        let result = try FileMover.move(source, to: temp.url.appending(path: "Bill.pdf"))
        #expect(result.lastPathComponent == "Bill (2).pdf")
        #expect(try temp.names() == [".Bill.pdf.icloud", "Bill (2).pdf"])
    }

    @Test func sameNameIsNoOp() throws {
        let temp = try TempFolder()
        let source = try temp.file("Bill.pdf")
        let result = try FileMover.move(source, to: temp.url.appending(path: "Bill.pdf"))
        #expect(result.lastPathComponent == "Bill.pdf")
        #expect(try temp.names() == ["Bill.pdf"])
    }

    @Test func neverATwoOfItself() throws {
        let temp = try TempFolder()
        let source = try temp.file("bill.pdf")
        let result = try FileMover.move(source, to: temp.url.appending(path: "Bill.pdf"))
        #expect(result.lastPathComponent == "Bill.pdf")
        #expect(try temp.names() == ["Bill.pdf"])
    }

    @Test func movesIntoAnotherFolder() throws {
        let temp = try TempFolder()
        let originals = temp.url.appending(path: "originals")
        try FileManager.default.createDirectory(at: originals, withIntermediateDirectories: true)
        let source = try temp.file("Scan.heic")
        try FileMover.move(source, to: originals.appending(path: "abc.heic"))
        #expect(try temp.names(in: originals) == ["abc.heic"])
    }
}
