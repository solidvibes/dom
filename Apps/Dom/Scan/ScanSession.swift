#if os(iOS)
import DomCore
import Foundation
import Observation
import SwiftUI
import VisionKit

/// One batch of letters: scan, save into Inbox as one PDF, then "Next letter" or "Done". Nothing goes to Photos.
@MainActor
@Observable
final class ScanSession {
    enum Step: Equatable {
        case scanning, saving, saved(pages: Int), failed
    }

    nonisolated static let jpegQuality = 0.75

    /// Nil when the scanner isn't showing.
    var step: Step?
    /// Letters saved in this batch.
    private(set) var letters = 0
    /// The letter just saved: its fields show under "Letter saved" once this iPhone has read it.
    private(set) var savedID: DocumentID?

    func begin() {
        letters = 0
        savedID = nil
        step = .scanning
    }

    func nextLetter() {
        savedID = nil
        step = .scanning
    }

    func failed() {
        step = .failed
    }

    func end() {
        step = nil
    }

    /// `claim` sees the PDF before it lands in Inbox, so this iPhone claims the letter first.
    func save(_ scan: VNDocumentCameraScan, into folder: DomFolder, claim: (@Sendable (URL) -> Void)?) async {
        step = .saving
        let pages = scan.pageCount
        let name = InboxWriter.scanName(at: .now)
        let landed = await Task.detached {
            try? InboxWriter.write(named: name, into: folder, { url in
                try ImageToPDF.makePDF(pageCount: pages, quality: Self.jpegQuality, to: url) { scan.imageOfPage(at: $0).cgImage }
            }, beforeMove: { claim?($0) })
        }.value
        if let landed {
            savedID = try? DocumentID.of(fileAt: landed)
            letters += 1
            step = .saved(pages: pages)
            AccessibilityNotification.Announcement("Letter \(letters) saved").post()
        } else {
            step = .failed
            AccessibilityNotification.Announcement("This letter wasn't saved").post()
        }
    }
}
#endif
