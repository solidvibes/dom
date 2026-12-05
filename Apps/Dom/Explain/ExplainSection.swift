import DomCore
import SwiftUI

/// On the letter screen, under the summary card, while Settings › Explain letters is on: "Explain this letter", or
/// "Show explanation" once Claude explained it in this session. Nothing is sent from here; the sheet asks first.
struct ExplainSection: View {
    @Environment(AppModel.self) private var model
    let details: DocumentDetails
    @Binding var isShowing: Bool
    @State private var text: ExplainModel.TextState?

    var body: some View {
        let explain = model.explain
        if explain.isOn {
            let answer = explain.answers[details.id]
            Section {
                Button {
                    isShowing = true
                } label: {
                    Label(answer == nil ? "Explain this letter" : "Show explanation", systemImage: "sparkles")
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(answer == nil && explain.hasKey && text != .ready)
                .accessibilityIdentifier("explain-letter")
                if let footnote = footnote(answer: answer, hasKey: explain.hasKey) {
                    Text(footnote)
                        .font(.subheadline)
                        .foregroundStyle(DomTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .domRows()
            .task(id: "\(details.id.hex)|\(model.refreshes)") {
                text = await explain.textState(of: details.id)
            }
        }
    }

    private func footnote(answer: ExplainModel.Answer?, hasKey: Bool) -> String? {
        if let answer {
            return Calendar.current.isDateInToday(answer.date)
                ? "Explained earlier today. Open it again."
                : "Explained on \(DomFormat.day(Day(date: answer.date))). Open it again."
        }
        if !hasKey { return "Add your Claude key in Settings to use this." }
        switch text {
        case .missing: return "Dom hasn't read this letter's text yet."
        case .downloading: return "Getting the text from iCloud…"
        case .ready, nil: return nil
        }
    }
}

extension View {
    /// The explain sheet, held outside the Form: a sheet on a Form row closes when the row redraws.
    func explainSheet(isPresented: Binding<Bool>, details: DocumentDetails) -> some View {
        modifier(ExplainSheetHost(isPresented: isPresented, details: details))
    }
}

private struct ExplainSheetHost: ViewModifier {
    @Environment(AppModel.self) private var model
    #if os(macOS)
    @Environment(\.openSettings) private var openSettings
    #endif
    @Binding var isPresented: Bool
    let details: DocumentDetails
    @State private var opensSettings = false

    func body(content: Content) -> some View {
        content.sheet(isPresented: $isPresented, onDismiss: openSettingsIfAsked) {
            ExplainSheet(details: details, openSettings: { opensSettings = true })
        }
    }

    private func openSettingsIfAsked() {
        guard opensSettings else { return }
        opensSettings = false
        #if os(macOS)
        openSettings()
        #else
        model.navigation.tab = .inbox
        model.navigation.isShowingSettings = true
        #endif
    }
}
