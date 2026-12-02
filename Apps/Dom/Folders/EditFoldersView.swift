import DomCore
import SwiftUI

/// Add a folder, or rename one after a confirmation that says what moves with it. Folders are never deleted here.
struct EditFoldersView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var isAdding = false
    @State private var renaming: String?
    @State private var confirming: Rename?
    @State private var problem: Problem?
    @State private var isWorking = false

    private struct Rename {
        let from: String
        let to: String
    }

    private struct Problem {
        let title: String
        let message: String
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(model.library?.folderNames ?? [], id: \.self) { folder in
                        Button {
                            name = folder
                            renaming = folder
                        } label: {
                            LabeledContent {
                                Image(systemName: "pencil")
                                    .foregroundStyle(DomTheme.muted)
                            } label: {
                                Label(folder, systemImage: "folder")
                            }
                            .frame(minHeight: 44)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Rename \(folder)")
                    }
                } footer: {
                    Text("Renaming a folder renames it in iCloud Drive too. Its documents stay inside.")
                        .foregroundStyle(DomTheme.muted)
                }
                .domRows()
                Section {
                    Button {
                        name = ""
                        isAdding = true
                    } label: {
                        Label("Add Folder", systemImage: "folder.badge.plus")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(DomTheme.ink)
                            .frame(minHeight: 44)
                    }
                }
                .domRows()
            }
            .domList()
            .disabled(isWorking)
            .navigationTitle("Edit Folders")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .alert("New folder", isPresented: $isAdding) {
                TextField("Name", text: $name)
                Button("Add Folder") { add() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("A folder for one part of your life, such as Pets or Travel.")
            }
            .alert(
                "Rename \(renaming ?? "")",
                isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } }),
                presenting: renaming
            ) { from in
                TextField("Name", text: $name)
                Button("Next") {
                    let to = FileNamer.clean(name)
                    if to.isEmpty {
                        problem = Problem(title: "Couldn't rename the folder", message: "Type a name for the folder.")
                    } else if to != from {
                        confirming = Rename(from: from, to: to)
                    }
                }
                Button("Cancel", role: .cancel) {}
            }
            .confirmationDialog(
                confirming.map { "Rename “\($0.from)” to “\($0.to)”?" } ?? "",
                isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }),
                titleVisibility: .visible,
                presenting: confirming
            ) { rename in
                Button("Rename Folder") { perform(rename) }
                Button("Cancel", role: .cancel) {}
            } message: { rename in
                Text(confirmation(for: rename))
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
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 420)
        #endif
    }

    private func confirmation(for rename: Rename) -> String {
        let count = model.library?.items(under: rename.from).count ?? 0
        let documents = count == 1 ? "its 1 document" : "its \(count) documents"
        return "The folder in iCloud Drive › Documents › \(Flavor.current.folderName) gets the new name, and \(documents) move with it. Nothing is deleted."
    }

    private func add() {
        isWorking = true
        Task {
            if let message = await model.organize.addFolder(name) {
                problem = Problem(title: "Couldn't add the folder", message: message)
            }
            isWorking = false
        }
    }

    private func perform(_ rename: Rename) {
        isWorking = true
        Task {
            if let message = await model.organize.renameFolder(rename.from, to: rename.to) {
                problem = Problem(title: "Couldn't rename the folder", message: message)
            }
            isWorking = false
        }
    }
}
