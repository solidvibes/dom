import DomCore
import Foundation
import Testing

struct DocumentIDTests {
    @Test func knownHash() throws {
        let temp = try TempFolder()
        let file = try temp.file("a.txt", "abc")
        let id = try DocumentID.of(fileAt: file)
        #expect(id.hex == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        #expect(id.short == "ba7816bf")
        #expect("\(id)" == "ba7816bf")
    }

    @Test func stableAcrossRenameAndTag() throws {
        let temp = try TempFolder()
        let file = try temp.file("Scan.pdf", "Made-up letter from Stadtwerke Musterstadt")
        let before = try DocumentID.of(fileAt: file)
        let renamed = temp.url.appending(path: "2026-10-28 · Stadtwerke · Bill.pdf")
        try FileManager.default.moveItem(at: file, to: renamed)
        try (renamed as NSURL).setResourceValue(["Apartment"], forKey: .tagNamesKey)
        #expect(try DocumentID.of(fileAt: renamed) == before)
    }

    @Test func rejectsBadHex() {
        #expect(DocumentID(hex: "abc") == nil)
        #expect(DocumentID(hex: String(repeating: "A", count: 64)) == nil)
        #expect(DocumentID(hex: String(repeating: "g", count: 64)) == nil)
        #expect(DocumentID(hex: String(repeating: "a", count: 64)) != nil)
    }
}
