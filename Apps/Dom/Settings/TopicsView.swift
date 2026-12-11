import DomCore
import SwiftUI

/// One top folder's topics (Work's are the topics for every employer), each made or not, with Add topic…, and Rename
/// and Remove on each topic. Adding writes only the list; the folder is made when a letter is filed into it. Renaming
/// renames the made folders too, saying so in the rename alert; removing stops the suggestion and leaves the folders and letters.
struct TopicsView: View {
    @Environment(AppModel.self) private var model
    let area: String
    @State private var isAdding = false
    @State private var name = ""
    @State private var renaming: String?
    @State private var confirmingRemove: String?
    @State private var problem: Problem?
    @State private var notice: Notice?
    @State private var isWorking = false
    @State private var editingNote: NoteTarget?

    private struct Problem {
        let title: String
        let message: String
    }

    private var isEmployerArea: Bool { model.topics.isEmployerArea(area) }
    private var topics: [String] { model.topics(ofArea: area) }

    var body: some View {
        List {
            Section {
                noteField
            } footer: {
                Text("\(Flavor.current.appName) reads this when it sorts letters into \(area).")
                    .foregroundStyle(DomTheme.muted)
            }
            .domRows()
            Section {
                if topics.isEmpty {
                    Text("No topics yet.")
                        .foregroundStyle(DomTheme.muted)
                        .frame(minHeight: 44, alignment: .leading)
                    if model.topics.offersCompanyTopics(area) {
                        CompanyTopicsRow(area: area) { notice = $0 }
                    }
                }
                ForEach(topics, id: \.self) { topic in
                    row(topic)
                }
                Button {
                    name = ""
                    isAdding = true
                } label: {
                    Label("Add topic…", systemImage: "plus")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(DomTheme.ink)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            } footer: {
                Text(isEmployerArea
                    ? "Every employer folder in \(area) has these topics. A topic's folder is made when you file a letter into it."
                    : "Dom suggests these for letters that belong in \(area). A topic's folder is made when you file a letter into it.")
                    .foregroundStyle(DomTheme.muted)
            }
            .domRows()
        }
        .domList()
        .disabled(isWorking)
        .sheet(item: $editingNote) { FolderNoteEditor(target: $0) }
        .navigationTitle(area)
        .alert("New topic", isPresented: $isAdding) {
            TextField("Name", text: $name)
            Button("Add Topic", action: add)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(isEmployerArea ? "Every employer in \(area) gets it." : "A new topic in \(area), such as Parking.")
        }
        .alert(
            "Rename \(renaming ?? "")",
            isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } }),
            presenting: renaming
        ) { from in
            TextField("Name", text: $name)
            Button("Rename") { rename(from) }
            Button("Cancel", role: .cancel) {}
        } message: { from in
            if let message = renameMessage(from) {
                Text(message)
            }
        }
        .confirmationDialog(
            confirmingRemove.map { "Stop suggesting \($0)?" } ?? "",
            isPresented: Binding(get: { confirmingRemove != nil }, set: { if !$0 { confirmingRemove = nil } }),
            titleVisibility: .visible,
            presenting: confirmingRemove
        ) { topic in
            Button("Stop Suggesting") { remove(topic) }
            Button("Cancel", role: .cancel) {}
        } message: { topic in
            Text(removeMessage(topic))
        }
        .alert(
            problem?.title ?? "",
            isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } }),
            presenting: problem
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { problem in
            Text(problem.message)
        }
        .alert(
            notice?.title ?? "",
            isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } }),
            presenting: notice
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { notice in
            Text(notice.message)
        }
        .sensoryFeedback(trigger: notice?.id) { _, _ in notice.map { $0.isGood ? .success : .warning } }
    }

    private var noteField: some View {
        let target = NoteTarget(area: area)
        let note = model.topics.note(forKey: target.key)
        return Button {
            editingNote = target
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text("What's in here").foregroundStyle(DomTheme.ink)
                Text(note ?? "Add a note")
                    .font(.subheadline)
                    .foregroundStyle(DomTheme.muted)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("What's in here")
        .accessibilityValue(note ?? "No note")
        .accessibilityHint("Edits the note.")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("area-note")
    }

    private func row(_ topic: String) -> some View {
        let target = NoteTarget(topic: topic, in: area, topics: model.topics)
        let note = model.topics.note(forKey: target.key)
        return LabeledContent {
            Text(madeFolders(topic).isEmpty ? "Not made yet" : "Made")
                .foregroundStyle(DomTheme.muted)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Image(systemName: "folder")
                        .accessibilityHidden(true)
                    Text(topic)
                }
                .foregroundStyle(DomTheme.ink)
                if let note {
                    Text(note)
                        .font(.subheadline)
                        .foregroundStyle(DomTheme.muted)
                        .accessibilityIdentifier("topic-note-\(topic)")
                }
            }
        }
        .frame(minHeight: 44)
        .contentShape(.rect)
        .contextMenu {
            Button("Edit note…", systemImage: "text.alignleft") { editingNote = target }
            Button("Rename…", systemImage: "pencil") { startRename(topic) }
            Button("Remove", systemImage: "minus.circle") { askRemove(topic) }
        }
        #if os(iOS)
        .swipeActions {
            Button("Remove") { askRemove(topic) }
            Button("Rename") { startRename(topic) }
        }
        #endif
        .accessibilityActions {
            Button("Edit note") { editingNote = target }
            Button("Rename") { startRename(topic) }
            Button("Remove") { askRemove(topic) }
        }
    }

    /// Where the topic is made: its folder in the area, or for Work its folder in each employer folder.
    private func madeFolders(_ topic: String) -> [FolderPath] {
        let paths = model.library?.folderPaths ?? []
        let parents: [FolderPath] = isEmployerArea
            ? paths.compactMap(FolderPath.init(path:)).filter { $0.depth == 2 && $0.top.caseInsensitiveCompare(area) == .orderedSame }
            : FolderPath([area]).map { [$0] } ?? []
        return parents.compactMap { parent in
            parent.appending(topic).map { $0.matched(in: paths) }.flatMap { paths.contains($0.path) ? $0 : nil }
        }
    }

    private func letterCount(_ folders: [FolderPath]) -> Int {
        folders.reduce(0) { $0 + (model.library?.items(under: $1.path).count ?? 0) }
    }

    private static func letters(_ count: Int) -> String {
        count == 1 ? "1 letter" : "\(count) letters"
    }

    // MARK: Rename

    private func startRename(_ topic: String) {
        name = topic
        renaming = topic
    }

    /// "The folder and its 4 letters move with it." Nothing for a topic whose folder isn't made yet.
    private func renameMessage(_ topic: String) -> String? {
        let folders = madeFolders(topic)
        guard !folders.isEmpty else { return nil }
        let count = letterCount(folders)
        if folders.count > 1 { return "Its \(folders.count) folders get the new name, and \(Self.letters(count)) move with them." }
        return count == 0 ? "Its folder gets the new name too." : "The folder and its \(Self.letters(count)) move with it."
    }

    /// A name that can't be a folder still goes to the rename, which says why.
    private func rename(_ from: String) {
        let to = FolderPath.cleanName(name) ?? name
        guard to.caseInsensitiveCompare(from) != .orderedSame else { return }
        isWorking = true
        Task {
            if let message = await model.organize.renameTopic(from, in: area, to: to) {
                problem = Problem(title: "Couldn't rename \(from)", message: message)
            }
            isWorking = false
        }
    }

    // MARK: Remove

    /// A topic without a made folder is removed at once; one with folders asks first.
    private func askRemove(_ topic: String) {
        if madeFolders(topic).isEmpty {
            remove(topic)
        } else {
            confirmingRemove = topic
        }
    }

    /// "The folder Car › Fines stays with its 3 letters."
    private func removeMessage(_ topic: String) -> String {
        let folders = madeFolders(topic)
        let count = letterCount(folders)
        if folders.count > 1 { return "Its \(folders.count) folders in \(area) stay with their \(Self.letters(count))." }
        let folder = folders.first?.display ?? topic
        return count == 0 ? "The folder \(folder) stays." : "The folder \(folder) stays with its \(Self.letters(count))."
    }

    private func remove(_ topic: String) {
        isWorking = true
        Task {
            if let message = await model.organize.removeTopic(topic, from: area) {
                problem = Problem(title: "Couldn't remove \(topic)", message: message)
            }
            isWorking = false
        }
    }

    // MARK: Add

    private func add() {
        isWorking = true
        Task {
            if let message = await model.organize.addTopic(name, to: area) {
                problem = Problem(title: "Couldn't add the topic", message: message)
            }
            isWorking = false
        }
    }
}
