import DomCore
import SwiftUI

/// How Dom sorts, in one place: the sorting rules, the topics per folder, reading on the Mac and what Upcoming
/// shows. A sheet from the Inbox gear on the iPhone; Dom › Settings… (⌘,) on the Mac.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(UpcomingModel.self) private var upcoming
    @Environment(\.dismiss) private var dismiss
    @State private var choosingCalendars = false
    #if os(iOS)
    @State private var editing: RuleDraft?
    @State private var problem: String?
    #else
    @State private var sortingPart = SortingPart.scheme

    private enum SortingPart: String, CaseIterable {
        case scheme = "Scheme", topics = "Topics"
    }
    #endif

    var body: some View {
        #if os(macOS)
        settings
        #else
        NavigationStack {
            settings
                .navigationTitle("Settings")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
        }
        #endif
    }

    private var settings: some View {
        Group {
            if model.folder == nil {
                ContentUnavailableView(
                    "Choose your folder first", systemImage: "folder",
                    description: Text("Open \(Flavor.current.appName) and choose your \(Flavor.current.folderName) folder.")
                )
                .domScreen()
            } else {
                #if os(macOS)
                tabs
                #else
                List {
                    suggested
                    rules
                    topics
                    reading
                    calendars
                    ExplainSettings()
                }
                .domList()
                #endif
            }
        }
        .sheet(isPresented: $choosingCalendars) { ShowInUpcomingView() }
        #if os(iOS)
        .sheet(item: $editing) { RuleSheet(draft: $0) }
        .alert(
            "Couldn't change your rules",
            isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } }),
            presenting: problem
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { problem in
            Text(problem)
        }
        #endif
        .task {
            await model.refresh()
            await upcoming.prepare(folder: model.folder)
        }
    }

    #if os(macOS)
    /// Apple's Settings pattern on the Mac (owner, 2026-12-02): Sorting, Reading and General. Sorting is wide: the
    /// scheme of your rules, or the topics per folder.
    private var tabs: some View {
        TabView {
            Tab("Sorting", systemImage: "line.3.horizontal.decrease") {
                NavigationStack {
                    sorting
                }
            }
            Tab("Reading", systemImage: "envelope") {
                page {
                    reading
                    access
                }
            }
            Tab("General", systemImage: "gearshape") {
                page {
                    general
                    gettingFilesIn
                    calendars
                    ExplainSettings()
                }
            }
        }
    }

    private var sorting: some View {
        VStack(spacing: 0) {
            Picker("Show", selection: $sortingPart) {
                ForEach(SortingPart.allCases, id: \.self) { Text($0.rawValue) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .padding(.top, 16)
            switch sortingPart {
            case .scheme:
                SchemeView()
            case .topics:
                List { topics }
                    .domList()
            }
        }
        .frame(width: 880, height: 620)
        .background(DomTheme.paper)
    }

    private func page(@ViewBuilder _ sections: () -> some View) -> some View {
        List { sections() }
            .domList()
            .toggleStyle(.switch)
            .frame(width: 520)
            .frame(minHeight: 420)
    }
    #endif

    // MARK: Suggested rules (iPhone; the Mac shows them in the scheme)

    #if os(iOS)

    /// Rules Dom spotted in the folders: Add puts one at the bottom of the rules, No thanks never shows it again.
    @ViewBuilder
    private var suggested: some View {
        let ideas = model.ruleIdeas
        if !ideas.isEmpty {
            Section {
                ForEach(ideas) { idea in
                    VStack(alignment: .leading, spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(idea.rule.summary)
                                .foregroundStyle(DomTheme.ink)
                            Text("\(idea.folder.display) · \(idea.count) letters")
                                .font(.subheadline)
                                .foregroundStyle(DomTheme.muted)
                        }
                        .accessibilityElement(children: .combine)
                        HStack(spacing: 8) {
                            Button("Add") { change { await model.filing.addIdea(idea, fromCard: false) } }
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
            } header: {
                SectionHeader(title: "Suggested")
            } footer: {
                Text("Dom spotted these in your folders. Add makes one a rule.")
                    .foregroundStyle(DomTheme.muted)
            }
            .domRows()
        }
    }

    // MARK: Sorting rules

    /// Your rules and the cards' numbers, under the folder each leads to, in tree order; inside a folder in walk order.
    @ViewBuilder
    private var rules: some View {
        let groups = Self.groups(model.rules.rules + model.cardDoors)
        Section {
            if groups.isEmpty {
                Text("No rules yet. When you pick another folder for a letter, Make this a rule… makes one.")
                    .foregroundStyle(DomTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 44, alignment: .leading)
            }
            ForEach(groups, id: \.folder.path) { group in
                Text(group.folder.display)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(DomTheme.muted)
                    .frame(minHeight: 32, alignment: .bottomLeading)
                    .accessibilityAddTraits(.isHeader)
                ForEach(group.doors) { door in
                    doorRow(door)
                }
                .onDelete { offsets in
                    let ids = offsets.map { group.doors[$0] }.filter { !$0.isCardDoor }.map(\.id)
                    change {
                        for id in ids {
                            if let message = await model.organize.removeRule(id: id) { return message }
                        }
                        return nil
                    }
                }
            }
            Button {
                editing = RuleDraft()
            } label: {
                Label("Add a rule…", systemImage: "plus")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(DomTheme.ink)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        } header: {
            SectionHeader(title: "Sorting rules")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                if !groups.isEmpty {
                    Text("Rules follow your folders. When two fit, the one with more conditions wins.")
                }
                Text("A number one of your cards knows is a rule too. Change it on the card.")
            }
            .foregroundStyle(DomTheme.muted)
        }
        .domRows()
    }

    /// Doors by folder: folders in tree order, doors in walk order.
    static func groups(_ doors: [SortingRule]) -> [(folder: FolderPath, doors: [SortingRule])] {
        Dictionary(grouping: doors) { $0.folder.path.lowercased() }
            .values
            .map { doors in (folder: doors[0].folder, doors: doors.sorted(by: SortingRule.ranks)) }
            .sorted { a, b in
                a.folder.components.lexicographicallyPrecedes(b.folder.components) { $0.localizedStandardCompare($1) == .orderedAscending }
            }
    }

    /// A tap opens the rule, or a card rule's card; a card rule is changed only on its card.
    private func doorRow(_ door: SortingRule) -> some View {
        DoorRow(door: door, namesFolder: true) { open(door) }
            .deleteDisabled(door.isCardDoor)
            .accessibilityActions {
                if !door.isCardDoor {
                    Button("Delete") { change { await model.organize.removeRule(id: door.id) } }
                }
            }
            .contextMenu {
                if !door.isCardDoor {
                    Button("Edit Rule", systemImage: "pencil") { editing = RuleDraft(door) }
                    Button("Delete Rule", systemImage: "trash", role: .destructive) {
                        change { await model.organize.removeRule(id: door.id) }
                    }
                }
            }
    }

    private func open(_ door: SortingRule) {
        guard case .card(let card, let slot) = door.source else {
            editing = RuleDraft(door)
            return
        }
        dismiss()
        model.navigation.show(.card(card, slot: slot))
    }

    private func change(_ action: @escaping () async -> String?) {
        Task {
            if let message = await action() { problem = message }
        }
    }
    #endif

    // MARK: Topics

    private var topics: some View {
        Section {
            ForEach(model.library?.folderNames ?? [], id: \.self) { area in
                NavigationLink {
                    TopicsView(area: area)
                } label: {
                    HStack {
                        Label(area, systemImage: "folder")
                            .foregroundStyle(DomTheme.ink)
                        Spacer()
                        Text(topicCount(area))
                            .foregroundStyle(DomTheme.muted)
                            .multilineTextAlignment(.trailing)
                    }
                    .frame(minHeight: 44)
                }
            }
        } header: {
            SectionHeader(title: "Topics")
        } footer: {
            Text("Dom suggests a folder's topics when it sorts a letter.")
                .foregroundStyle(DomTheme.muted)
        }
        .domRows()
    }

    private func topicCount(_ area: String) -> String {
        if model.topics.isEmployerArea(area) { return "Topics for every employer" }
        switch model.topics(ofArea: area).count {
        case 0: return "No topics"
        case 1: return "1 topic"
        case let count: return "\(count) topics"
        }
    }

    // MARK: Reading

    #if os(macOS)
    private var reading: some View {
        Section {
            ReadingSwitch(reader: model.reading)
            ModelSetup(reader: model.reading)
            AnswerTimeoutPicker(reader: model.reading)
        } footer: {
            Text("Only one Mac reads your letters. Letters wait in Inbox until it does.")
                .foregroundStyle(DomTheme.muted)
        }
        .domRows()
    }

    private var access: some View {
        Section {
            ToDoAccessRow(reader: model.reading, kind: .reminders, explains: false)
            ToDoAccessRow(reader: model.reading, kind: .calendar, explains: false)
        } header: {
            SectionHeader(title: "\(Flavor.current.appName) can use")
        } footer: {
            Text("To-dos and dates go into the \(Flavor.current.toDoName) list and calendar.")
                .foregroundStyle(DomTheme.muted)
        }
        .domRows()
    }

    private var general: some View {
        Section {
            OpenAtLoginRow(loginItem: model.reading.loginItem)
        }
        .domRows()
    }

    private var gettingFilesIn: some View {
        Section {
            LabeledContent {
                Button("Open…") { ShareSettings.open() }
                    .accessibilityLabel("Open Share settings")
            } label: {
                Text("Share menu")
                Text("Tick \(Flavor.current.appName) under Sharing")
            }
            LabeledContent {
                Text("Always on")
                    .foregroundStyle(DomTheme.muted)
            } label: {
                Text("Open With and the Dock")
                Text("Right-click › Open With, or drop files on \(Flavor.current.appName) in the Dock.")
            }
        } header: {
            SectionHeader(title: "Getting files in")
        }
        .domRows()
    }
    #else
    private var reading: some View {
        Section {
            row("Status", status)
            if let heartbeat = model.heartbeat {
                row("Last letter", heartbeat.lastReadAt.map { DomFormat.time($0) } ?? "None yet")
                row("AI model", heartbeat.model ?? "Not known yet")
                row("AI model answers", modelAnswers)
                row("Mac", heartbeat.hostName)
            }
        } header: {
            SectionHeader(title: "Reading on your Mac")
        } footer: {
            Text("\(Flavor.current.appName) on your Mac reads new letters. Turn reading on and choose the model there, in Settings › Reading.")
                .foregroundStyle(DomTheme.muted)
        }
        .domRows()
    }
    #endif

    private var status: String {
        switch model.reader {
        case .on: "Running"
        case .off(let since): "Off since \(DomFormat.time(since))"
        case .neverSeen: "Not seen yet"
        }
    }

    private var modelAnswers: String {
        switch ModelAnswers.make(heartbeat: model.heartbeat, now: .now) {
        case .yes: "Yes"
        case .no(.cannotReachModel): "No: Ollama isn't running"
        case .no(.chooseModel): "No: no model chosen"
        case .no(.modelNotInstalled): "No: model not installed"
        case .no(.onlineModel): "No: runs online"
        case .no(.needsKey): "No: needs your key"
        case .no, .notKnown: "Not known"
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        LabeledContent {
            Text(value)
                .foregroundStyle(DomTheme.muted)
                .multilineTextAlignment(.trailing)
        } label: {
            Text(title)
                .foregroundStyle(DomTheme.ink)
        }
        .frame(minHeight: 44)
    }

    // MARK: Upcoming

    private var calendars: some View {
        Section {
            Button {
                choosingCalendars = true
            } label: {
                HStack {
                    Label("Calendars and lists", systemImage: "calendar")
                        .foregroundStyle(DomTheme.ink)
                    Spacer()
                    if upcoming.isLoaded {
                        Text("\(shownCount) shown")
                            .foregroundStyle(DomTheme.muted)
                    }
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(DomTheme.muted)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        } header: {
            SectionHeader(title: "Upcoming")
        }
        .domRows()
    }

    private var shownCount: Int {
        upcoming.calendars.filter {
            upcoming.choices.shows($0, domName: Flavor.current.toDoName, otherName: Flavor.current.otherToDoName)
        }.count
    }
}
