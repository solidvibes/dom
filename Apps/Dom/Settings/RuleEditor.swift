import DomCore
import SwiftUI

/// A rule being added or changed in Settings.
struct RuleDraft: Identifiable {
    let id: String
    let isNew: Bool
    var kind: SortingRule.Kind
    var name: String
    var folder: FolderPath?

    init() {
        id = UUID().uuidString
        isNew = true
        kind = .from
        name = ""
    }

    /// Only a From or To door (`SortingRule.fromOrTo`) is edited here.
    init(_ rule: SortingRule) {
        id = rule.id
        isNew = false
        kind = rule.fromOrTo?.kind ?? .from
        name = rule.fromOrTo?.name ?? ""
        folder = rule.folder
    }

    /// `nil` until there is a folder and a name a rule can fit (at least 2 letters or digits).
    var rule: SortingRule? {
        guard let folder else { return nil }
        let rule = SortingRule(id: id, kind: kind, name: name, folder: folder)
        return rule.fits(rule.fromOrTo?.name) ? rule : nil
    }
}

/// From or To, the name, and the folder: letters from (or to) that name get the folder as their suggestion.
struct RuleEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var draft: RuleDraft
    @State private var choosingFolder = false
    @State private var isSaving = false
    @State private var problem: String?

    init(draft: RuleDraft) {
        _draft = State(initialValue: draft)
    }

    /// Same as a rule's own check: fewer than 2 letters or digits never fits a letter.
    private var nameIsTooShort: Bool {
        let name = SortingRule.cleanName(draft.name)
        return !name.isEmpty && name.filter { $0.isLetter || $0.isNumber }.count < 2
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Kind", selection: $draft.kind) {
                        Text("From").tag(SortingRule.Kind.from)
                        Text("To").tag(SortingRule.Kind.to)
                    }
                    .pickerStyle(.segmented)
                    .frame(minHeight: 44)
                    LabeledContent {
                        TextField("Name", text: $draft.name, prompt: Text(draft.kind == .from ? "Sender" : "Name on the address"))
                            .accessibilityLabel("Name")
                            .multilineTextAlignment(.trailing)
                            .autocorrectionDisabled()
                    } label: {
                        Text("Name")
                    }
                    .frame(minHeight: 44)
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(draft.kind == .from
                            ? "Letters whose sender has these words."
                            : "Letters addressed to these words, as written on the address.")
                            .foregroundStyle(DomTheme.muted)
                        if nameIsTooShort {
                            Label("Use at least 2 letters or numbers.", systemImage: "exclamationmark.circle")
                                .foregroundStyle(DomTheme.ink)
                        }
                    }
                }
                .domRows()
                Section {
                    Button {
                        choosingFolder = true
                    } label: {
                        LabeledContent {
                            Text(draft.folder?.display ?? "Choose")
                                .foregroundStyle(DomTheme.muted)
                                .multilineTextAlignment(.trailing)
                        } label: {
                            Label("Folder", systemImage: "folder")
                                .foregroundStyle(DomTheme.ink)
                        }
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Folder")
                    .accessibilityValue(draft.folder.map { $0.components.joined(separator: ", ") } ?? "None chosen")
                } footer: {
                    Text("The rule only sets the suggestion. Nothing is filed until you tap File.")
                        .foregroundStyle(DomTheme.muted)
                }
                .domRows()
            }
            .domList()
            .disabled(isSaving)
            .navigationTitle(draft.isNew ? "New Rule" : "Edit Rule")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(draft.rule == nil || isSaving)
                }
            }
            .sheet(isPresented: $choosingFolder) {
                FolderPicker(suggestion: nil, selection: $draft.folder, forRule: true)
            }
            .alert(
                "Couldn't save the rule",
                isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } }),
                presenting: problem
            ) { _ in
                Button("OK", role: .cancel) {}
            } message: { problem in
                Text(problem)
            }
        }
        #if os(macOS)
        .frame(minWidth: 400, minHeight: 360)
        #endif
    }

    private func save() {
        guard let rule = draft.rule else { return }
        isSaving = true
        Task {
            if let message = await model.organize.saveRule(rule) {
                problem = message
            } else {
                dismiss()
            }
            isSaving = false
        }
    }
}
