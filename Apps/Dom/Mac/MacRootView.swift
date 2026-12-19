#if os(macOS)
import DomCore
import SwiftUI

enum SidebarItem: Hashable {
    case inbox, upcoming, search, me
    case folder(String)
    case label(String)
    case paperCopies
    case tidyUp
}

/// The Mac window: sidebar with counts and the reader's status, the list, and the letter (in Upcoming, the calendar).
/// Subfolders and labels open in the list column (with Back), so the letter stays on the right.
/// The Mac app never reads letters itself; Dom Sorter does.
struct MacRootView: View {
    @Environment(AppModel.self) private var model
    @State private var isEditingFolders = false
    @State private var asksReadingChoice = false
    @AppStorage("sidebarLabelsExpanded") private var labelsExpanded = false

    var body: some View {
        @Bindable var navigation = model.navigation
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 200, ideal: 230)
        } content: {
            NavigationStack(path: $navigation.listPath) {
                content
                    .navigationDestination(for: Route.self) { RouteView(route: $0) }
            }
            .navigationSplitViewColumnWidth(min: 320, ideal: 380)
        } detail: {
            NavigationStack {
                detail.routeDestinations()
            }
        }
        .frame(minWidth: 900, minHeight: 600)
        .onChange(of: model.navigation.sidebar) {
            model.navigation.selection = nil
            model.navigation.listPath = []
            model.navigation.upcomingSheet = nil
            model.navigation.upcomingSheetPath = []
        }
        .overlay(alignment: .bottom) {
            VStack(spacing: 8) {
                if let offer = model.filing.undoOffer {
                    UndoToast(offer: offer)
                }
            }
            .frame(maxWidth: 420)
            .padding()
        }
        .sheet(isPresented: $isEditingFolders) { EditFoldersView() }
        .sheet(isPresented: $asksReadingChoice) { ReadingChoiceSheet() }
        .task(id: model.folder) { asksReadingChoice = asksReadingChoice || needsReadingChoice }
        .task { await WindowShots.runIfAsked(model) }
        .task { await PreviewTour.runIfAsked(model) }
    }

    /// Once per Mac for installs from before the choice, on the owner's folder. Not while Dom Test takes window shots.
    private var needsReadingChoice: Bool {
        let shots = UserDefaults.standard.string(forKey: "DomWindowShots") != nil || UserDefaults.standard.string(forKey: "DomPreviewTour") != nil
        return !model.reading.readingChoiceAsked && model.folder != nil && !model.isSample && !shots
    }

    private var sidebar: some View {
        @Bindable var navigation = model.navigation
        let library = model.library
        return List(selection: $navigation.sidebar) {
            Section {
                Label("Inbox", systemImage: "tray")
                    .badge(library?.inbox.count ?? 0)
                    .tag(SidebarItem.inbox)
                    .inboxDropTarget()
                Label("Upcoming", systemImage: "calendar")
                    .tag(SidebarItem.upcoming)
                Label("Search", systemImage: "magnifyingglass")
                    .tag(SidebarItem.search)
                Label("Me", systemImage: "person.crop.circle")
                    .tag(SidebarItem.me)
                    .accessibilityIdentifier("sidebar-me")
            }
            Section("Folders") {
                ForEach(library?.folderNames ?? [], id: \.self) { name in
                    Label(name, systemImage: "folder")
                        .badge(library?.items(under: name).count ?? 0)
                        .tag(SidebarItem.folder(name))
                        .contextMenu {
                            Button("Edit Folders…") { isEditingFolders = true }
                        }
                }
                Label("To put away", systemImage: "tray.and.arrow.down")
                    .badge(library.map { PaperCopiesView.toPutAway(in: $0).count } ?? 0)
                    .tag(SidebarItem.paperCopies)
                if !model.tidySuggestions.isEmpty {
                    Label("Tidy up", systemImage: "folder.badge.gearshape")
                        .badge(model.tidySuggestions.count)
                        .tag(SidebarItem.tidyUp)
                        .accessibilityIdentifier("sidebar-tidy-up")
                }
            }
            if let labels = library?.labelsInUse, !labels.isEmpty {
                Section("Labels", isExpanded: $labelsExpanded) {
                    ForEach(labels) { label in
                        Label(label.name, systemImage: "tag")
                            .badge(label.count)
                            .tag(SidebarItem.label(label.name))
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            ReaderStatusFooter(status: model.reader)
        }
        .toolbar {
            ToolbarItem {
                Button("Edit Folders", systemImage: "folder.badge.gearshape") { isEditingFolders = true }
                    .disabled(library == nil)
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        @Bindable var navigation = model.navigation
        switch model.navigation.sidebar {
        case .inbox, nil:
            InboxContent()
                .navigationTitle("Inbox")
                .inboxDropTarget(showsWords: true)
                .toolbar {
                    if Flavor.current.isTest && !Flavor.storeLook {
                        ToolbarItem { TestBadge() }
                    }
                }
        case .upcoming:
            UpcomingContent()
                .navigationTitle("Upcoming")
        case .search:
            SearchContent()
                .navigationTitle("Search")
                .searchField()
        case .me:
            MeView()
        case .folder(let name):
            FolderDetailView(name: name)
        case .label(let name):
            LabelView(name: name)
        case .paperCopies:
            PaperCopiesView()
        case .tidyUp:
            TidyUpView()
        }
    }

    /// The folder in the middle column: the last one opened from its list, else the sidebar's.
    private var homeFolder: String? {
        if let top = model.navigation.listPath.last {
            if case .folder(let path) = top { return path }
            return nil
        }
        if case .folder(let name)? = model.navigation.sidebar { return name }
        return nil
    }

    @ViewBuilder
    private var detail: some View {
        if model.navigation.sidebar == .upcoming {
            MacCalendarView()
        } else if let selection = model.navigation.selection {
            RouteView(route: selection)
                .id(selection)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let path = homeFolder {
            FolderHomeView(path: path)
        } else {
            ContentUnavailableView("No letter selected", systemImage: "doc.text", description: Text("Choose a letter from the list."))
                .domScreen()
        }
    }
}

/// "Reader: on · last read 21:16", "Reader: off since 08:02" (no sign of life for 30 minutes), or not seen yet.
struct ReaderStatusFooter: View {
    let status: ReaderStatus

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label {
                Text(Self.text(status))
            } icon: {
                Image(systemName: status.isOn ? "circle.fill" : "moon.zzz")
                    .imageScale(status.isOn ? .small : .medium)
                    .foregroundStyle(status.isOn ? DomTheme.success : DomTheme.muted)
            }
            .font(.footnote.weight(.medium))
            .foregroundStyle(DomTheme.ink)
            if !status.isOn {
                Text("Letters wait in Inbox until a Mac reads them. Turn on reading in Settings › Reading.")
                    .font(.caption)
                    .foregroundStyle(DomTheme.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .overlay(alignment: .top) { DomTheme.line.frame(height: 1) }
        .accessibilityElement(children: .combine)
    }

    static func text(_ status: ReaderStatus, now: Date = .now) -> String {
        switch status {
        case .on(let lastRead?): "Reader: on · last read \(DomFormat.time(lastRead, now: now))"
        case .on(nil): "Reader: on"
        case .off(let since): "Reader: off since \(DomFormat.time(since, now: now))"
        case .neverSeen: "Reader: not seen yet"
        }
    }
}
#endif
