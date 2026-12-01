@testable import DomCore
import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import Testing
import UniformTypeIdentifiers

struct ImageToPDFTests {
    func makeJPEG(width: Int, height: Int, orientation: Int = 1, at url: URL) throws {
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = try #require(context.makeImage())
        let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, [kCGImagePropertyOrientation: orientation] as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
    }

    @Test func onePagePerImage() throws {
        let temp = try TempFolder()
        let first = temp.url.appending(path: "page1.jpg")
        let second = temp.url.appending(path: "page2.jpg")
        try makeJPEG(width: 600, height: 800, at: first)
        try makeJPEG(width: 600, height: 800, at: second)
        let output = temp.url.appending(path: "out.pdf")
        try ImageToPDF.makePDF(from: [first, second], to: output)
        let pdf = try #require(PDFDocument(url: output))
        #expect(pdf.pageCount == 2)
        let bounds = try #require(pdf.page(at: 0)).bounds(for: .mediaBox)
        #expect(abs(bounds.height - 842) < 0.5)
    }

    @Test func orientationIsApplied() throws {
        let temp = try TempFolder()
        let photo = temp.url.appending(path: "rotated.jpg")
        try makeJPEG(width: 800, height: 400, orientation: 6, at: photo)
        let image = try ImageToPDF.downsampledImage(at: photo)
        #expect(image.width == 400)
        #expect(image.height == 800)

        let output = temp.url.appending(path: "out.pdf")
        try ImageToPDF.makePDF(from: [photo], to: output)
        let bounds = try #require(PDFDocument(url: output)?.page(at: 0)).bounds(for: .mediaBox)
        #expect(bounds.height > bounds.width)
    }

    @Test func largeImageIsDownsampled() throws {
        let temp = try TempFolder()
        let photo = temp.url.appending(path: "large.jpg")
        try makeJPEG(width: 6000, height: 4000, at: photo)
        let image = try ImageToPDF.downsampledImage(at: photo)
        #expect(max(image.width, image.height) == ImageToPDF.maxPixelSize)
    }

    @Test func photo48MegapixelsIsDownsampled() throws {
        let temp = try TempFolder()
        let photo = temp.url.appending(path: "48mp.jpg")
        try makeJPEG(width: 8064, height: 6048, at: photo)
        let output = temp.url.appending(path: "out.pdf")
        try ImageToPDF.makePDF(from: [photo], to: output)
        #expect(try #require(PDFDocument(url: output)).pageCount == 1)
        #expect(try ImageToPDF.downsampledImage(at: photo).width == ImageToPDF.maxPixelSize)
    }

    @Test func scannerPagesBecomeOnePDF() throws {
        let temp = try TempFolder()
        let photo = temp.url.appending(path: "page.jpg")
        try makeJPEG(width: 1200, height: 1600, at: photo)
        let page = try ImageToPDF.downsampledImage(at: photo)
        let output = temp.url.appending(path: "scan.pdf")
        try ImageToPDF.makePDF(pageCount: 3, quality: 0.75, to: output) { _ in page }
        #expect(try #require(PDFDocument(url: output)).pageCount == 3)
    }

    @Test func notAnImageThrows() throws {
        let temp = try TempFolder()
        let file = try temp.file("letter.jpg", "not an image")
        #expect(throws: ImageToPDFError.unreadableImage) { try ImageToPDF.downsampledImage(at: file) }
    }
}
