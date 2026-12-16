#if os(macOS)
import AppKit
#else
import UIKit
#endif
import DomCore
import Foundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers

/// A small picture of a letter's first page for the apps' cards: 240 px wide, JPEG.
/// The PDF is only read; the picture goes to `.dom/thumbs/<id>.jpg` through `DomFolder.writeThumbnail`.
public enum ThumbnailMaker {
    static let width = 240
    static let quality = 0.7

    /// Page 1 as JPEG data, or nil when the PDF won't open, is locked or has no pages.
    /// Drains PDFKit's and AppKit's autoreleased page images per letter, so a 50-letter pass doesn't pile them up.
    public static func jpeg(ofPDFAt url: URL) -> Data? {
        autoreleasepool { render(url) }
    }

    private static func render(_ url: URL) -> Data? {
        guard let document = PDFDocument(url: url), !document.isLocked, let page = document.page(at: 0) else { return nil }
        let box = page.bounds(for: .mediaBox)
        let size = page.rotation % 180 == 0 ? box.size : CGSize(width: box.height, height: box.width)
        guard size.width > 0, size.height > 0 else { return nil }
        let height = max(1, Int((CGFloat(width) * size.height / size.width).rounded()))
        let picture = page.thumbnail(of: CGSize(width: width, height: height), for: .mediaBox)
        guard let image = cgImage(picture),
              let context = CGContext(
                  data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
              )
        else { return nil }
        let rect = CGRect(x: 0, y: 0, width: width, height: height)
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(rect)
        context.interpolationQuality = .high
        context.draw(image, in: rect)
        guard let flat = context.makeImage() else { return nil }

        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, flat, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }

    #if os(macOS)
    private static func cgImage(_ picture: NSImage) -> CGImage? {
        picture.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }
    #else
    private static func cgImage(_ picture: UIImage) -> CGImage? {
        picture.cgImage
    }
    #endif

    /// Writes the letter's thumbnail when it has none yet. Returns whether it wrote one.
    @discardableResult
    public static func makeIfMissing(for id: DocumentID, fromPDFAt url: URL, in folder: DomFolder) throws -> Bool {
        guard !FileManager.default.fileExists(atPath: folder.thumbnailURL(for: id).path(percentEncoded: false)),
              let data = jpeg(ofPDFAt: url)
        else { return false }
        try folder.writeThumbnail(data, for: id)
        return true
    }
}
