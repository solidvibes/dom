import SwiftUI

/// The first-run screens other than the folder pick, which is `ChooseFolderView`.
struct FirstRunView: View {
    @Environment(AppModel.self) private var model
    let step: AppModel.FirstRun

    private var appName: String { Flavor.current.appName }

    var body: some View {
        switch step {
        case .welcome: welcome
        case .builtOn: builtOn
        case .dueDates: dueDates
        case .birthdays: birthdays
        case .sendFiles:
            #if os(macOS)
            SendFilesView()
            #else
            EmptyView()
            #endif
        case .reading:
            #if os(macOS)
            ReadingSetupView(reader: model.reading) { model.continueFirstRun() }
            #else
            EmptyView()
            #endif
        case .folder: EmptyView()
        }
    }

    private var welcome: some View {
        OnboardingPage(symbol: "tray.full", title: "Welcome to \(appName)") {
            VStack(alignment: .leading, spacing: 24) {
                #if os(macOS)
                OnboardingRow(
                    symbol: "tray.and.arrow.down", title: "Any document, one Inbox",
                    text: "Drag PDFs and photos onto \(appName), or scan and share them on your iPhone."
                )
                #else
                OnboardingRow(
                    symbol: "tray.and.arrow.down", title: "Any document, one Inbox",
                    text: "Scan paper, or share PDFs and photos from any app."
                )
                #endif
                OnboardingRow(
                    symbol: "sparkles", title: "Sorted by local intelligence",
                    text: "Your own devices read each one: they name it, suggest its folder and find what you have to do. Nothing goes to a server."
                )
                OnboardingRow(
                    symbol: "checklist", title: "Nothing forgotten",
                    text: "To-dos go into Reminders and Calendar. \(appName) reminds you; it never pays or replies for you."
                )
            }
        } actions: {
            continueButton
        }
    }

    private var builtOn: some View {
        OnboardingPage(symbol: "lock", title: "Built on what you already have") {
            VStack(alignment: .leading, spacing: 24) {
                OnboardingRow(
                    symbol: "icloud", title: "Your own iCloud",
                    text: "Your documents stay on your devices and in your iCloud Drive. Nothing goes to a server of ours."
                )
                OnboardingRow(
                    symbol: "calendar", title: "Apple's own apps",
                    text: "Reminders, Calendar and Contacts keep your data. \(appName) shows it and writes into it, never a copy."
                )
                OnboardingRow(
                    symbol: "chevron.left.forwardslash.chevron.right", title: "Open source and free",
                    text: "No account, no ads, no tracking. Anyone can read the code."
                )
                Text("Built with \(Self.solidVibes)")
                    .font(.subheadline)
                    .foregroundStyle(DomTheme.muted)
                    .tint(DomTheme.ink)
                    .frame(maxWidth: .infinity)
            }
        } actions: {
            continueButton
        }
    }

    private var dueDates: some View {
        OnboardingPage(symbol: "calendar.badge.clock", title: "Never miss a due date") {
            OnboardingText(
                text: "When a letter says pay by a date, \(appName) adds a to-do to its own list in Reminders and to your calendar. Upcoming shows what's next."
            )
        } actions: {
            Button("Allow Reminders and Calendar") {
                Task {
                    await allow(.reminders)
                    await allow(.calendar)
                    model.continueFirstRun()
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .keyboardShortcut(.defaultAction)
            notNowButton
        }
    }

    private var birthdays: some View {
        OnboardingPage(symbol: "gift", title: "Birthdays in Upcoming") {
            OnboardingText(text: "\(appName) shows your contacts' birthdays next to your to-dos. It reads only names and birthdays.")
        } actions: {
            Button("Allow Contacts") {
                Task {
                    _ = await AccessKind.contacts.ensure()
                    model.continueFirstRun()
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .keyboardShortcut(.defaultAction)
            notNowButton
        }
    }

    private static var solidVibes: AttributedString {
        var link = AttributedString("Solid Vibes")
        link.link = URL(string: "https://solidvibes.dev")
        link.underlineStyle = .single
        return link
    }

    private var continueButton: some View {
        Button("Continue") { model.continueFirstRun() }
            .buttonStyle(PrimaryButtonStyle())
            .keyboardShortcut(.defaultAction)
    }

    private var notNowButton: some View {
        Button("Not Now") { model.continueFirstRun() }
            .buttonStyle(SecondaryButtonStyle(isMain: true))
            .keyboardShortcut(.cancelAction)
    }

    /// Asks only while undecided; on the Mac through the reader, so its first letter after the yes is seen.
    private func allow(_ kind: AccessKind) async {
        guard kind.isUndecided else { return }
        #if os(macOS)
        await model.reading.allow(kind)
        #else
        _ = await kind.ensure()
        #endif
        model.details.refreshToDoAccess()
    }
}
