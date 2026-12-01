import DomCore
import SwiftUI

/// Letters whose paper copy is still to put away. Open one to say where you kept it.
struct PaperCopiesView: View {
    @Environment(AppModel.self) private var model

    static func toPutAway(in library: Library) -> [LibraryItem] {
        library.items.filter { $0.details?.paperCopy?.status == .toPutAway }.sorted { $0.day! > $1.day! }
    }

    var body: some View {
        let items = model.library.map(Self.toPutAway) ?? []
        RouteList {
            ForEach(items) { item in
                RouteCard(.document(item.details!.id)) {
                    DocumentCard(item: item, line: LabelView.line(of: item))
                }
            }
        }
        .overlay {
            if items.isEmpty, model.load == .loaded {
                ContentUnavailableView(
                    "Nothing to put away",
                    systemImage: "tray",
                    description: Text("Letters whose paper copy you mark “To put away” show here.")
                )
            }
        }
        .refreshable { await model.refresh() }
        .navigationTitle("To put away")
    }
}
