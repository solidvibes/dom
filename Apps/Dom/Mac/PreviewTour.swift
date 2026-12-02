#if os(macOS)
import AppKit
import DomCore

/// The Mac App Store preview video: `-DomPreviewTour <marks file>` with `-DomFolderPath` on a copy of the sample letters
/// that holds one unread scan, named by `-DomPreviewScan`. Sizes the window to 16:9, makes this Mac the reader (as Settings › Reading does), waits while it reads the scan for real, then steps through
/// the letter, Upcoming and a folder. Writes the window's place on screen and one `<scene> <seconds since 1970>` line per
/// scene, so `scripts/store-preview.sh mac` can record that part of the screen and cut it. Quits when done.
@MainActor
enum PreviewTour {
    static func runIfAsked(_ model: AppModel) async {
        guard Flavor.current.isTest, let path = UserDefaults.standard.string(forKey: "DomPreviewTour"),
              let scanName = UserDefaults.standard.string(forKey: "DomPreviewScan") else { return }
        let marks = URL(filePath: path)
        while model.load != .loaded { try? await Task.sleep(for: .milliseconds(200)) }
        guard let window = NSApp.windows.first(where: { $0.contentViewController != nil && $0.isVisible }),
              let screen = window.screen else { return }
        NSApp.appearance = NSAppearance(named: .aqua)
        window.setFrame(NSRect(x: 0, y: 0, width: 1280, height: 720), display: true)
        window.center()
        model.navigation.sidebar = .inbox
        try? await Task.sleep(for: .seconds(1))
        let frame = window.frame
        var lines = ["window \(Int(frame.minX)) \(Int(screen.frame.maxY - frame.maxY)) \(Int(frame.width)) \(Int(frame.height))"]
        func mark(_ scene: String) {
            lines.append("\(scene) \(Date().timeIntervalSince1970)")
            try? (lines.joined(separator: "\n") + "\n").write(to: marks, atomically: true, encoding: .utf8)
        }
        mark("ready")
        // The script starts recording once it sees the window line; give it a moment.
        try? await Task.sleep(for: .seconds(2))

        mark("inbox")
        model.reading.readHere()
        var scan: LibraryItem?
        let deadline = Date.now.addingTimeInterval(600)
        while scan == nil {
            if Date.now > deadline { NSApp.terminate(nil) }
            scan = model.library?.inbox.first { $0.details?.originalFileName == scanName && $0.details?.state == .ready }
            try? await Task.sleep(for: .milliseconds(250))
        }
        mark("named")
        try? await Task.sleep(for: .seconds(4))

        mark("letter")
        if let id = scan?.details?.id { model.navigation.show(.document(id)) }
        try? await Task.sleep(for: .seconds(5.5))

        mark("upcoming")
        model.navigation.sidebar = .upcoming
        try? await Task.sleep(for: .seconds(5.5))

        mark("folder")
        model.navigation.sidebar = .folder("Car")
        try? await Task.sleep(for: .seconds(5.5))
        mark("stop")
        try? await Task.sleep(for: .seconds(1))
        NSApp.terminate(nil)
    }
}
#endif
