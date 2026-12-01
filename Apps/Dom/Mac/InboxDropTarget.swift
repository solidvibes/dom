#if os(macOS)
import SwiftUI

extension View {
    /// Files dropped here are copied into Inbox, never moved. While files are dragged over it: a Dom blue outline,
    /// and on the list (`showsWords`) "Drop to add to Inbox".
    func inboxDropTarget(showsWords: Bool = false) -> some View {
        modifier(InboxDropTarget(showsWords: showsWords))
    }
}

private struct InboxDropTarget: ViewModifier {
    @Environment(AppModel.self) private var model
    let showsWords: Bool
    @State private var isTargeted = false

    func body(content: Content) -> some View {
        content
            .dropDestination(for: URL.self) { files, _ in
                let files = files.filter(\.isFileURL)
                guard !files.isEmpty else { return false }
                Task { await model.addToInbox(files) }
                return true
            } isTargeted: {
                isTargeted = $0
            }
            .overlay {
                if isTargeted {
                    RoundedRectangle(cornerRadius: showsWords ? 16 : 8, style: .continuous)
                        .strokeBorder(DomTheme.accent, lineWidth: 2)
                        .padding(showsWords ? 4 : 0)
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .top) {
                if isTargeted, showsWords {
                    Label("Drop to add to Inbox", systemImage: "tray.and.arrow.down")
                        .font(.headline)
                        .foregroundStyle(DomTheme.accent)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(DomTheme.paper, in: .capsule)
                        .overlay(Capsule().strokeBorder(DomTheme.accent, lineWidth: 1))
                        .padding(.top, 16)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
    }
}
#endif
