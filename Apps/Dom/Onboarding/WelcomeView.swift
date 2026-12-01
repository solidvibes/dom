#if os(macOS)
import AppKit
import SwiftUI

/// First run on the Mac, step 1: what Dom does, and where the letters stay.
struct WelcomeView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                TestBadge()
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 96, height: 96)
                    .accessibilityHidden(true)
                Text("Welcome to \(Flavor.current.appName)")
                    .font(.largeTitle.weight(.semibold))
                    .foregroundStyle(DomTheme.ink)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                Text("Put your letters and PDFs in one Inbox. \(Flavor.current.appName) reads them on this Mac, names and sorts them, and puts what you have to do into Reminders and Calendar.")
                    .font(.body)
                    .foregroundStyle(DomTheme.muted)
                    .multilineTextAlignment(.center)
                Label("Your letters stay on your devices and in your iCloud.", systemImage: "lock")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(DomTheme.ink)
            }
            .padding(.horizontal, 24)
            .padding(.top, 48)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom) {
            Button("Continue") { model.continueFirstRun() }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
                .padding(.horizontal, 24)
                .padding(.bottom, 12)
                .frame(maxWidth: 520)
        }
        .background(DomTheme.paper)
    }
}
#endif
