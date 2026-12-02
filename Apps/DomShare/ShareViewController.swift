import SwiftUI

#if os(iOS)
import UIKit

/// Share → Dom: saves the shared PDFs and photos into Dom › Inbox.
final class ShareViewController: UIViewController {
    private let model = ShareModel()

    override func viewDidLoad() {
        super.viewDidLoad()
        let host = UIHostingController(rootView: ShareView(model: model) { [weak self] in self?.close() }.tint(DomTheme.ink))
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)

        let providers = (extensionContext?.inputItems as? [NSExtensionItem] ?? []).flatMap { $0.attachments ?? [] }
        Task { await model.save(providers) }
    }

    private func close() {
        extensionContext?.completeRequest(returningItems: nil)
    }
}
#else
import AppKit

/// Share → Dom on the Mac: hands the shared PDFs and photos to Dom, which copies them into Inbox.
final class ShareViewController: NSViewController {
    private let model = ShareModel()

    override func loadView() {
        view = NSHostingView(rootView: ShareView(model: model) { [weak self] in self?.close() }.tint(DomTheme.ink))
        preferredContentSize = NSSize(width: 360, height: 280)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        let providers = (extensionContext?.inputItems as? [NSExtensionItem] ?? []).flatMap { $0.attachments ?? [] }
        Task { await model.save(providers) }
    }

    private func close() {
        extensionContext?.completeRequest(returningItems: nil)
    }
}

/// The Dom app this extension came in. It is usually running (it reads in the menu bar); if not, it starts hidden
/// to take the shared files.
enum ContainingApp {
    static func wake() {
        let app = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        // The extension's own ID is the app's plus ".share"; the sandbox doesn't let it read the app's Info.plist.
        guard let id = Bundle.main.bundleIdentifier?.replacing(/\.share$/, with: "") else { return }
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: id)
        guard !running.contains(where: { $0.bundleURL?.standardizedFileURL == app.standardizedFileURL }) else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        configuration.hides = true
        configuration.addsToRecentItems = false
        NSWorkspace.shared.openApplication(at: app, configuration: configuration)
    }
}
#endif
