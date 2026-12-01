#if os(macOS)
import DomSorting
import SwiftUI

/// First run on the Mac, step 3: reading on this Mac, Reminders and Calendar, Open at login. Not Now skips it all;
/// Settings › Reading has the same later.
struct ReadingSetupView: View {
    @Environment(AppModel.self) private var model
    @Bindable var reader: ReaderModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                TestBadge()
                    .frame(maxWidth: .infinity)
                Text("Read new letters on this Mac")
                    .font(.largeTitle.weight(.semibold))
                    .foregroundStyle(DomTheme.ink)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                Text("\(Flavor.current.appName) reads each new letter in Inbox, names it, files it and adds what you have to do. Everything else in \(Flavor.current.appName) works without it.")
                    .font(.body)
                    .foregroundStyle(DomTheme.muted)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                card { ModelSetup(reader: reader) }
                card { ToDoAccessRow(reader: reader, kind: .reminders) }
                card { ToDoAccessRow(reader: reader, kind: .calendar) }
                card { OpenAtLoginRow(loginItem: reader.loginItem) }
                switch reader.verdict {
                case .otherMac, .oldSorter: words(reader.stateWords)
                case .thisMac, .noneNamed: EmptyView()
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 48)
            .padding(.bottom, 24)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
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
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
            .frame(maxWidth: 520)
        }
        .background(DomTheme.paper)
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
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DomTheme.surface, in: .rect(cornerRadius: 16, style: .continuous))
    }

    private func words(_ text: String) -> some View {
        Text(text)
            .font(.callout.weight(.medium))
            .foregroundStyle(DomTheme.ink)
            .fixedSize(horizontal: false, vertical: true)
    }
}
#endif
