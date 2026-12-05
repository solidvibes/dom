import CoreGraphics
import Foundation
import os
import PDFKit
import Vision

public struct ReadText: Equatable, Sendable {
    /// The text for the model and every search: per page the own text, or Vision's reading where the page has none or
    /// its own text is broken.
    public var text: String
    public var pageCount: Int
    public var usedOCR: Bool
    /// The same read's other reading; `nil` for a text read before (a saved one).
    public var second: SecondReading?

    public init(text: String, pageCount: Int, usedOCR: Bool, second: SecondReading? = nil) {
        self.text = text
        self.pageCount = pageCount
        self.usedOCR = usedOCR
        self.second = second
    }
}

public enum TextReadingError: Error, Equatable {
    case unreadable
    case locked
}

/// The text of a PDF, read two ways in one pass. A page with its own text is also read by Apple's text recognition
/// (German and English); the own text is the text unless it is broken, and the other reading goes to `second`. A page
/// without its own text is recognised once; runner-up readings of its lines holding a digit go to `second`.
public struct TextReader: Sendable {
    public static let maxPages = 30
    static let minCharactersPerPage = 30
    static let renderDPI = 300.0
    static let maxRenderPixels = 3500.0
    /// Below this share of its words (3+ letters) found in Vision's reading, a page's own text is broken.
    static let minSharedWords = 0.5
    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "DomCore", category: "text")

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
        let clock = ContinuousClock()
        let start = clock.now
        var pages: [String] = []
        var visionPages: [String] = []
        var runnerUps: [String] = []
        var recognised = 0
        for index in 0..<min(document.pageCount, limit) {
            guard let page = document.page(at: index) else { continue }
            let own = page.string ?? ""
            if Self.characters(own) >= Self.minCharactersPerPage {
                let vision = try? await recognizeText(on: page).lines.joined(separator: "\n")
                try Task.checkCancellation()
                if let vision, Self.isBroken(own, vision: vision) {
                    pages.append(vision)
                    visionPages.append(own)
                    recognised += 1
                } else {
                    pages.append(own)
                    if let vision { visionPages.append(vision) }
                }
            } else {
                let read = try await recognizeText(on: page)
                pages.append(read.lines.joined(separator: "\n"))
                runnerUps += read.runnerUps
                recognised += 1
            }
        }
        let seconds = (clock.now - start) / .seconds(1)
        Self.log.info("read \(pages.count, privacy: .public) pages, \(recognised, privacy: .public) from recognition, in \(seconds, format: .fixed(precision: 1), privacy: .public) s")
        return ReadText(
            text: pages.joined(separator: "\n\n"), pageCount: document.pageCount, usedOCR: recognised > 0,
            second: SecondReading(vision: visionPages.joined(separator: "\n\n"), runnerUps: runnerUps)
        )
    }

    static func characters(_ text: String) -> Int {
        text.filter { !$0.isWhitespace }.count
    }

    /// Fewer than half the own text's words (3+ letters, case and accents folded) are in Vision's reading, while
    /// Vision read enough: a font without a proper Unicode map. A page whose own text has no such words is not broken.
    static func isBroken(_ own: String, vision: String) -> Bool {
        guard characters(vision) >= minCharactersPerPage else { return false }
        let ownWords = words(own)
        guard !ownWords.isEmpty else { return false }
        let visionWords = Set(words(vision))
        return Double(ownWords.filter(visionWords.contains).count) < minSharedWords * Double(ownWords.count)
    }

    private static func words(_ text: String) -> [String] {
        LetterDates.folded(text).split { !$0.isLetter }.filter { $0.count >= 3 }.map(String.init)
    }

    /// Each line's best reading, and for a line holding a digit its other readings.
    private func recognizeText(on page: PDFPage) async throws -> (lines: [String], runnerUps: [String]) {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = [Locale.Language(identifier: "de-DE"), Locale.Language(identifier: "en-US")]
        let observations = try await request.perform(on: try render(page))
        var lines: [String] = []
        var runnerUps: [String] = []
        for observation in observations {
            let candidates = observation.topCandidates(3).map(\.string)
            guard let best = candidates.first else { continue }
            lines.append(best)
            if best.contains(where: \.isNumber) {
                runnerUps += candidates.dropFirst().filter { $0 != best }
            }
        }
        return (lines, runnerUps)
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
