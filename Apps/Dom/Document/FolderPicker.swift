import DomCore
import SwiftUI

/// Where a letter goes: a search field, Dom's suggestion, the folders filed into lately on this device, then the folders
/// with a ▸ that opens each one in place. Tapping a row selects it; one button at the bottom (`action`) takes it.
/// The last row of an open folder is "New folder in Car", which becomes a name field; the folder is made when a letter is filed.
/// Typing shows every folder and list topic whose path has all the words, as full paths.
/// For a rule (`forRule`) there is no suggestion and no new folder. From the Mac scheme's ＋ (`limit`) it lists only
/// the folders one level inside the folder clicked, or the top folders, since a rule there can only point down.
struct FolderPicker: View {
    /// Only the top folders, or only the folders one level inside one.
    enum Limit: Equatable {
        case top
        case inside(FolderPath)

        var parent: FolderPath? {
            if case .inside(let folder) = self { folder } else { nil }
        }
    }

    /// What the one button says: where the pick goes.
    enum Action: String {
        case choose = "Choose"
        case fileHere = "File here"
        case moveHere = "Move here"
    }

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let suggestion: (path: FolderPath, isNew: Bool)?
    @Binding var selection: FolderPath?
    let action: Action
    let forRule: Bool
    let limit: Limit?
    @State private var query = ""
    @State private var open: Set<String>
    @State private var pending: FolderPath?
    /// The folder the name field is open in, and what was typed.
    @State private var newIn: FolderPath?
    @State private var newName = ""
    /// The folder typed in the field and picked; it joins the tree until a letter is filed into it.
    @State private var created: FolderPath?
    @FocusState private var isNaming: Bool

    init(
        suggestion: (path: FolderPath, isNew: Bool)?, selection: Binding<FolderPath?>, action: Action = .choose, forRule: Bool = false,
        limit: Limit? = nil
    ) {
        self.suggestion = suggestion
        _selection = selection
        self.action = action
        self.forRule = forRule
        self.limit = limit
        let shown = forRule ? nil : suggestion?.path
        _open = State(initialValue: FolderTree.ancestors(of: [shown, selection.wrappedValue].compactMap { $0 }))
        _pending = State(initialValue: selection.wrappedValue ?? shown)
    }

    private var shownSuggestion: (path: FolderPath, isNew: Bool)? { forRule ? nil : suggestion }

    private var paths: [String] { model.library?.folderPaths ?? [] }

    /// A pick that isn't on disk or the list yet (the suggestion, a typed folder) is in the tree, made when you file.
    private var tree: FolderTree {
        let extra = [shownSuggestion?.path, selection, created].compactMap { $0 }.map(\.path)
        return FolderTree(
            folders: paths,
            unmade: model.placement.unmadeTopics().union(extra),
            itemFolders: model.library?.items.map(\.folder) ?? []
        )
    }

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

    private var canConfirm: Bool { pending != nil && pending != selection }

    private var title: String {
        if forRule { return "Go to" }
        return action == .choose ? "Folder" : "Move to"
    }

