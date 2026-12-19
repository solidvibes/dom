import DomCore
import SwiftUI

struct SearchView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var navigation = model.navigation
        NavigationStack(path: $navigation.searchPath) {
            SearchContent()
                .navigationTitle("Search")
                .searchField()
                .routeDestinations()
        }
    }
}

extension View {
    /// The search field with the topic or sender token and remembering a search when Search is pressed.
    func searchField() -> some View {
        modifier(SearchField())
    }
}

private struct SearchField: ViewModifier {
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        @Bindable var navigation = model.navigation
        content
            .searchable(
                text: $navigation.searchQuery, tokens: $navigation.searchTokens, isPresented: $navigation.isSearchPresented,
                prompt: "Names, senders, words in a letter"
            ) { token in
                Label(token.name, systemImage: token.systemImage)
            }
            .onSubmit(of: .search) {
                model.search.remember(token: navigation.searchTokens.first, words: navigation.searchQuery)
            }
    }
}

/// Recent searches, suggestions and results for the query, each saying where it matched. Everything is searched on this device.
struct SearchContent: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let navigation = model.navigation
        let query = navigation.searchQuery.trimmingCharacters(in: .whitespaces)
        let token = navigation.searchTokens.first
        let profile = model.profile
        let hits = model.searchIndex.search(query, token: token, topics: model.topics, profile: profile)
        let entries = token.flatMap { token -> [ProfileEntry]? in
            if case .me(let kind) = token { profile.entries(of: kind, matching: query) } else { nil }
        } ?? []
        let suggestions = query.isEmpty ? [] : model.search.suggestions(for: query)
        let recents = query.isEmpty && token == nil ? model.search.recentSearches : []
        RouteList {
            if !recents.isEmpty {
                Section {
                    ForEach(recents, id: \.stored) { search in
                        RecentRow(search: search)
                    }
                } header: {
                    HStack {
                        SectionHeader(title: "Recent")
                        Button("Clear") { model.search.clearRecents() }
                            .textCase(nil)
                    }
                }
                .domRows()
            }
            if !suggestions.isEmpty {
                Section {
                    ForEach(suggestions) { suggestion in
                        SuggestionRow(suggestion: suggestion)
                    }
                } header: {
                    SectionHeader(title: "Suggestions")
                }
                .domRows()
            }
            if !entries.isEmpty {
                Section {
                    ForEach(entries) { entry in
                        MeEntryRow(entry: entry)
                    }
                } header: {
                    SectionHeader(title: token?.name ?? "")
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
            if query.isEmpty, token == nil, recents.isEmpty {
                ContentUnavailableView(
                    "Find any document",
                    systemImage: "magnifyingglass",
                    description: Text("Search file names, details such as sender or type, and the words in each letter.")
                )
            } else if hits.isEmpty, entries.isEmpty, suggestions.isEmpty, !query.isEmpty || token != nil {
                ContentUnavailableView.search(text: [token?.name, query].compactMap { $0 }.joined(separator: " "))
            }
        }
        #if os(iOS)
        .onChange(of: navigation.searchPath) { old, new in
            if old.isEmpty, let route = new.last, !route.isList { rememberCurrent() }
        }
        #else
        .onChange(of: navigation.selection) { _, new in
            if let new, !new.isList { rememberCurrent() }
        }
        #endif
    }

    private func rememberCurrent() {
        model.search.remember(token: model.navigation.searchTokens.first, words: model.navigation.searchQuery)
    }
}

private struct RecentRow: View {
    @Environment(AppModel.self) private var model
    let search: RecentSearch

