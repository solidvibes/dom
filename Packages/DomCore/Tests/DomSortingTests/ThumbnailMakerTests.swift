import DomCore
import DomSorting
import Foundation
import ImageIO
import Testing

struct ThumbnailMakerTests {
    static func size(of data: Data) throws -> CGSize {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        return CGSize(width: image.width, height: image.height)
    }

    @Test func firstPageAsJPEG240WideAndTheOriginalIsUnchanged() throws {
        let temp = try TempFolder()
        let pdf = temp.url.appending(path: "Letter.pdf")
        try TextReaderTests.makePDF([.text(TextReaderTests.englishLetter), .text(TextReaderTests.germanLetter)], at: pdf)
        let bytes = try Data(contentsOf: pdf)
        let id = try DocumentID.of(fileAt: pdf)

        let data = try #require(ThumbnailMaker.jpeg(ofPDFAt: pdf))
        #expect(try Self.size(of: data) == CGSize(width: 240, height: 340))
        #expect(data.count < 40_000)
        #expect(try Data(contentsOf: pdf) == bytes)
        #expect(try DocumentID.of(fileAt: pdf) == id)
    }

    @Test func lockedOrBrokenPDFGivesNoThumbnail() throws {
        let temp = try TempFolder()
        let folder = DomFolder(root: temp.url)
        let locked = temp.url.appending(path: "Locked.pdf")
        try TextReaderTests.makePDF([.text(TextReaderTests.englishLetter)], at: locked, password: "made-up")
        let broken = try temp.file("Broken.pdf", "Not really a PDF")

        #expect(ThumbnailMaker.jpeg(ofPDFAt: broken) == nil)
        #expect(try !ThumbnailMaker.makeIfMissing(for: try DocumentID.of(fileAt: locked), fromPDFAt: locked, in: folder))
        #expect(try folder.thumbnailIDs().isEmpty)
    }

    @Test func secondRunWritesNothing() throws {
        let temp = try TempFolder()
        let folder = DomFolder(root: temp.url)
        let pdf = temp.url.appending(path: "Letter.pdf")
        try TextReaderTests.makePDF([.text(TextReaderTests.englishLetter)], at: pdf)
        let id = try DocumentID.of(fileAt: pdf)

        #expect(try ThumbnailMaker.makeIfMissing(for: id, fromPDFAt: pdf, in: folder))
        let written = try FileManager.default.attributesOfItem(atPath: folder.thumbnailURL(for: id).path(percentEncoded: false))
        #expect(try !ThumbnailMaker.makeIfMissing(for: id, fromPDFAt: pdf, in: folder))
        let after = try FileManager.default.attributesOfItem(atPath: folder.thumbnailURL(for: id).path(percentEncoded: false))
        #expect(written[.modificationDate] as? Date == after[.modificationDate] as? Date)
    }
}
