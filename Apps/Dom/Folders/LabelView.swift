import DomCore
import SwiftUI

/// Every letter with one label, across folders, by year; each card says which folder it is in.
struct LabelView: View {
    @Environment(AppModel.self) private var model
    let name: String

    private var items: [LibraryItem] {
        model.library?.items.filter { item in
            item.details?.labels?.contains { $0.caseInsensitiveCompare(name) == .orderedSame } == true
        } ?? []
    }

    var body: some View {
        RouteList {
            ForEach(FolderDetailView.byYear(items), id: \.year) { group in
                Section {
                    ForEach(group.items) { item in
                        RouteCard(.document(item.details!.id)) {
                            DocumentCard(item: item, line: Self.line(of: item))
                        }
                    }
                } header: {
                    SectionHeader(title: String(group.year), count: group.items.count)
                }
            }
        }
        .overlay {
            if items.isEmpty, model.load == .loaded {
                ContentUnavailableView("No letters with this label", systemImage: "tag")
            }
        }
        .refreshable { await model.refresh() }
        .navigationTitle(name)
    }

    /// "Work › Norvik GmbH · 30 Nov · To pay"
    static func line(of item: LibraryItem) -> String {
        [FolderPath.display(of: item.folder), item.day.map { DomFormat.day($0) }, item.details?.payment.map(DomFormat.payment)]
            .compactMap { $0 }.joined(separator: " · ")
    }
}
