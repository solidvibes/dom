import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum ImageToPDFError: Error, Equatable {
    case unreadableImage
    case cannotCreatePDF
}

/// One or more photos → one PDF, one page per photo: orientation applied, long side at most 2500 px, JPEG 0.8.
public enum ImageToPDF {
    public static let maxPixelSize = 2500
    static let jpegQuality = 0.8
    /// Pages are sized like A4: the long side is 842 points.
    static let pageLongSide = 842.0

    public static func makePDF(from images: [URL], to output: URL) throws {
        guard let context = CGContext(output as CFURL, mediaBox: nil, nil) else { throw ImageToPDFError.cannotCreatePDF }
        for imageURL in images {
            try autoreleasepool {
                addPage(try jpegImage(try downsampledImage(at: imageURL), quality: jpegQuality), to: context)
            }
        }
        context.closePDF()
    }

    /// Pages already upright, such as the scanner's: each becomes one JPEG page. Made one at a time, so only one is in memory.
    public static func makePDF(pageCount: Int, quality: Double, to output: URL, page: (Int) -> CGImage?) throws {
        guard let context = CGContext(output as CFURL, mediaBox: nil, nil) else { throw ImageToPDFError.cannotCreatePDF }
        for index in 0..<pageCount {
            try autoreleasepool {
                guard let image = page(index) else { throw ImageToPDFError.unreadableImage }
                addPage(try jpegImage(image, quality: quality), to: context)
            }
        }
        context.closePDF()
    }

    private static func addPage(_ image: CGImage, to context: CGContext) {
        let width = Double(image.width)
        let height = Double(image.height)
        let scale = pageLongSide / max(width, height)
        var box = CGRect(x: 0, y: 0, width: width * scale, height: height * scale)
        context.beginPage(mediaBox: &box)
        context.draw(image, in: box)
        context.endPage()
    }

    static func downsampledImage(at url: URL) throws -> CGImage {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { throw ImageToPDFError.unreadableImage }
        return image
    }

    /// Re-encoded as JPEG so the PDF carries the compressed bytes instead of raw pixels.
    private static func jpegImage(_ image: CGImage, quality: Double) throws -> CGImage {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw ImageToPDFError.cannotCreatePDF }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(destination),
              let provider = CGDataProvider(data: data),
              let jpeg = CGImage(jpegDataProviderSource: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { throw ImageToPDFError.cannotCreatePDF }
        return jpeg
    }
}
