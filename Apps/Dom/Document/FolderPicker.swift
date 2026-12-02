import DomCore
import SwiftUI

/// Where a letter goes: a search field, Dom's suggestion, the folders filed into lately on this device, then every
/// folder as a tree, and "New folder…". A folder row also offers New Subfolder (swipe or long-press).
/// Typing shows every folder and list topic whose path has all the words.
/// For a rule (`forRule`) there is no suggestion and no new folder.
struct FolderPicker: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let suggestion: (path: FolderPath, isNew: Bool)?
    @Binding var selection: FolderPath?
    var forRule = false
    @State private var query = ""
    /// The folder a new subfolder goes inside, from a row's New Subfolder.
    @State private var newSubfolderIn: String?

    private var paths: [String] { model.library?.folderPaths ?? [] }

    /// Folders on disk and the list topics not made yet, each parent followed by its children.
    private var tree: [(path: String, isMade: Bool)] {
        let unmade = model.placement.unmadeTopics()
        return (paths.map { ($0, true) } + unmade.map { ($0, false) })
            .sorted { lhs, rhs in
                let left = FolderPath(path: lhs.path)?.components ?? [], right = FolderPath(path: rhs.path)?.components ?? []
                for (l, r) in zip(left, right) where l != r { return l.localizedStandardCompare(r) == .orderedAscending }
                return left.count < right.count
            }
    }

    private var shownSuggestion: (path: FolderPath, isNew: Bool)? { forRule ? nil : suggestion }

    /// Up to 5, without the suggestion, only folders still on disk or on the list.
    private var recent: [FolderPath] {
        model.filing.recentFolders.paths
            .compactMap(FolderPath.init(path:))
            .map { $0.matched(in: paths) }
            .filter { path in
                (paths.contains(path.path) || model.topics.isOnList(path, folders: paths))
                    && shownSuggestion?.path.path.caseInsensitiveCompare(path.path) != .orderedSame
            }
    }

    private var words: [String] { Self.words(query) }

    private var found: [(path: String, isMade: Bool)] {
        tree.filter { entry in
            let path = Self.words(entry.path).joined(separator: " ")
            return words.allSatisfy { path.contains($0) }
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if words.isEmpty {
                    browsing
                } else {
                    searching
                }
            }
            .domList()
            .searchable(text: $query, prompt: "Search folders")
            .navigationDestination(item: $newSubfolderIn) { parent in
                newFolderForm(name: "", parent: parent)
            }
            .navigationTitle("Folder")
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
        .frame(minWidth: 380, minHeight: 460)
        #endif
    }

    @ViewBuilder
    private var browsing: some View {
        if let suggestion = shownSuggestion {
            Section {
                row(suggestion.path, title: suggestion.path.display, isNew: suggestion.isNew)
            } header: {
                SectionHeader(title: "Suggested")
            }
            .domRows()
        }
        if !recent.isEmpty {
            Section {
                ForEach(recent, id: \.self) { path in
                    row(path, title: path.display, isNew: false, isMade: paths.contains(path.path))
                }
            } header: {
                SectionHeader(title: "Recent")
            }
            .domRows()
        }
        Section {
            ForEach(tree, id: \.path) { entry in
                if let folder = FolderPath(path: entry.path) {
                    row(folder, title: folder.name, isNew: false, isMade: entry.isMade)
                        .padding(.leading, CGFloat(folder.depth - 1) * 20)
                }
            }
            if !forRule {
                newFolderLink(name: "")
            }
        } header: {
            SectionHeader(title: "Folders")
        }
        .domRows()
    }

    @ViewBuilder
    private var searching: some View {
        Section {
            if found.isEmpty {
                Text("No folder called “\(query.trimmingCharacters(in: .whitespacesAndNewlines))”")
                    .foregroundStyle(DomTheme.muted)
                    .frame(minHeight: 44, alignment: .leading)
            }
            ForEach(found, id: \.path) { entry in
                if let folder = FolderPath(path: entry.path) {
                    row(folder, title: folder.display, isNew: false, isMade: entry.isMade)
                }
            }
            if !forRule, found.isEmpty {
                newFolderLink(name: query.trimmingCharacters(in: .whitespacesAndNewlines))
            }
        }
        .domRows()
    }

    private func newFolderLink(name: String) -> some View {
        NavigationLink {
            newFolderForm(name: name, parent: nil)
        } label: {
            Label("New folder…", systemImage: "folder.badge.plus")
                .frame(minHeight: 44)
        }
    }

    private func newFolderForm(name: String, parent: String?) -> some View {
        NewFolderForm(paths: paths, suggestion: suggestion, name: name, parent: parent) { path in
            selection = path
            dismiss()
        }
    }

    /// Case and accents folded; anything not a letter or digit splits words.
    static func words(_ text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
    }

    private func row(_ path: FolderPath, title: String, isNew: Bool, isMade: Bool = true) -> some View {
        let selected = selection == path
        return Button {
            selection = path
            dismiss()
        } label: {
            HStack {
                Label(isNew ? "New · \(title)" : title, systemImage: isNew ? "folder.badge.plus" : "folder")
                Spacer()
                if !isMade {
                    Text("Made when you file")
                        .font(.footnote)
                        .foregroundStyle(DomTheme.muted)
                }
                if selected {
                    Image(systemName: "checkmark")
                        .foregroundStyle(DomTheme.accent)
                }
            }
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .leading) {
            if canHoldSubfolder(path, isMade: isMade) {
                Button("New Subfolder", systemImage: "folder.badge.plus") { newSubfolderIn = path.path }
                    .tint(DomTheme.ink)
            }
        }
        .contextMenu {
            if canHoldSubfolder(path, isMade: isMade) {
                Button("New Subfolder", systemImage: "folder.badge.plus") { newSubfolderIn = path.path }
            }
        }
        .accessibilityLabel(path.components.joined(separator: ", ") + (isNew ? ". New \(model.placement.newKind(of: path).noun)" : "") + (isMade ? "" : ". Made when you file"))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// A folder on disk, not yet 3 levels deep. Not for a rule, which never makes folders.
    private func canHoldSubfolder(_ path: FolderPath, isMade: Bool) -> Bool {
        !forRule && isMade && paths.contains(path.path) && path.depth < FolderPath.maxDepth
    }
}

