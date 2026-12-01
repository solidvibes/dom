import DomCore
import SwiftUI

/// Every tidy-up: the Mac's middle column behind Folders › Tidy up.
struct TidyUpView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List {
            ForEach(model.tidySuggestions) { TidyCard(suggestion: $0) }
        }
        .domList()
        .overlay {
            if model.tidySuggestions.isEmpty, model.load == .loaded {
                ContentUnavailableView {
                    Label("Nothing to tidy up", systemImage: "folder.badge.gearshape")
                } description: {
                    Text("When letters sit in an old folder named after a company, \(Flavor.current.appName) suggests the topic folder they belong in.")
                        .foregroundStyle(DomTheme.muted)
                }
            }
        }
        .refreshable { await model.refresh() }
        .navigationTitle("Tidy up")
        .accessibilityIdentifier("tidy-up-list")
    }
}
