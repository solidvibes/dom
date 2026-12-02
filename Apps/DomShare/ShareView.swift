import SwiftUI

struct ShareView: View {
    let model: ShareModel
    let close: () -> Void

    private var inboxName: String { "\(Flavor.current.folderName) Inbox" }

    var body: some View {
        VStack(spacing: 24) {
            ViewThatFits(in: .vertical) {
                centeredMessage.frame(maxHeight: .infinity)
                ScrollView { centeredMessage }
            }
            if model.state != .saving {
                Button(isSaved ? "Done" : "Close", action: close)
                    .buttonStyle(PrimaryButtonStyle())
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(background)
        .sensoryFeedback(.success, trigger: isSaved) { _, saved in saved }
    }

    private var background: Color {
        #if os(iOS)
        Color(.systemGroupedBackground)
        #else
        Color(nsColor: .windowBackgroundColor)
        #endif
    }

    private var isSaved: Bool {
        if case .saved = model.state { true } else { false }
    }

    private var centeredMessage: some View {
        message
            .multilineTextAlignment(.center)
            .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var message: some View {
        switch model.state {
        case .saving:
            VStack(spacing: 12) {
                ProgressView().controlSize(.large)
                Text("Saving to \(inboxName)…").font(.headline)
            }
        case .saved(let skipped):
            VStack(spacing: 12) {
                symbol("checkmark.circle.fill", DomTheme.accent)
                title("Saved to \(inboxName)")
                if skipped > 0 {
                    detail("\(skipped == 1 ? "1 file was" : "\(skipped) files were") left out. \(Self.accepts)")
                }
            }
        case .nothingToSave:
            VStack(spacing: 12) {
                symbol("doc.questionmark", .secondary)
                title("Nothing to save")
                detail(Self.accepts)
            }
        case .noFolder:
            VStack(spacing: 12) {
                symbol("folder.badge.questionmark", .secondary)
                title("Choose your \(Flavor.current.folderName) folder first")
                detail("Open \(Flavor.current.appName), choose the folder, then share again.")
            }
        case .failed:
            VStack(spacing: 12) {
                symbol("exclamationmark.triangle.fill", .secondary)
                title("Couldn't save to \(inboxName)")
                detail(Self.failedHelp)
            }
        }
    }

    #if os(iOS)
    private static let failedHelp = "Check \(Flavor.current.folderName) Inbox in Files, then share again. Or use Save to Files › \(Flavor.current.folderName) › Inbox."
    #else
    private static let failedHelp = "Share again, or drag the file onto \(Flavor.current.appName)'s window."
    #endif

    private static let accepts = "\(Flavor.current.appName) takes PDFs and photos up to 100 MB each."

    private func symbol(_ name: String, _ style: some ShapeStyle) -> some View {
        Image(systemName: name)
            .font(.system(size: 56))
            .foregroundStyle(style)
            .accessibilityHidden(true)
    }

    private func title(_ text: String) -> some View {
        Text(text)
            .font(.title2.bold())
            .accessibilityAddTraits(.isHeader)
    }

    private func detail(_ text: String) -> some View {
        Text(text)
            .font(.body)
            .foregroundStyle(.secondary)
    }
}
