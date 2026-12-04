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

    @Test func aFileThatIsNotAPDFIsUnreadable() throws {
        let temp = try TempFolder()
        let url = try temp.file("Letter.pdf", "not a pdf")
        #expect(throws: TextReadingError.unreadable) { try TextReader().layout(pdfAt: url) }
    }
}
