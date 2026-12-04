import CoreGraphics
import Foundation
import PDFKit
import Vision

public struct ReadText: Equatable, Sendable {
    public var text: String
    public var pageCount: Int
    public var usedOCR: Bool

    public init(text: String, pageCount: Int, usedOCR: Bool) {
        self.text = text
        self.pageCount = pageCount
        self.usedOCR = usedOCR
    }
}

public enum TextReadingError: Error, Equatable {
    case unreadable
    case locked
}

/// The text of a PDF: each page's own text, or Apple's text recognition (German and English) for a page without one.
public struct TextReader: Sendable {
    public static let maxPages = 30
    static let minCharactersPerPage = 30
    static let renderDPI = 300.0
    static let maxRenderPixels = 3500.0

    public init() {}

    public func read(pdfAt url: URL) async throws -> ReadText {
        guard let document = PDFDocument(url: url) else { throw TextReadingError.unreadable }
        return try await read(document, pages: Self.maxPages)
    }

    /// Only the first `pages` pages.
    public func read(pdfData data: Data, pages: Int) async throws -> ReadText {
        guard let document = PDFDocument(data: data) else { throw TextReadingError.unreadable }
        return try await read(document, pages: pages)
    }

    /// A PDF in the Dom folder, read through file coordination because iCloud may be writing it.
    public func read(coordinatedPDFAt url: URL) async throws -> ReadText {
        try await read(pdfData: Coordinated.read(url), pages: Self.maxPages)
    }

    /// The page count and whether any of the first pages has too little text of its own and needs recognition.
    /// PDFKit only: nothing is rendered.
    public func layout(pdfAt url: URL) throws -> (pageCount: Int, needsOCR: Bool) {
        guard let document = PDFDocument(url: url) else { throw TextReadingError.unreadable }
        guard !document.isLocked else { throw TextReadingError.locked }
        let needsOCR = (0..<min(document.pageCount, Self.maxPages)).contains { index in
            (document.page(at: index)?.string ?? "").filter { !$0.isWhitespace }.count < Self.minCharactersPerPage
        }
        return (document.pageCount, needsOCR)
    }

    private func read(_ document: PDFDocument, pages limit: Int) async throws -> ReadText {
        guard !document.isLocked else { throw TextReadingError.locked }
        var pages: [String] = []
        var usedOCR = false
        for index in 0..<min(document.pageCount, limit) {
            guard let page = document.page(at: index) else { continue }
            let text = page.string ?? ""
            if text.filter({ !$0.isWhitespace }).count >= Self.minCharactersPerPage {
                pages.append(text)
            } else {
                pages.append(try await recognizeText(on: page))
                usedOCR = true
            }
        }
        return ReadText(text: pages.joined(separator: "\n\n"), pageCount: document.pageCount, usedOCR: usedOCR)
    }

    private func recognizeText(on page: PDFPage) async throws -> String {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = [Locale.Language(identifier: "de-DE"), Locale.Language(identifier: "en-US")]
        let observations = try await request.perform(on: try render(page))
        return observations.compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }

    private func render(_ page: PDFPage) throws -> CGImage {
        let bounds = page.bounds(for: .mediaBox)
        let rotated = page.rotation % 180 != 0
        let size = rotated ? CGSize(width: bounds.height, height: bounds.width) : bounds.size
        let scale = min(Self.renderDPI / 72, Self.maxRenderPixels / max(size.width, size.height, 1))
        guard let context = CGContext(
            data: nil, width: Int(size.width * scale), height: Int(size.height * scale), bitsPerComponent: 8,
            bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { throw TextReadingError.unreadable }
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: context.width, height: context.height))
        context.scaleBy(x: scale, y: scale)
        page.draw(with: .mediaBox, to: context)
        guard let image = context.makeImage() else { throw TextReadingError.unreadable }
        return image
    }
}
