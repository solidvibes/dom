import CoreGraphics
import CoreText
@testable import DomCore
import Foundation
import Testing

struct TextReaderLayoutTests {
    func pdf(_ pages: [String?]) throws -> (URL, TempFolder) {
        let temp = try TempFolder()
        let url = temp.url.appending(path: "Letter.pdf")
        var box = CGRect(x: 0, y: 0, width: 400, height: 300)
        let context = try #require(CGContext(url as CFURL, mediaBox: &box, nil))
        for text in pages {
            context.beginPDFPage(nil)
            if let text {
                let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: CTFontCreateWithName("Helvetica" as CFString, 12, nil)]))
                context.textPosition = CGPoint(x: 20, y: 150)
                CTLineDraw(line, context)
            }
            context.endPDFPage()
        }
        context.closePDF()
        return (url, temp)
    }

    let long = "Kestrel Versicherung, Versicherungsschein 40 112 993, Beitrag 612 Euro"

    @Test func pagesWithTheirOwnTextNeedNoRecognition() throws {
        let (url, temp) = try pdf([long, long])
        let layout = try TextReader().layout(pdfAt: url)
        withExtendedLifetime(temp) {}
        #expect(layout.pageCount == 2 && !layout.needsOCR)
    }

    @Test func aPageWithoutTextNeedsRecognition() throws {
        let (url, temp) = try pdf([long, nil])
        let layout = try TextReader().layout(pdfAt: url)
        withExtendedLifetime(temp) {}
        #expect(layout.pageCount == 2 && layout.needsOCR)
    }

    @Test func aPageWithItsOwnTextIsAlsoReadByVision() async throws {
        let (url, temp) = try pdf([long])
        let read = try await TextReader().read(pdfAt: url)
        withExtendedLifetime(temp) {}
        #expect(read.text.contains("Kestrel Versicherung"))
        #expect(!read.usedOCR)
        #expect(read.second?.vision.contains("Kestrel") == true)
        #expect(read.second?.runnerUps == [])
    }

    @Test func aScanPageKeepsRunnerUpsOnlyForLinesWithADigit() async throws {
        let (url, temp) = try pdf([nil])
        let words = try await TextReader().read(pdfAt: url)
        #expect(words.usedOCR)
        #expect(words.second == SecondReading())

        let image = try TextReaderImage.page(["Kestrel Versicherung Musterstadt", "IBAN DE89 3704 0044 0532 0130 00"])
        let scan = temp.url.appending(path: "Scan.pdf")
        var box = CGRect(x: 0, y: 0, width: 595, height: 842)
        let context = try #require(CGContext(scan as CFURL, mediaBox: &box, nil))
        context.beginPDFPage(nil)
        context.draw(image, in: box)
        context.endPDFPage()
        context.closePDF()
        let read = try await TextReader().read(pdfAt: scan)
        withExtendedLifetime(temp) {}
        #expect(read.usedOCR)
        #expect(read.text.contains("Kestrel"))
        #expect(read.second?.vision == "")
        #expect(read.second?.runnerUps.allSatisfy { $0.contains(where: \.isNumber) } == true)
        #expect(read.second?.runnerUps.contains { $0.contains("Kestrel") } == false)
    }

    @Test func ownTextSharingFewWordsWithVisionIsBroken() {
        let vision = "Stadtwerke Musterstadt GmbH Rechnung Nr. 4711"
        #expect(TextReader.isBroken("abcdbefghf ijkbfgkbcdb lmno pfqrsjst", vision: vision))
        #expect(!TextReader.isBroken("Stadtwerke Musterstadt GmbH, Rechnung 4711", vision: vision))
        #expect(!TextReader.isBroken("Stadtwerke  Musterstadt  Gmbh  Rechnung  Nr.4711  Seite", vision: vision), "Spacing and case don't count")
        #expect(!TextReader.isBroken("4711 4712 4713 4714 4715 4716 4717 4718", vision: vision), "No words to compare")
        #expect(!TextReader.isBroken("abcdbefghf ijkbfgkbcdb lmno pfqrsjst", vision: "GmbH"), "Vision read too little to tell")
    }

    @Test func aFileThatIsNotAPDFIsUnreadable() throws {
        let temp = try TempFolder()
        let url = try temp.file("Letter.pdf", "not a pdf")
        #expect(throws: TextReadingError.unreadable) { try TextReader().layout(pdfAt: url) }
    }
}

enum TextReaderImage {
    /// A white A4 page with the lines drawn as pixels, like a scan.
    static func page(_ lines: [String]) throws -> CGImage {
        let scale: CGFloat = 3
        let context = try #require(CGContext(
            data: nil, width: Int(595 * scale), height: Int(842 * scale), bitsPerComponent: 8,
            bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: context.width, height: context.height))
        let font = CTFontCreateWithName("Helvetica" as CFString, 20 * scale, nil)
        for (index, text) in lines.enumerated() {
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font]))
            context.textPosition = CGPoint(x: 50 * scale, y: (750 - CGFloat(index) * 40) * scale)
            CTLineDraw(line, context)
        }
        return try #require(context.makeImage())
    }
}
