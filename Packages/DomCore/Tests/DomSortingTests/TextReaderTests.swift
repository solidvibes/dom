import CoreGraphics
import CoreText
import DomCore
import Foundation
import PDFKit
import Testing

struct TextReaderTests {
    static let germanLetter = [
        "Stadtwerke Musterstadt GmbH",
        "Rechnung Nr. 4711 vom 28.10.2026",
        "Sehr geehrte Damen und Herren,",
        "bitte zahlen Sie den Betrag bis zum 15.11.2026.",
    ]
    static let englishLetter = [
        "Example Insurance Ltd",
        "Your policy renewal notice",
        "Please review the attached terms",
        "before the end of November.",
    ]

    enum Page {
        case text([String])
        case image([String])
    }

    static let pageSize = CGSize(width: 595, height: 842)

    static func drawLines(_ lines: [String], in context: CGContext, scale: CGFloat) {
        let font = CTFontCreateWithName("Helvetica" as CFString, 20 * scale, nil)
        for (index, line) in lines.enumerated() {
            let attributed = NSAttributedString(
                string: line,
                attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font]
            )
            let ctLine = CTLineCreateWithAttributedString(attributed)
            context.textPosition = CGPoint(x: 50 * scale, y: (750 - CGFloat(index) * 40) * scale)
            CTLineDraw(ctLine, context)
        }
    }

    static func imageOfLines(_ lines: [String]) throws -> CGImage {
        let scale: CGFloat = 3
        let context = try #require(CGContext(
            data: nil, width: Int(pageSize.width * scale), height: Int(pageSize.height * scale), bitsPerComponent: 8,
            bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: context.width, height: context.height))
        drawLines(lines, in: context, scale: scale)
        return try #require(context.makeImage())
    }

    static func makePDF(_ pages: [Page], at url: URL, password: String? = nil) throws {
        var box = CGRect(origin: .zero, size: pageSize)
        let info: [CFString: String]? = password.map { [kCGPDFContextUserPassword: $0, kCGPDFContextOwnerPassword: $0] }
        let context = try #require(CGContext(url as CFURL, mediaBox: &box, info as CFDictionary?))
        for page in pages {
            context.beginPDFPage(nil)
            switch page {
            case .text(let lines): drawLines(lines, in: context, scale: 1)
            case .image(let lines): context.draw(try imageOfLines(lines), in: box)
            }
            context.endPDFPage()
        }
        context.closePDF()
    }

    @Test func textLayer() async throws {
        let temp = try TempFolder()
        let url = temp.url.appending(path: "text.pdf")
        try Self.makePDF([.text(Self.germanLetter)], at: url)
        let result = try await TextReader().read(pdfAt: url)
        #expect(result.pageCount == 1)
        #expect(!result.usedOCR)
        #expect(result.text.contains("Rechnung Nr. 4711"))
    }

    @Test func imageOnlyIsRecognized() async throws {
        let temp = try TempFolder()
        let url = temp.url.appending(path: "scan.pdf")
        try Self.makePDF([.image(Self.germanLetter)], at: url)
        let result = try await TextReader().read(pdfAt: url)
        #expect(result.usedOCR)
        #expect(result.text.contains("Stadtwerke Musterstadt"))
        #expect(result.text.contains("Rechnung"))
    }

    @Test func mixedPages() async throws {
        let temp = try TempFolder()
        let url = temp.url.appending(path: "mixed.pdf")
        try Self.makePDF([.text(Self.germanLetter), .image(Self.englishLetter)], at: url)
        let result = try await TextReader().read(pdfAt: url)
        #expect(result.pageCount == 2)
        #expect(result.usedOCR)
        #expect(result.text.contains("Rechnung Nr. 4711"))
        #expect(result.text.contains("policy renewal"))
    }

    @Test func brokenOwnTextGivesWayToVision() async throws {
        let temp = try TempFolder()
        let url = temp.url.appending(path: "broken.pdf")
        try BrokenTextPDF.make(Self.germanLetter).write(to: url)
        let own = try #require(PDFDocument(url: url)?.page(at: 0)?.string)
        #expect(own.filter { !$0.isWhitespace }.count >= 30, "The page has its own text")
        #expect(!own.contains("Stadtwerke"), "Its own text is nonsense")

        let result = try await TextReader().read(pdfAt: url)
        #expect(result.usedOCR)
        #expect(result.text.contains("Stadtwerke Musterstadt"))
        #expect(result.text.contains("Rechnung"))
        #expect(result.second?.vision == own, "The broken own text is kept as the second reading")
    }

    @Test func aGoodOwnTextStaysTheText() async throws {
        let temp = try TempFolder()
        let url = temp.url.appending(path: "text.pdf")
        try Self.makePDF([.text(Self.germanLetter)], at: url)
        let result = try await TextReader().read(pdfAt: url)
        let own = try #require(PDFDocument(url: url)?.page(at: 0)?.string)
        #expect(result.text == own)
        #expect(result.second?.vision.contains("Stadtwerke Musterstadt") == true)
        #expect(result.second?.runnerUps == [])
    }

    @Test func aScanKeepsRunnerUpsOnlyForLinesWithADigit() async throws {
        let temp = try TempFolder()
        let url = temp.url.appending(path: "scan.pdf")
        try Self.makePDF([.image(["Kestrel Versicherung Musterstadt", "IBAN DE89 3704 0044 0532 0130 00"])], at: url)
        let result = try await TextReader().read(pdfAt: url)
        #expect(result.usedOCR)
        #expect(result.text.contains("Kestrel"))
        #expect(result.second?.vision == "")
        #expect(result.second?.runnerUps.allSatisfy { $0.contains(where: \.isNumber) } == true)
        #expect(result.second?.runnerUps.contains { $0.contains("Kestrel") } == false)
    }

    @Test func lockedAndBroken() async throws {
        let temp = try TempFolder()
        let locked = temp.url.appending(path: "locked.pdf")
        try Self.makePDF([.text(Self.englishLetter)], at: locked, password: "made-up")
        await #expect(throws: TextReadingError.locked) { try await TextReader().read(pdfAt: locked) }
        let broken = try temp.file("broken.pdf", "%PDF-1.7 not really")
        await #expect(throws: TextReadingError.unreadable) { try await TextReader().read(pdfAt: broken) }
    }
}
