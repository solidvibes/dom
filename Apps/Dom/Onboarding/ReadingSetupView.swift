#if os(macOS)
import DomSorting
import SwiftUI

/// First run on the Mac, after the folder: the model and Open at login. Not Now skips it; Settings › Reading has the
/// same later. Reminders and Calendar get their own screen next.
struct ReadingSetupView: View {
    @Environment(AppModel.self) private var model
    @Bindable var reader: ReaderModel

    var body: some View {
        OnboardingPage(symbol: "laptopcomputer", title: "Sort on this Mac") {
            VStack(spacing: 20) {
                OnboardingText(
                    text: "\(Flavor.current.appName) reads each new document in Inbox with a local AI, names it, files it and finds what you have to do. Nothing leaves this Mac."
                )
                card { ModelSetup(reader: reader) }
                card { OpenAtLoginRow(loginItem: reader.loginItem) }
                switch reader.verdict {
                case .otherMac, .oldSorter: words(reader.stateWords)
                case .thisMac, .noneNamed: EmptyView()
                }
            }
        } actions: {
            if let start = startLabel {
                Button(start) {
                    reader.readHere()
                    model.continueFirstRun()
                }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
            }
            Button("Not Now") { model.continueFirstRun() }
                .buttonStyle(SecondaryButtonStyle(isMain: true))
                .keyboardShortcut(.cancelAction)
        }
    }

    /// Read here, or Read Here Instead when another Mac reads; nothing while the old Dom Sorter reads.
    private var startLabel: String? {
        switch reader.verdict {
        case .thisMac, .noneNamed: "Read New Letters on This Mac"
        case .otherMac: "Read Here Instead"
        case .oldSorter: nil
        }
    }

    private func card(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 12, content: content)
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DomTheme.surface, in: .rect(cornerRadius: 24, style: .continuous))
    }

    private func words(_ text: String) -> some View {
        Text(text)
            .font(.callout.weight(.medium))
            .foregroundStyle(DomTheme.ink)
            .fixedSize(horizontal: false, vertical: true)
    }
}
#endif
