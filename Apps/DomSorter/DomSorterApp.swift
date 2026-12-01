import AppKit
import SwiftUI

@main
struct DomSorterApp: App {
    @NSApplicationDelegateAdaptor private var delegate: ReopenDelegate
    @State private var model = SorterModel()

    var body: some Scene {
        MenuBarExtra(Flavor.current.appName, systemImage: model.activity.symbol) {
            MenuContent(model: model)
        }
        Settings {
            SettingsView(model: model)
        }
    }
}

/// Opening Dom Sorter again from Applications or Spotlight shows Settings, so it is reachable even when macOS hides the icon.
final class ReopenDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        NSApp.activate()
        NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
        return true
    }
}
