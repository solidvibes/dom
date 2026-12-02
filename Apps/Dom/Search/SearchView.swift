import DomCore
import SwiftUI

struct SearchView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var navigation = model.navigation
        NavigationStack(path: $navigation.searchPath) {
            SearchContent()
                .navigationTitle("Search")
                .searchable(text: $navigation.searchQuery, isPresented: $navigation.isSearchPresented, prompt: "Names, senders, words in a letter")
                .routeDestinations()
        }
    }
}

/// Results for the query, each saying where it matched. Everything is searched on this device.
struct SearchContent: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let query = model.navigation.searchQuery.trimmingCharacters(in: .whitespaces)
        let hits = model.searchIndex.search(query)
        let labels = query.isEmpty ? [] : (model.library?.labelsInUse ?? []).filter { $0.name.localizedCaseInsensitiveContains(query) }
        RouteList {
            if !labels.isEmpty {
                Section {
                    ForEach(labels) { label in
                        RouteLink(.label(label.name)) {
                            LabeledContent {
                                Text(label.count, format: .number)
                                    .foregroundStyle(DomTheme.muted)
                            } label: {
                                Label("Label: \(label.name)", systemImage: "tag")
                            }
                        }
                    }
                }
                .domRows()
            }
            ForEach(hits) { hit in
                if let id = hit.item.details?.id {
                    RouteCard(.document(id)) { DocumentCard(item: hit.item, line: SearchMatchLine.match(hit)) }
                } else {
                    Button {
                        Task { await OwnFileRow.open(hit.item, model: model) }
                    } label: {
                        LetterCard(title: hit.item.fileName, line: SearchMatchLine.match(hit), thumbnail: Thumbnail(kind: .ownFile))
                    }
                    .buttonStyle(CardButtonStyle())
                    .cardRow()
                    .accessibilityHint("Opens a preview.")
                }
            }
        }
        .overlay {
            if query.isEmpty {
                ContentUnavailableView(
                    "Find any document",
                    systemImage: "magnifyingglass",
                    description: Text("Search file names, details such as sender or type, and the words in each letter.")
                )
            } else if hits.isEmpty, labels.isEmpty {
                ContentUnavailableView.search(text: query)
            }
        }
    }
}

/// Where the words were found: "Label: Payroll", "In the letter: …".
private enum SearchMatchLine {
    static func match(_ hit: SearchHit) -> String {
        switch hit.match {
        case .name: "In the file name: \(hit.item.fileName)"
        case .detail(let field, let value): "\(label(field)): \(value)"
        case .text(let snippet): "In the letter: \(snippet)"
        }
    }

    private static func label(_ field: SearchMatch.DetailField) -> String {
        switch field {
        case .sender: "From"
        case .senderFull: "Full sender"
        case .type: "Type"
        case .subject: "Subject"
        case .toDo: "To do"
        case .paperCopyPlace: "Paper copy kept at"
        case .label: "Label"
        }
    }
}
