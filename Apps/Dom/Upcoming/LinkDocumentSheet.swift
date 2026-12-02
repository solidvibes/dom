import DomCore
import SwiftUI

/// Pick a document to show with a calendar event, such as the boarding pass for a flight.
struct LinkDocumentSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let eventID: String
    let linked: Set<DocumentID>
    @State private var query = ""

    private var documents: [LibraryItem] {
        let items = query.trimmingCharacters(in: .whitespaces).isEmpty
            ? (model.library?.items ?? []).filter { $0.details != nil }.sorted { $0.day! > $1.day! }
            : model.searchIndex.search(query).map(\.item)
        return items.filter {
            guard let details = $0.details else { return false }
            return details.state != .reading && !linked.contains(details.id)
        }
    }

    var body: some View {
        NavigationStack {
            List(documents) { item in
                Button {
                    guard let id = item.details?.id else { return }
                    Task {
                        await model.details.link(id, toEvent: eventID)
                        dismiss()
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(InboxRow.title(of: item))
                            .font(.headline)
                        Text([InboxRow.subtitle(of: item), item.folder].compactMap { $0 }.joined(separator: " · "))
                            .font(.subheadline)
                            .foregroundStyle(DomTheme.muted)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityHint("Links it to this event.")
                .listRowBackground(DomTheme.surface)
            }
            .domList()
            .overlay {
                if documents.isEmpty {
                    if query.isEmpty {
                        ContentUnavailableView("No documents yet", systemImage: "doc", description: Text("Documents \(Flavor.current.appName) has read show here."))
                    } else {
                        ContentUnavailableView.search(text: query)
                    }
                }
            }
            .searchable(text: $query, prompt: "Search documents")
            .navigationTitle("Link a document")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 480)
        #endif
    }
}
