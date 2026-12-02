import DomCore
import SwiftUI

/// One letter: the summary card, its labels, the pages, the details Dom read (editable), and where it goes.
/// While editing, the card and labels give way to the fields and the pages stay in view, smaller.
/// On the Mac, from a detail column 720 pt wide, the pages fill the right and the rest scrolls on the left.
struct DocumentView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let id: DocumentID
    @State private var edit: DetailsEdit?
    @State private var isSaving = false
    @State private var isOpening = false
    @State private var openFailed = false
    @State private var chosenFolder: FolderPath?
    @State private var isFiling = false
    @State private var isAsking = false
    @State private var size: CGSize = .zero

    /// The Mac detail width from which the pages sit beside the card.
    static let wideWidth: CGFloat = 720

    var body: some View {
        if let item = model.library?.item(for: id), let details = item.details {
            let folder = chosenFolder.map(model.placement.place) ?? model.placement.suggestion(for: item)
            layout(item: item, details: details, folder: folder)
                .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
                .navigationTitle(InboxRow.title(of: item))
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .navigationBarBackButtonHidden(edit != nil)
                .toolbar { toolbar(item: item, details: details, folder: folder) }
                #if os(macOS)
                .focusedSceneValue(\.letter, commands(item: item, details: details, folder: folder))
                #endif
                .disabled(isSaving)
                .onChange(of: id) {
                    openFailed = false
                    chosenFolder = nil
                }
        } else if model.load == .loaded {
            ContentUnavailableView(
                "Letter not found",
                systemImage: "doc.questionmark",
                description: Text("It isn't in your \(Flavor.current.folderName) folder any more, or iCloud hasn't brought it to this device yet.")
            )
            .domScreen()
        } else {
            ProgressView()
                .domScreen()
        }
    }

    @ViewBuilder
    private func layout(item: LibraryItem, details: DocumentDetails, folder: (path: FolderPath, isNew: Bool)?) -> some View {
        #if os(macOS)
        if size == .zero {
            // One empty frame while the column is measured, so the letter doesn't jump from narrow to wide.
            DomTheme.paper
        } else if size.width >= Self.wideWidth {
            HStack(spacing: 0) {
                form(item: item, details: details, folder: folder, showsPages: false)
                    .frame(width: min(420, size.width / 2))
                PagesView(item: item, fillsHeight: true)
                    .padding(.vertical, 12)
                    .padding(.trailing, 24)
            }
            .background(DomTheme.paper)
        } else {
            form(item: item, details: details, folder: folder, showsPages: true)
        }
        #else
        form(item: item, details: details, folder: folder, showsPages: true)
        #endif
    }

    private func form(item: LibraryItem, details: DocumentDetails, folder: (path: FolderPath, isNew: Bool)?, showsPages: Bool) -> some View {
        Form {
            if openFailed {
                Section {
                    Label {
                        Text(OpenPDF.failure).foregroundStyle(DomTheme.ink)
                    } icon: {
                        Image(systemName: "exclamationmark.circle").foregroundStyle(DomTheme.error)
                    }
                }
                .domRows()
            }
            if edit == nil {
                Section {
                    SummaryCard(item: item, details: details)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(DomTheme.paper)
                }
                if let labels = details.labels, !labels.isEmpty {
                    LabelsSection(item: item, labels: labels)
                }
                if let old = model.replacementSuggestion(for: item) {
                    Section { ReplacementPrompt(item: item, old: old) }.domRows()
                }
            }
            if showsPages {
                Section {
                    PagesView(item: item, maxHeight: size.height * 0.7, compact: edit != nil)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
            }
            DetailsSection(details: details, edit: $edit)
            if edit != nil {
                ToDoSection(edit: $edit)
                FactsEditor(details: details, edit: $edit)
            } else {
                FactsSection(details: details)
            }
            FilingSection(
                item: item, details: details, edit: edit, chosenFolder: $chosenFolder, folder: folder, isFiling: isFiling,
                file: { file(item, in: folder) },
                move: { move(item) }
            )
        }
        #if os(macOS)
        .formStyle(.grouped)
        #endif
        .domList()
    }

    @ToolbarContentBuilder
    private func toolbar(item: LibraryItem, details: DocumentDetails, folder: (path: FolderPath, isNew: Bool)?) -> some ToolbarContent {
        if let current = edit {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { swap(to: nil) }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { done(current, details: details, item: item) }
                    #if os(iOS)
                    .keyboardShortcut(.return, modifiers: .command)
                    #endif
            }
        } else {
            ToolbarItem(placement: .primaryAction) {
                Button("Open PDF", systemImage: Self.openSymbol) { open(item, id: details.id) }
                    .disabled(item.isPlaceholder || isOpening)
                    .help("Opens a copy, so the original stays as it is.")
            }
            ToolbarItem(placement: .primaryAction) {
                Button("Edit") { swap(to: DetailsEdit(details)) }
            }
            ToolbarItem(placement: .primaryAction) {
                Menu("More", systemImage: "ellipsis") {
                    Button("Read again", systemImage: "arrow.clockwise") { readAgain(details.id) }
                        .disabled(!Self.canReadAgain(details) || isAsking)
                }
            }
            #if os(macOS)
            if item.folder == DomFolder.inboxName {
                ToolbarItem(placement: .primaryAction) {
                    Button(FilingSection.fileTitle(folder, model: model)) { file(item, in: folder) }
                        .disabled(folder == nil || isFiling)
                }
            }
            #endif
        }
    }

    #if os(macOS)
    /// The Letter menu's Open PDF (⌘O), Edit, File (⌘↩), and Cancel and Done (⌘↩) while editing.
    private func commands(item: LibraryItem, details: DocumentDetails, folder: (path: FolderPath, isNew: Bool)?) -> LetterCommands {
        LetterCommands(
            isEditing: edit != nil,
            canOpen: !item.isPlaceholder && !isOpening && edit == nil,
            open: { open(item, id: details.id) },
            edit: { swap(to: DetailsEdit(details)) },
            cancel: { swap(to: nil) },
            done: { if let edit { done(edit, details: details, item: item) } },
            fileTitle: item.folder == DomFolder.inboxName ? FilingSection.fileTitle(folder, model: model) : nil,
            canFile: folder != nil && !isFiling && edit == nil,
            file: { file(item, in: folder) },
            canReadAgain: Self.canReadAgain(details) && !isAsking && edit == nil,
            readAgain: { readAgain(details.id) }
        )
    }
    #endif

    private static var openSymbol: String {
        #if os(macOS)
        "arrow.up.forward.app"
        #else
        "arrow.up.left.and.arrow.down.right"
        #endif
    }

    private func open(_ item: LibraryItem, id: DocumentID) {
        isOpening = true
        Task {
            let opened = await OpenPDF.open(item.url, id: id)
            openFailed = !opened
            if !opened { AccessibilityNotification.Announcement(OpenPDF.failure).post() }
            isOpening = false
        }
    }

    private func done(_ current: DetailsEdit, details: DocumentDetails, item: LibraryItem) {
        isSaving = true
        Task {
            if current != DetailsEdit(details) {
                await model.details.save(current, for: item)
            }
            swap(to: nil)
            isSaving = false
        }
    }

    private func file(_ item: LibraryItem, in folder: (path: FolderPath, isNew: Bool)?) {
        guard let folder, !isFiling else { return }
        isFiling = true
        Task {
            if await model.filing.file(item, in: folder.path) {
                model.navigation.closeDocument()
            }
            isFiling = false
        }
    }

    /// Not while it is first being read or a request is already waiting for the Mac.
    static func canReadAgain(_ details: DocumentDetails) -> Bool {
        details.state != .reading && details.readAgain == nil
    }

    private func readAgain(_ id: DocumentID) {
        isAsking = true
        Task {
            await model.details.readAgain(id)
            isAsking = false
        }
    }

    private func move(_ item: LibraryItem) {
        guard let suggestion = model.placement.moveSuggestion(for: item), !isFiling else { return }
        isFiling = true
        Task {
            await model.filing.move(item, to: suggestion.path)
            isFiling = false
        }
    }

    /// The card and the fields swap smoothly; a plain change under Reduce Motion.
    private func swap(to edit: DetailsEdit?) {
        withAnimation(reduceMotion ? nil : .smooth) { self.edit = edit }
    }
}
