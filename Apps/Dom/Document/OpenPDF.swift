import DomCore
import SwiftUI
#if os(iOS)
import QuickLook
#else
import AppKit
#endif

/// Shows a letter or file through a read-only copy (`ReadOnlyCopy`), never the original: Quick Look without Markup
/// on the iPhone, the default app on the Mac (Preview shows it as locked). The original's URL is never handed out.
@MainActor
enum OpenPDF {
    /// "Couldn't open the letter. Check that there's space on this iPhone."
    static let failure = "Couldn't open the letter. Check that there's space on this \(device)."

    static var device: String {
        #if os(macOS)
        "Mac"
        #else
        "iPhone"
        #endif
    }

    /// A letter Dom read. False when the copy couldn't be made.
    static func open(_ original: URL, id: DocumentID) async -> Bool {
        await show { try ReadOnlyCopy().make(of: original, id: id) }
    }

    /// One of your own files in the Dom folder.
    static func open(_ original: URL) async -> Bool {
        await show { try ReadOnlyCopy().make(of: original) }
    }

    private static func show(_ makeCopy: @escaping @Sendable () throws -> URL) async -> Bool {
        guard let copy = try? await Task.detached(priority: .userInitiated, operation: makeCopy).value else { return false }
        #if os(macOS)
        return NSWorkspace.shared.open(copy)
        #else
        return ReadOnlyPreview.present(copy)
        #endif
    }
}

#if os(iOS)
/// Apple's Quick Look over the copy, full screen, with editing turned off (no Markup). Its share button stays:
/// sending the copy anywhere is the owner's own tap.
private final class ReadOnlyPreview: NSObject, QLPreviewControllerDataSource, QLPreviewControllerDelegate {
    /// Quick Look holds its data source weakly; the one on screen is kept here until it is dismissed.
    @MainActor private static var current: ReadOnlyPreview?
    private let url: URL

    private init(url: URL) {
        self.url = url
    }

    @MainActor
    static func present(_ url: URL) -> Bool {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        guard var top = scene?.keyWindow?.rootViewController else { return false }
        while let presented = top.presentedViewController { top = presented }
        let preview = ReadOnlyPreview(url: url)
        let controller = QLPreviewController()
        controller.dataSource = preview
        controller.delegate = preview
        current = preview
        top.present(controller, animated: true)
        return true
    }

    func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }

    func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> any QLPreviewItem {
        url as NSURL
    }

    func previewController(_ controller: QLPreviewController, editingModeFor previewItem: any QLPreviewItem) -> QLPreviewItemEditingMode {
        .disabled
    }

    func previewControllerDidDismiss(_ controller: QLPreviewController) {
        MainActor.assumeIsolated { Self.current = nil }
    }
}
#endif
