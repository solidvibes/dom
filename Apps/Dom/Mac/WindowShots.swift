#if os(macOS)
import AppKit
import DomCore

/// The Mac store screenshots: `-DomWindowShots <folder>` with `-DomFolderPath` on a copy of the sample letters. Steps
/// through the scenes; for each it writes `<name>.window` (the window's number) and waits for `scripts/mac-screenshots.sh`
/// to capture the window into `<name>.png`, then quits. A real capture, because a view drawing itself misses the
/// sidebar's glass and the PDF page.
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
            NSApp.activate()
            window.makeKeyAndOrderFront(nil)
            try? await Task.sleep(for: .seconds(2.5))
            let shot = output.appending(path: "\(name).png")
            try? Data("\(window.windowNumber)".utf8).write(to: output.appending(path: "\(name).window"))
            for _ in 0..<150 where !FileManager.default.fileExists(atPath: shot.path(percentEncoded: false)) {
                try? await Task.sleep(for: .milliseconds(200))
            }
        }
        NSApp.terminate(nil)
    }
}
#endif
