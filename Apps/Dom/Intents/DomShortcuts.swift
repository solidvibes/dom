import AppIntents

/// Siri phrases. `.applicationName` is the app's own name, so Dom Test answers to "… in Dom Test" and never takes Dom's.
struct DomShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        #if os(iOS)
        AppShortcut(
            intent: ScanMailIntent(),
            phrases: ["Scan mail in \(.applicationName)", "Scan a letter in \(.applicationName)"],
            shortTitle: "Scan Mail",
            systemImageName: "doc.viewfinder"
        )
        #endif
        AppShortcut(
            intent: WhatsNewIntent(),
            phrases: ["What's new in \(.applicationName)"],
            shortTitle: "What's New",
            systemImageName: "tray"
        )
    }
}