    var body: some View {
        let tree = tree
        NavigationStack {
            List {
                if let limit {
                    limited(tree, to: limit)
                } else if FolderTree.words(query).isEmpty {
                    browsing(tree)
                } else {
                    searching(tree)
                }
            }
            .domList()
            .searchable(text: $query, prompt: "Search folders")
            .navigationTitle(title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                Button(action.rawValue, action: confirm)
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(!canConfirm)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
            }
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                #if os(macOS)
                ToolbarItem(placement: .confirmationAction) {
                    Button(action.rawValue, action: confirm)
                        .disabled(!canConfirm)
                }
                #endif
            }
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 460)
        #endif
    }

    private func confirm() {
        guard let pending else { return }
        selection = pending
        dismiss()
    }

    // MARK: Browsing

    @ViewBuilder
    private func browsing(_ tree: FolderTree) -> some View {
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
                    row(path, title: path.display, isMade: paths.contains(path.path))
                }
            } header: {
                SectionHeader(title: "Recent")
            }
            .domRows()
        }
        Section {
            ForEach(tree.rows(open: open, allowsNew: !forRule)) { treeRow in
                switch treeRow {
                case .folder(let node, let isOpen, let isExpandable):
                    folderRow(node, isOpen: isOpen, isExpandable: isExpandable)
                case .newFolder(let parent):
                    newFolderRow(in: parent)
                }
            }
        } header: {
            SectionHeader(title: "Folders")
        }
        .domRows()
    }

    private func folderRow(_ node: FolderTree.Node, isOpen: Bool, isExpandable: Bool) -> some View {
        HStack(spacing: 0) {
            if isExpandable {
                Button {
                    toggle(node.id)
                } label: {
                    Image(systemName: isOpen ? "chevron.down" : "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(DomTheme.muted)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isOpen ? "Close \(node.path.name)" : "Open \(node.path.name)")
                .accessibilityIdentifier("disclose-\(node.id)")
            } else {
                Color.clear.frame(width: 44, height: 44).accessibilityHidden(true)
            }
            row(node.path, title: node.path.name, isMade: node.isMade, count: node.count)
        }
        .padding(.leading, CGFloat(node.path.depth - 1) * 20)
    }

    @ViewBuilder
    private func newFolderRow(in parent: FolderPath) -> some View {
        let indent = CGFloat(parent.depth) * 20 + 44
        if newIn == parent {
            VStack(alignment: .leading, spacing: 4) {
                TextField("Name", text: $newName)
                    .focused($isNaming)
                    .submitLabel(.done)
                    .onSubmit { addNew(in: parent) }
                    .frame(minHeight: 44)
                    .task { isNaming = true }
                    .onChange(of: isNaming) { if !isNaming, newName.isEmpty { newIn = nil } }
                Text(newFolderNote(in: parent))
                    .font(.subheadline)
                    .foregroundStyle(DomTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, indent)
        } else {
            Button {
                newName = ""
                newIn = parent
            } label: {
                Label("New folder in \(parent.name)", systemImage: "plus")
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .padding(.leading, indent)
            .accessibilityLabel("New folder in \(parent.components.joined(separator: ", "))")
            .accessibilityIdentifier("new-folder-in-\(parent.path)")
        }
    }

    /// What a new folder inside `parent` does: joins its topics, or is an employer; too long names say so.
    private func newFolderNote(in parent: FolderPath) -> String {
        if newName.count > FolderPath.maxNameLength {
            return "Folder names can be up to \(FolderPath.maxNameLength) characters."
        }
        switch (parent.depth, model.topics.isEmployerArea(parent.top)) {
        case (1, true): return "A new folder in \(parent.name) is an employer. It's made when you file the letter."
        case (1, false): return "A new folder in \(parent.name) joins its topics. It's made when you file the letter."
        case (2, true): return "A new folder in \(parent.name) joins the topics for every employer. It's made when you file the letter."
        default: return "The folder is made when you file the letter."
        }
    }

    private func addNew(in parent: FolderPath) {
        guard let name = FolderPath.cleanName(newName.replacingOccurrences(of: "/", with: " ")),
              let path = parent.appending(name)
        else { return }
        let placed = model.placement.place(path).path
        created = placed
        pending = placed
        newIn = nil
        newName = ""
    }

    private func toggle(_ id: String) {
        let change = { if open.contains(id) { open.remove(id) } else { open.insert(id) } }
        if reduceMotion { change() } else { withAnimation(.snappy) { change() } }
    }

    // MARK: Limited

    /// The folders one level inside, as a flat list; typing narrows it.
    private func limited(_ tree: FolderTree, to limit: Limit) -> some View {
        let children = tree.children(of: limit.parent)
        let words = FolderTree.words(query)
        let found = Set(tree.found(query).map(\.id))
        let shown = words.isEmpty ? children : children.filter { found.contains($0.id) }
        return Section {
            if shown.isEmpty {
                Text(words.isEmpty ? "No folders here yet." : "No folder called “\(query.trimmingCharacters(in: .whitespacesAndNewlines))”")
                    .foregroundStyle(DomTheme.muted)
                    .frame(minHeight: 44, alignment: .leading)
            }
            ForEach(shown) { node in
                row(node.path, title: node.path.name, isMade: node.isMade, count: node.count)
            }
        } header: {
            SectionHeader(title: limit.parent.map { "Folders in \($0.name)" } ?? "Top folders")
        }
        .domRows()
    }

    // MARK: Searching

    @ViewBuilder
    private func searching(_ tree: FolderTree) -> some View {
        let found = tree.found(query)
        Section {
            if found.isEmpty {
                Text("No folder called “\(query.trimmingCharacters(in: .whitespacesAndNewlines))”")
                    .foregroundStyle(DomTheme.muted)
                    .frame(minHeight: 44, alignment: .leading)
            }
            ForEach(found) { node in
                row(node.path, title: node.path.display, isMade: node.isMade, count: node.count)
            }
        }
        .domRows()
    }

    // MARK: Rows

    private func row(_ path: FolderPath, title: String, isNew: Bool = false, isMade: Bool = true, count: Int? = nil) -> some View {
        let selected = pending == path
        return Button {
            pending = path
        } label: {
            HStack(spacing: 8) {
                Label(isNew ? "New · \(title)" : title, systemImage: isNew ? "folder.badge.plus" : "folder")
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                if !isMade {
                    Text("Made when you file")
                        .font(.footnote)
                        .foregroundStyle(DomTheme.muted)
                } else if let count {
                    Text(count, format: .number)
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
        .accessibilityLabel(path.components.joined(separator: ", ") + (isNew ? ". New \(model.placement.newKind(of: path).noun)" : "") + (isMade ? "" : ". Made when you file"))
        .accessibilityValue(count.map { $0 == 1 ? "1 letter" : "\($0) letters" } ?? "")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
