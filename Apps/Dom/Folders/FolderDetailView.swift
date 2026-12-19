import DomCore
import SwiftUI

/// One folder: a tidy-up card when it is an old folder, its cards (the folder home on the iPhone, a list on the Mac),
/// What goes here (the rules that lead into it), its subfolders, type filters from its documents, documents grouped by
/// year, your own files by name. The last subfolder row, New folder, makes one inside it at once, down to 3 levels.
struct FolderDetailView: View {
    @Environment(AppModel.self) private var model
    /// The folder path, such as `Work/Norvik GmbH`.
    let name: String
    @State private var type: String?
    @State private var isNaming = false
    @State private var newName = ""
    @State private var problem: String?
    @State private var isWorking = false
    @FocusState private var isNameFocused: Bool
    @State private var isAskingReadAgain = false
    @State private var editingRule: RuleDraft?
    @State private var isSorting = false

    private var items: [LibraryItem] { model.library?.items(in: name) ?? [] }

    var body: some View {
        let documents = items.filter { $0.details != nil }
        let shown = documents.filter { type == nil || $0.details?.type == type }
        let ownFiles = items.filter { $0.details == nil }
        let subfolders = model.library?.subfolders(of: name) ?? []
        let home = model.cardsHome(name)
        RouteList {
            if let path = FolderPath(path: name), path.depth > 1 {
                Text(path.display)
                    .font(.subheadline)
                    .foregroundStyle(DomTheme.muted)
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 4, trailing: 0))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
            ForEach(model.tidySuggestions(from: name)) { TidyCard(suggestion: $0) }
            #if os(iOS)
            FolderHomeRows(
                home: home, hasLetters: model.library?.items(under: name).contains { $0.details != nil } == true,
                isAskingReadAgain: $isAskingReadAgain
            )
            #else
            if !home.cards.isEmpty || !home.earlier.isEmpty {
                Section {
                    ForEach(home.cards + home.earlier) { thing in
                        RouteLink(.card(thing.id, slot: nil)) {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(thing.title).foregroundStyle(DomTheme.ink)
                                    if let subtitle = CardWords.subtitle(thing) {
                                        Text(subtitle).font(.subheadline).foregroundStyle(DomTheme.muted)
                                    }
                                }
                            } icon: {
                                Image(systemName: "rectangle.stack")
                            }
                        }
                        .accessibilityIdentifier("card-row-\(thing.title)")
                    }
                } header: {
                    SectionHeader(title: "Cards", count: home.cards.count + home.earlier.count)
                }
                .domRows()
            }
            #endif
            if let folder = FolderPath(path: name) {
                whatGoesHere(folder)
            }
            if !subfolders.isEmpty || canAddFolder {
                Section {
                    ForEach(subfolders, id: \.self) { path in
                        RouteLink(.folder(path)) {
                            HStack(spacing: 8) {
                                Label {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(FolderPath(path: path)?.name ?? path)
                                        if let doors = doorLine(path) {
                                            Text(doors)
                                                .font(.subheadline)
                                                .foregroundStyle(DomTheme.muted)
                                        }
                                    }
                                } icon: {
                                    Image(systemName: "folder")
                                }
                                .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 8)
                                Text(model.library?.items(under: path).count ?? 0, format: .number)
                                    .foregroundStyle(DomTheme.muted)
                                #if os(macOS)
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(DomTheme.muted)
                                    .accessibilityHidden(true)
                                #endif
                            }
                        }
                        .accessibilityIdentifier("subfolder")
                    }
                    if canAddFolder {
                        newFolderRow
                    }
                }
                .domRows()
            }
            if let folder = FolderPath(path: name), offersCompanyTopics(folder) {
                Section {
                    CompanyTopicsRow(area: folder.name) { model.notice = $0 }
                }
                .domRows()
            }
            let types = Set(documents.compactMap(\.details?.type)).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            if types.count > 1 {
                TypeFilter(types: types, selection: $type)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
            ForEach(Self.byYear(shown), id: \.year) { group in
                Section {
                    ForEach(group.items) { item in
                        RouteCard(.document(item.details!.id)) { DocumentCard(item: item) }
                    }
                } header: {
                    SectionHeader(title: String(group.year), count: group.items.count)
                }
            }
            if items.isEmpty, subfolders.isEmpty, model.load == .loaded {
                ContentUnavailableView {
                    Label("Nothing in \(title) yet", systemImage: "folder")
                } description: {
                    Text("Letters you file here show up in this list.")
                        .foregroundStyle(DomTheme.muted)
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
            if type == nil, !ownFiles.isEmpty {
                Section {
                    ForEach(ownFiles) { item in
                        OwnFileRow(item: item)
                    }
                } header: {
                    SectionHeader(title: "Your own files")
                }
            }
        }
        .refreshable { await model.refresh() }
        .sheet(item: $editingRule) { RuleSheet(draft: $0) }
        .sheet(isPresented: $isSorting) { SortFolderView() }
        .navigationTitle(title)
        .toolbar {
            if !FolderSort.letters(model.library?.items(under: name) ?? []).isEmpty {
                ToolbarItem(placement: .secondaryAction) {
                    Button("Sort this folder…", systemImage: "wand.and.sparkles") {
                        model.sort.open(name)
                        isSorting = true
                    }
                    .accessibilityIdentifier("sort-folder")
                }
            }
            #if os(iOS)
            if home.kind != nil, !home.lettersToReadAgain.isEmpty {
                ToolbarItem(placement: .secondaryAction) {
                    Button("Read folder again", systemImage: "arrow.clockwise") {
                        isAskingReadAgain = true
                    }
                    .disabled(home.readingAgain > 0)
                }
            }
            #endif
        }
        #if os(iOS)
        .readFolderAgainAlert(home, isPresented: $isAskingReadAgain, model: model)
        #endif
        .onChange(of: name) {
            type = nil
            stopNaming()
        }
    }

    // MARK: What goes here

    /// The rules that lead into this folder, in walk order, then Dom's suggested ones; "Add rule" makes a new rule here.
    /// A tap opens the rule, or a card's number its card.
    private func whatGoesHere(_ folder: FolderPath) -> some View {
        let doors = (model.rules.rules + model.cardDoors).filter { Self.isSame($0.folder, folder) }.sorted(by: SortingRule.ranks)
        let ideas = model.ruleIdeas.filter { Self.isSame($0.folder, folder) }
        return DomSection("What goes here") {
            if doors.isEmpty, ideas.isEmpty {
                Text("No rules. Letters land here when the AI picks it or you file them.")
                    .foregroundStyle(DomTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 44, alignment: .leading)
            }
            ForEach(doors) { door in
                DoorRow(door: door) {
                    if case .card(let card, let slot) = door.source {
                        model.navigation.show(.card(card, slot: slot))
                    } else {
                        editingRule = RuleDraft(door)
                    }
                }
            }
            ForEach(ideas) { idea in
                ideaRow(idea)
            }
            Button {
                editingRule = RuleDraft(folder: folder)
            } label: {
                DomRow("Add rule", systemImage: "plus.circle")
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens a new rule for letters that go into \(folder.name).")
            .accessibilityIdentifier("add-rule")
        }
    }

    /// "Has HRB 12345" over "Dom suggests · 9 letters here", with Add and No thanks.
    private func ideaRow(_ idea: RuleIdea) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(idea.rule.summary)
                    .foregroundStyle(DomTheme.ink)
                Text("Dom suggests · \(idea.count == 1 ? "1 letter" : "\(idea.count) letters") here")
                    .font(.subheadline)
                    .foregroundStyle(DomTheme.muted)
            }
            .accessibilityElement(children: .combine)
            HStack(spacing: 8) {
                Button("Add") {
                    Task {
                        if let problem = await model.filing.addIdea(idea, fromCard: false) {
                            model.notice = Notice(title: "Couldn't save the rule", message: problem)
                        }
                    }
                }
                    .buttonStyle(PrimaryButtonStyle())
                    .accessibilityLabel("Add \(idea.rule.summary)")
                Button("No thanks") { Task { await model.filing.declineIdea(idea) } }
                    .buttonStyle(SecondaryButtonStyle(onCard: true, isMain: true))
                    .accessibilityLabel("No thanks to \(idea.rule.summary)")
            }
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// A top folder an addressee rule points at, that never had topics: a company's folder.
    private func offersCompanyTopics(_ folder: FolderPath) -> Bool {
        folder.depth == 1 && model.topics.offersCompanyTopics(folder.top)
            && model.rules.rules.contains { $0.when.addressee != nil && Self.isSame($0.folder, folder) }
    }

    /// A subfolder's own rules, muted under its name: "Letters from Kestrel · letters that mention 40112993".
    private func doorLine(_ path: String) -> String? {
        guard let folder = FolderPath(path: path) else { return nil }
        let doors = (model.rules.rules + model.cardDoors).filter { Self.isSame($0.folder, folder) }.sorted(by: SortingRule.ranks)
        return doors.isEmpty ? nil : SortingRule.joined(doors)
    }

    private static func isSame(_ a: FolderPath, _ b: FolderPath) -> Bool {
        a.path.caseInsensitiveCompare(b.path) == .orderedSame
    }

    /// Folders can go 3 levels deep.
    private var canAddFolder: Bool { (FolderPath(path: name)?.depth ?? FolderPath.maxDepth) < FolderPath.maxDepth }

    @ViewBuilder
    private var newFolderRow: some View {
        if isNaming {
            VStack(alignment: .leading, spacing: 4) {
                TextField("Name", text: $newName)
                    .focused($isNameFocused)
                    .submitLabel(.done)
                    .onSubmit(addSubfolder)
                    .disabled(isWorking)
                    .frame(minHeight: 44)
                    .task { isNameFocused = true }
                    .onChange(of: isNameFocused) { if !isNameFocused, newName.isEmpty { stopNaming() } }
                    .onChange(of: newName) { problem = nil }
                if let problem {
                    Text(problem)
                        .font(.subheadline)
                        .foregroundStyle(DomTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        } else {
            Button {
                newName = ""
                isNaming = true
            } label: {
                Label("New folder", systemImage: "plus")
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("new-folder")
        }
    }

    private func stopNaming() {
        isNaming = false
        newName = ""
        problem = nil
    }

    private func addSubfolder() {
        guard !FileNamer.clean(newName).isEmpty else { return }
        isWorking = true
        Task {
            problem = await model.organize.addSubfolder(newName, in: name)
            isWorking = false
            if problem == nil { stopNaming() }
        }
    }

    private var title: String { FolderPath(path: name)?.name ?? name }

    static func byYear(_ items: [LibraryItem]) -> [(year: Int, items: [LibraryItem])] {
        let sorted = items.sorted { $0.day! > $1.day! }
        return Dictionary(grouping: sorted) { $0.day!.year }
            .sorted { $0.key > $1.key }
            .map { (year: $0.key, items: $0.value) }
    }
}

/// "All" and each type in the folder; the chosen one is filled and has a tick, so it isn't told by colour alone.
private struct TypeFilter: View {
    let types: [String]
    @Binding var selection: String?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("All", value: nil)
                ForEach(types, id: \.self) { chip($0, value: $0) }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Show")
    }

    private func chip(_ title: String, value: String?) -> some View {
        let selected = selection == value
        return Button {
            selection = value
        } label: {
            Label(title, systemImage: "checkmark")
                .labelStyle(ChipLabelStyle(showsIcon: selected))
                .font(.subheadline.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? DomTheme.onPrimary : DomTheme.ink)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(selected ? DomTheme.ink : DomTheme.surface, in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct ChipLabelStyle: LabelStyle {
    let showsIcon: Bool

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            if showsIcon { configuration.icon }
            configuration.title
        }
    }
}

/// A letter as a card: "Lichtwerke · Electricity bill" over "12 Oct 2026 · €412.00", or over `line` when given.
struct DocumentCard: View {
    let item: LibraryItem
    var line: String?

    var body: some View {
        LetterCard(title: InboxRow.title(of: item), line: line ?? Self.subtitle(of: item), thumbnail: Thumbnail(id: item.details?.id))
    }

    /// "30 Nov 2026 · €84.20 · To pay"
    static func subtitle(of item: LibraryItem) -> String {
        [
            item.day.map { DomFormat.day($0, withYear: true) }, item.details?.amount.map(DomFormat.amount),
            item.details?.payment.map(DomFormat.payment),
        ]
        .compactMap { $0 }.joined(separator: " · ")
    }
}

/// A file you put here yourself: shown by name and opened as a read-only copy, never moved or renamed.
struct OwnFileRow: View {
    @Environment(AppModel.self) private var model
    let item: LibraryItem

    var body: some View {
        Button {
            Task { await Self.open(item, model: model) }
        } label: {
            LetterCard(title: item.fileName, thumbnail: Thumbnail(kind: .ownFile))
        }
        .buttonStyle(CardButtonStyle())
        .cardRow()
        .accessibilityHint("Opens a preview.")
    }

    /// As a read-only copy; the original is never handed to Quick Look or another app.
    static func open(_ ownFile: LibraryItem, model: AppModel) async {
        if !(await OpenPDF.open(ownFile.url)) {
            model.notice = Notice(title: "Couldn't open the file", message: "Check that there's space on this \(OpenPDF.device).")
        }
    }
}