/// A name and the folder it goes inside; prefilled with Dom Sorter's new name when there is one.
private struct NewFolderForm: View {
    @Environment(AppModel.self) private var model
    let paths: [String]
    let choose: (FolderPath) -> Void
    @State private var name: String
    @State private var parent: String

    /// `name`, when not empty, is what the owner typed in the search field; `parent`, when set, the row it was asked from.
    init(paths: [String], suggestion: (path: FolderPath, isNew: Bool)?, name: String, parent: String?, choose: @escaping (FolderPath) -> Void) {
        self.paths = paths
        self.choose = choose
        let new = suggestion.flatMap { $0.isNew && $0.path.depth > 1 ? $0.path : nil }
        _name = State(initialValue: name.isEmpty ? new?.name ?? "" : name)
        _parent = State(initialValue: parent ?? new.map { $0.components.dropLast().joined(separator: "/") } ?? paths.first ?? "")
    }

    /// Top folders and their subfolders: a new folder can go at most 3 levels deep.
    private var parents: [String] { paths.filter { (FolderPath(path: $0)?.depth ?? FolderPath.maxDepth) < FolderPath.maxDepth } }

    private var cleanedName: String? {
        FolderPath.cleanName(name.replacingOccurrences(of: "/", with: " "))
    }

    private var path: FolderPath? {
        guard let cleanedName, let parent = FolderPath(path: parent) else { return nil }
        return parent.appending(cleanedName)
    }

    /// What a new folder inside the chosen one does: joins its topics, or is an employer.
    private var footer: String {
        if name.count > FolderPath.maxNameLength {
            return "Folder names can be up to \(FolderPath.maxNameLength) characters."
        }
        guard let parent = FolderPath(path: parent) else { return "The folder is made when you file the letter." }
        switch (parent.depth, model.topics.isEmployerArea(parent.top)) {
        case (1, true): return "A new folder in \(parent.name) is an employer. It's made when you file the letter."
        case (1, false): return "A new folder in \(parent.name) joins its topics. It's made when you file the letter."
        case (2, true): return "A new folder in \(parent.name) joins the topics for every employer. It's made when you file the letter."
        default: return "The folder is made when you file the letter."
        }
    }

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $name)
                Picker("Inside", selection: $parent) {
                    ForEach(parents, id: \.self) { path in
                        Text(FolderPath.display(of: path)).tag(path)
                    }
                }
            } footer: {
                Text(footer)
                    .foregroundStyle(DomTheme.muted)
            }
            .domRows()
        }
        .domList()
        .navigationTitle("New Folder")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Choose") {
                    if let path { choose(path) }
                }
                .disabled(path == nil)
            }
        }
    }
}
