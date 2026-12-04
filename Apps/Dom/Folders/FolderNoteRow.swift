import DomCore
import SwiftUI

/// A folder a note can be written for: its key in `topics.json`, the name the sheet speaks of, and whether the note is
/// shared (a work topic's note holds in every employer folder).
struct NoteTarget: Identifiable {
    let key: String
    let name: String
    let isShared: Bool

    var id: String { key }

    /// The folder at `path` when it can have a note; for a work topic, the note shared by every employer.
    init?(path: FolderPath, topics: TopicList, folders: [String]) {
        guard let key = topics.noteKey(for: path), topics.canHaveNote(path, folders: folders) else { return nil }
        self.key = key
        isShared = path.depth == 3
        name = isShared ? "\(path.name) in every employer" : path.display
    }

    init(area: String) {
        key = area
        name = area
        isShared = false
    }

    init(topic: String, in area: String, topics: TopicList) {
        key = topics.noteKey(topic: topic, in: area)
        isShared = topics.isEmployerArea(area)
        name = isShared ? "\(topic) in every employer" : "\(area) › \(topic)"
    }
}

extension AppModel {
    /// The note a folder home can show, `nil` for a folder that can't have one.
    func noteTarget(_ path: String) -> NoteTarget? {
        FolderPath(path: path).flatMap { NoteTarget(path: $0, topics: topics, folders: library?.folderPaths ?? []) }
    }
}

/// "What's in here" at the top of a folder home: the owner's note, or "Add a note".
struct FolderNoteRow: View {
    @Environment(AppModel.self) private var model
    @ScaledMetric(relativeTo: .body) private var padding: CGFloat = 20
    @State private var editing: NoteTarget?
    let target: NoteTarget

    var body: some View {
        let note = model.topics.note(forKey: target.key)
        VStack(alignment: .leading, spacing: 4) {
            Text("What's in here")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(DomTheme.ink)
                .accessibilityAddTraits(.isHeader)
            if let note {
                Text(note)
                    .font(.body)
                    .foregroundStyle(DomTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("folder-note-text")
            }
            if target.isShared {
                Text("For \(target.name)")
                    .font(.footnote)
                    .foregroundStyle(DomTheme.muted)
            }
            Button(note == nil ? "Add a note" : "Edit") { editing = target }
                .buttonStyle(.plain)
                .font(.body.weight(.semibold))
                .foregroundStyle(note == nil ? DomTheme.muted : DomTheme.ink)
                .frame(minHeight: 44, alignment: .leading)
                .contentShape(.rect)
                .accessibilityLabel(note == nil ? "Add a note" : "Edit note")
                .accessibilityIdentifier("folder-note-edit")
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DomTheme.surface, in: .rect(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("folder-note")
        .sheet(item: $editing) { FolderNoteEditor(target: $0) }
    }
}

/// One sheet to type, change or clear a note: a field, what it is for, the characters left from 120, Cancel and Save.
struct FolderNoteEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var text: String
    @State private var isSaving = false
    @State private var problem: String?
    let target: NoteTarget

    init(target: NoteTarget) {
        self.target = target
        _text = State(initialValue: "")
    }

    private static let countFrom = 120

    private var saved: String { model.topics.note(forKey: target.key) ?? "" }
    private var cleaned: String { TopicList.cleanNote(text) }
    private var left: Int { TopicList.maxNoteLength - text.count }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("What's in here", text: $text, prompt: Text("For example: All car insurance, also breakdown cover"))
                        .accessibilityLabel("What's in here")
                        .accessibilityIdentifier("folder-note-field")
                        .submitLabel(.done)
                        .onSubmit(save)
                        .frame(minHeight: 44)
                        .onChange(of: text) { _, new in
                            if new.count > TopicList.maxNoteLength { text = String(new.prefix(TopicList.maxNoteLength)) }
                        }
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(Flavor.current.appName) reads this when it sorts letters into \(target.name).")
                            .foregroundStyle(DomTheme.muted)
                        if text.count >= Self.countFrom {
                            Text("\(left) left")
                                .foregroundStyle(DomTheme.muted)
                                .monospacedDigit()
                                .accessibilityIdentifier("folder-note-count")
                        }
                    }
                }
                .domRows()
            }
            .domList()
            .disabled(isSaving)
            .navigationTitle("What's in here")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .accessibilityIdentifier("folder-note-cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(cleaned == saved || isSaving)
                        .accessibilityIdentifier("folder-note-save")
                }
            }
            .alert(
                "Couldn't save the note",
                isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } }),
                presenting: problem
            ) { _ in
                Button("OK", role: .cancel) {}
            } message: { problem in
                Text(problem)
            }
        }
        .onAppear { text = saved }
        .presentationDetents([.medium])
        #if os(macOS)
        .frame(minWidth: 400, minHeight: 240)
        #endif
    }

    private func save() {
        guard cleaned != saved, !isSaving else { return }
        isSaving = true
        Task {
            if let message = await model.organize.saveNote(text, forKey: target.key) {
                problem = message
            } else {
                dismiss()
            }
            isSaving = false
        }
    }
}
