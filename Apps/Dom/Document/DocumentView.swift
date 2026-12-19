import DomCore
import SwiftUI

/// One letter: the summary card, its labels, the pages, the details Dom read (editable), and where it goes.
/// While editing, the card and labels give way to the fields and the pages stay in view, smaller.
/// From 720 pt wide (a Mac detail column, the iPhone Duo open), the pages fill the right and the rest scrolls on the left.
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
    @State private var isExplaining = false
    @State private var size: CGSize = .zero

    /// The width from which the pages sit beside the card.
    static let wideWidth: CGFloat = 720

    var body: some View {
        if let item = model.library?.item(for: id), let details = item.details {
            let folder = chosenFolder.map(model.placement.place) ?? model.placement.suggestion(for: item)
            layout(item: item, details: details, folder: folder)
                .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
                .explainSheet(isPresented: $isExplaining, details: details)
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
                    isExplaining = false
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
                if details.forYou == .asking {
                    Section { AddresseeCard(details: details).padding(.vertical, 8) }
                        .domRows()
                } else if let line = AddresseeCard.forLine(details) {
                    Section {
                        Text(line)
                            .font(.subheadline)
                            .foregroundStyle(DomTheme.muted)
                            .frame(minHeight: 44, alignment: .leading)
                            .accessibilityIdentifier("for-line")
                    }
                    .domRows()
                }
                ExplainSection(details: details, isShowing: $isExplaining)
                if let question = NumberQuestion(details: details, cards: model.cards) {
                    Section { NumberQuestionCard(question: question) }
                        .domRows()
                }
                if let labels = details.labels, !labels.isEmpty {
                    LabelsSection(item: item, labels: labels)
                }
            }
            if showsPages {
                Section {
                    PagesView(item: item, maxHeight: size.height * 0.7, compact: edit != nil)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
            }
            if edit == nil, details.state != .reading {
                ReadFieldsSection(item: item, details: details)
            }
            DetailsSection(details: details, edit: $edit)
            if edit == nil {
                PaymentSection(details: details)
            }
            if edit != nil {
                ToDoSection(edit: $edit)
            } else {
                LetterCardSection(item: item, details: details)
            }
            FilingSection(
                item: item, details: details, edit: edit, chosenFolder: $chosenFolder, folder: folder, isFiling: isFiling,
                file: { file(item, in: folder) },
                move: { move(item, to: $0) }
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
                        .disabled(!canReadAgain(details) || isAsking)
                    if details.forYou == .no {
                        Button("It's for me", systemImage: "person.crop.circle.badge.checkmark") {
                            Task { await model.details.answerForYou(.yes, for: details.id) }
                        }
                    }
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
            canReadAgain: canReadAgain(details) && !isAsking && edit == nil,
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

    /// Not while it is first being read or a request is already waiting for the Mac, unless that has taken 15 minutes.
    private func canReadAgain(_ details: DocumentDetails) -> Bool {
        ReadAgainStatus.canAsk(details, heartbeat: model.heartbeat, now: .now)
    }

    private func readAgain(_ id: DocumentID) {
        isAsking = true
        Task {
            await model.details.readAgain(id)
            isAsking = false
        }
    }

    /// An Inbox letter is filed there; picking the folder it is already in moves nothing.
    private func move(_ item: LibraryItem, to path: FolderPath) {
        if item.folder == DomFolder.inboxName { return file(item, in: model.placement.place(path)) }
        guard !isFiling, model.placement.place(path).path.path.caseInsensitiveCompare(item.folder) != .orderedSame else { return }
        isFiling = true
        Task {
            await model.filing.move(item, to: path)
            isFiling = false
        }
    }

    /// The card and the fields swap smoothly; a plain change under Reduce Motion.
    private func swap(to edit: DetailsEdit?) {
        withAnimation(reduceMotion ? nil : .smooth) { self.edit = edit }
    }
}

/// Which card the letter filled ("Filled VW Golf › Insurance ›", opening the card at that section), or its
/// "New car: …?" question while it waits for the owner. Nothing for a letter that filled no card.
private struct LetterCardSection: View {
    @Environment(AppModel.self) private var model
    let item: LibraryItem
    let details: DocumentDetails

    var body: some View {
        if let filled = model.filledCard(by: details.id) {
            Section {
                Button {
                    model.navigation.show(.card(filled.card.id, slot: filled.slot.id))
                } label: {
                    HStack(spacing: 8) {
                        Text("Filled \(filled.card.shortTitle) › \(filled.slot.heading)")
                            .foregroundStyle(DomTheme.ink)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(DomTheme.muted)
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the card.")
                .accessibilityIdentifier("filled-card")
            }
            .domRows()
        } else if let question = details.cardQuestion, let top = FolderPath(path: item.folder)?.top {
            let home = model.cardsHome(top)
            if let asked = home.questions.first(where: { $0.id == question.group }) {
                Section { CardQuestionView(question: asked, choices: home.choices).padding(.vertical, 8) }
                    .domRows()
            }
        }
    }
}
