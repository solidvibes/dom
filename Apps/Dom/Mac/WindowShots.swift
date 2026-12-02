#if os(macOS)
import AppKit
import DomCore

/// The Mac store screenshots, drawn from Dom Test's own window (no screen recording needed): `-DomWindowShots <folder>`
/// with `-DomFolderPath` on a copy of the sample letters. Steps through the scenes, writes one PNG each, then quits.
/// The sidebar's glass draws black in such a picture; `scripts/store-assets.py` crops it off.
/// `scripts/mac-screenshots.sh` runs it.
@MainActor
enum WindowShots {
    static func runIfAsked(_ model: AppModel) async {
        guard Flavor.current.isTest, let path = UserDefaults.standard.string(forKey: "DomWindowShots") else { return }
        let output = URL(filePath: path, directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        while model.load != .loaded { try? await Task.sleep(for: .milliseconds(200)) }
        guard let window = NSApp.windows.first(where: { $0.contentViewController != nil && $0.isVisible }) else { return }
        NSApp.appearance = NSAppearance(named: UserDefaults.standard.bool(forKey: "DomWindowShotsDark") ? .darkAqua : .aqua)
        window.setContentSize(NSSize(width: 1440, height: 900))
        window.center()

        let letter = model.library?.inbox.first { $0.details?.sender == "Tallow Creek Electric" }?.details?.id
        let scenes: [(String, () -> Void)] = [
            ("01-letter", { if let letter { model.navigation.show(.document(letter)) } }),
            ("02-upcoming", { model.navigation.sidebar = .upcoming }),
            ("03-folder", { model.navigation.sidebar = .folder("Car") }),
        ]
        for (name, show) in scenes {
            show()
            try? await Task.sleep(for: .seconds(2.5))
            write(window, to: output.appending(path: "\(name).png"))
        }
        NSApp.terminate(nil)
    }

    private static func write(_ window: NSWindow, to url: URL) {
        guard let view = window.contentView?.superview ?? window.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }
}
#endif
