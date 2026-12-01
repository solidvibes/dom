import SwiftUI

/// Inbox with nothing in it: "All sorted." full screen; pull down to look again.
struct InboxEmptyView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            AllSortedView(message: Self.message)
                .containerRelativeFrame([.horizontal, .vertical])
        }
        .background(DomTheme.paper)
        .refreshable { await model.refresh() }
    }

    private static var message: String {
        #if os(macOS)
        "Nothing new. Drop PDFs or photos here to add them."
        #else
        "Nothing new. Scan a letter, or add PDFs and photos from Files."
        #endif
    }
}