    var body: some View {
        Button {
            model.navigation.searchTokens = search.token.map { [$0] } ?? []
            model.navigation.searchQuery = search.words
        } label: {
            Label {
                Text(title)
            } icon: {
                Image(systemName: "clock").foregroundStyle(DomTheme.muted)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(spoken)
        .swipeActions {
            Button("Remove", role: .destructive) { model.search.remove(search) }
        }
        .contextMenu {
            Button("Remove", systemImage: "trash", role: .destructive) { model.search.remove(search) }
        }
    }

    private var title: String {
        let words = [search.token.map { "\($0.kindName): \($0.name)" }, search.words.isEmpty ? nil : search.words]
        return words.compactMap { $0 }.joined(separator: " · ")
    }

    private var spoken: String {
        guard let token = search.token else { return "Recent search, \(search.words)" }
        let words = search.words.isEmpty ? "" : ", \(search.words)"
        return "Recent search, \(token.name), \(token.kindName.lowercased())\(words)"
    }
}

/// One entry of a Me group found by search: its title, its fields, "Earlier" when it is not current. Opens the card at its section.
private struct MeEntryRow: View {
    let entry: ProfileEntry

    var body: some View {
        RouteLink(.card(entry.card, slot: entry.slot)) {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(DomTheme.ink)
                ForEach(lines, id: \.self) { line in
                    Text(line)
                        .font(.footnote)
                        .monospacedDigit()
                        .foregroundStyle(DomTheme.muted)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Opens the card at this section.")
        }
        .accessibilityIdentifier("search-me-entry")
    }

    private var lines: [String] {
        (entry.isCurrent ? [] : ["Earlier"]) + entry.fields.map { "\($0.label): \(CardWords.values([$0]))" }
    }
}

private struct SuggestionRow: View {
    @Environment(AppModel.self) private var model
    let suggestion: SearchSuggestion

    var body: some View {
        switch suggestion.action {
        case .token(let token):
            Button {
                model.navigation.searchTokens = [token]
                model.navigation.searchQuery = ""
                model.search.remember(token: token, words: "")
            } label: {
                content
            }
            .buttonStyle(.plain)
        case .folder(let path):
            RouteLink(.folder(path)) { content }
        case .label(let name):
            RouteLink(.label(name)) { content }
        }
    }

    private var content: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(DomTheme.muted)
            }
        } icon: {
            Image(systemName: icon).foregroundStyle(DomTheme.muted)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(spoken)
    }

    private var title: String {
        suggestion.kind == .folder ? FolderPath.display(of: suggestion.title) : suggestion.title
    }

    private var icon: String {
        switch suggestion.kind {
        case .topic: "square.stack"
        case .folder: "folder"
        case .label: "tag"
        case .sender: "building.2"
        case .me: "person.crop.circle"
        }
    }

    private var kindName: String {
        switch suggestion.kind {
        case .topic: "Topic"
        case .folder: "Folder"
        case .label: "Label"
        case .sender: "Sender"
        case .me: "Me"
        }
    }

    private var letters: String {
        if suggestion.kind == .me { return "\(suggestion.count)" }
        return suggestion.count == 1 ? "1 letter" : "\(suggestion.count) letters"
    }

    private var detail: String {
        ([kindName] + [suggestion.areas.joined(separator: ", ")].filter { !$0.isEmpty } + [letters]).joined(separator: " · ")
    }

    private var spoken: String {
        let areas = suggestion.areas.isEmpty ? "" : ", in \(suggestion.areas.formatted(.list(type: .and)))"
        if suggestion.kind == .me { return "\(title), me, \(suggestion.count == 1 ? "1 entry" : "\(suggestion.count) entries")" }
        return "\(title), \(kindName.lowercased())\(areas), \(letters)"
    }
}

extension SearchToken {
    var kindName: String {
        switch self {
        case .topic: "Topic"
        case .sender: "Sender"
        case .me: "Me"
        }
    }

    var systemImage: String {
        switch self {
        case .topic: "square.stack"
        case .sender: "building.2"
        case .me: "person.crop.circle"
        }
    }
}

/// Where the words were found: "Label: Payroll", "In the letter: …".
private enum SearchMatchLine {
    static func match(_ hit: SearchHit) -> String {
        switch hit.match {
        case .name: "In the file name: \(hit.item.fileName)"
        case .scope: [FolderPath.display(of: hit.item.folder), hit.item.day.map { DomFormat.day($0, withYear: true) }].compactMap { $0 }.joined(separator: " · ")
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
        case .summary: "Summary"
        case .paperCopyPlace: "Paper copy kept at"
        case .label: "Label"
        }
    }
}
