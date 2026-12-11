#if os(macOS)
import AppKit
import SwiftUI

/// macOS lets only the person tick an extension in System Settings, and Dom can't read whether it is ticked.
enum ShareSettings {
    private static let sharing = URL(string: "x-apple.systempreferences:com.apple.ExtensionsPreferences?extensionPointIdentifier=com.apple.share-services")
    private static let extensions = URL(string: "x-apple.systempreferences:com.apple.ExtensionsPreferences")

    /// System Settings › Extensions › Sharing; the Extensions pane when that doesn't open, then System Settings itself.
    static func open() {
        for url in [sharing, extensions].compactMap({ $0 }) where NSWorkspace.shared.open(url) { return }
        NSWorkspace.shared.open(URL(filePath: "/System/Applications/System Settings.app"))
    }
}

/// First run on the Mac, after the folder: the two ways to send Dom a file from another app.
struct SendFilesView: View {
    @Environment(AppModel.self) private var model

    private var appName: String { Flavor.current.appName }

    var body: some View {
        OnboardingPage(symbol: "square.and.arrow.down", title: "Send files to \(appName)") {
            VStack(spacing: 20) {
                OnboardingText(text: "From Finder, Mail, Preview or a browser.")
                way("Right-click › Open With › \(appName)", "Or drop files and folders on \(appName) in the Dock. Works now.")
                way("Share › \(appName)", "Tick \(appName) once in System Settings. Drag it to the top while you're there.")
            }
        } actions: {
            Button("Open Share Settings") {
                ShareSettings.open()
                model.continueFirstRun()
            }
            .buttonStyle(PrimaryButtonStyle())
            .keyboardShortcut(.defaultAction)
            Button("Later") { model.continueFirstRun() }
                .buttonStyle(SecondaryButtonStyle(isMain: true))
                .keyboardShortcut(.cancelAction)
        }
    }

    private func way(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.headline)
                .foregroundStyle(DomTheme.ink)
            Text(text)
                .font(.callout)
                .foregroundStyle(DomTheme.muted)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .background(DomTheme.surface, in: .rect(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
#endif
