import SwiftUI

/// Inbox with nothing in it: "All sorted." full screen, or "Ready for your first letter." while the folder holds no
/// letter at all; pull down to look again.
struct InboxEmptyView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                if RuleIdeaCard.isShown(model.filing) {
                    RuleIdeaCard()
                        .padding(.horizontal, 20)
                        .padding(.top, 12)
                }
                Group {
                    if isFirst {
                        AllSortedView(title: "Ready for your first letter.", message: Self.firstMessage)
                    } else {
                        AllSortedView(message: Self.message)
                    }
                }
                .containerRelativeFrame([.horizontal, .vertical])
            }
        }
        .background(DomTheme.paper)
        .refreshable { await model.refresh() }
    }

    private var isFirst: Bool {
        model.load == .loaded && model.library?.items.isEmpty == true
    }

    private static var firstMessage: String {
        #if os(macOS)
        "Drag PDFs or photos here, even a whole folder of them."
        #else
        "Tap + to scan paper or browse Files, or share a PDF to \(Flavor.current.appName) from any app."
        #endif
    }

    private static var message: String {
        #if os(macOS)
        "Nothing new. Drop PDFs or photos here to add them."
        #else
        "Nothing new. Tap + to scan a letter or add PDFs and photos."
        #endif
    }
}
