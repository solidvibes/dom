import DomCore
import SwiftUI

/// How Dom sorts, in one place: the sorting rules, the topics per folder, reading on the Mac and what Upcoming
/// shows. A sheet from the Inbox gear on the iPhone; Dom › Settings… (⌘,) on the Mac.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(UpcomingModel.self) private var upcoming
    @Environment(\.dismiss) private var dismiss
    @State private var editing: RuleDraft?
    @State private var choosingCalendars = false
    @State private var problem: String?

    var body: some View {
        #if os(macOS)
        settings
        #else
        NavigationStack {
            settings
                .navigationTitle("Settings")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    if !model.rules.rules.isEmpty {
                        ToolbarItem(placement: .topBarLeading) { EditButton() }
                    }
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
        .sheet(item: $editing) { RuleEditor(draft: $0) }
        .sheet(isPresented: $choosingCalendars) { ShowInUpcomingView() }
        .alert(
            "Couldn't change your rules",
            isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } }),
            presenting: problem
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { problem in
            Text(problem)
        }
        .task {
            await model.refresh()
            await upcoming.prepare(folder: model.folder)
        }
    }

    #if os(macOS)
    /// Apple's Settings pattern on the Mac (owner, 2026-12-02): Sorting, Reading and General, each short enough to fit.
    private var tabs: some View {
        TabView {
            Tab("Sorting", systemImage: "line.3.horizontal.decrease") {
                NavigationStack {
                    page {
                        suggested
                        rules
                        topics
                    }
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

    private func page(@ViewBuilder _ sections: () -> some View) -> some View {
        List { sections() }
            .domList()
            .toggleStyle(.switch)
            .frame(width: 520)
            .frame(minHeight: 420)
    }
    #endif

    // MARK: Suggested rules

    /// Rules Dom spotted in the folders: Add puts one at the bottom of the rules, No thanks never shows it again.
    @ViewBuilder
    private var suggested: some View {
        let ideas = model.ruleIdeas
        if !ideas.isEmpty {
            Section {
                ForEach(ideas) { idea in
                    VStack(alignment: .leading, spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(idea.rule.title)
                                .foregroundStyle(DomTheme.ink)
                            Text("\(idea.folder.display) · \(idea.count) letters")
                                .font(.subheadline)
                                .foregroundStyle(DomTheme.muted)
                        }
                        .accessibilityElement(children: .combine)
                        HStack(spacing: 8) {
                            Button("Add") { change { await model.filing.addIdea(idea, fromCard: false) } }
                                .buttonStyle(PrimaryButtonStyle())
                                .accessibilityLabel("Add \(idea.rule.title)")
                            Button("No thanks") { Task { await model.filing.declineIdea(idea) } }
                                .buttonStyle(SecondaryButtonStyle(onCard: true, isMain: true))
                                .accessibilityLabel("No thanks to \(idea.rule.title)")
                        }
                    }
                    .padding(.vertical, 4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } header: {
                SectionHeader(title: "Suggested")
            } footer: {
                Text("Dom spotted these in your folders. Add puts one at the bottom of your rules.")
                    .foregroundStyle(DomTheme.muted)
            }
            .domRows()
        }
    }

    // MARK: Sorting rules

    @ViewBuilder
    private var rules: some View {
        let rules = model.rules.rules
        Section {
            if rules.isEmpty {
                Text("No rules yet. When you file a letter somewhere else, Dom asks whether to remember it.")
                    .foregroundStyle(DomTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 44, alignment: .leading)
            }
            ForEach(Array(rules.enumerated()), id: \.element.id) { index, rule in
                ruleRow(rule, at: index, of: rules.count)
            }
            .onMove { offsets, to in change { await model.organize.moveRules(fromOffsets: offsets, toOffset: to) } }
            .onDelete { offsets in
                let ids = offsets.map { rules[$0].id }
                change {
                    for id in ids {
                        if let message = await model.organize.removeRule(id: id) { return message }
                    }
                    return nil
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
                if !rules.isEmpty {
                    Text("Dom checks these from the top. The first one that fits sets the suggestion.")
                }
                Text("Letters with a number Dom knows go where the number says; your rules sort the rest.")
            }
            .foregroundStyle(DomTheme.muted)
        }
        .domRows()
    }

    private func ruleRow(_ rule: SortingRule, at index: Int, of count: Int) -> some View {
        let state = state(of: rule)
        return Button {
            editing = RuleDraft(rule)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(rule.title)
                    .foregroundStyle(DomTheme.ink)
                Text(rule.folder.display)
                    .font(.subheadline)
                    .foregroundStyle(DomTheme.muted)
                if let state {
                    Label(state.text, systemImage: state.isProblem ? "exclamationmark.circle" : "folder.badge.plus")
                        .font(.subheadline)
                        .foregroundStyle(state.isProblem ? DomTheme.ink : DomTheme.muted)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(.rect)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(rule.title), \(rule.folder.components.joined(separator: ", "))")
            .accessibilityValue(state?.text ?? "")
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens the rule")
        .accessibilityActions {
            if index > 0 {
                Button("Move up") { move(index, to: index - 1) }
            }
            if index < count - 1 {
                Button("Move down") { move(index, to: index + 2) }
            }
            Button("Delete") { change { await model.organize.removeRule(id: rule.id) } }
        }
        .contextMenu {
            Button("Edit Rule", systemImage: "pencil") { editing = RuleDraft(rule) }
            if index > 0 {
                Button("Move Up", systemImage: "arrow.up") { move(index, to: index - 1) }
            }
            if index < count - 1 {
                Button("Move Down", systemImage: "arrow.down") { move(index, to: index + 2) }
            }
            Button("Delete Rule", systemImage: "trash", role: .destructive) {
                change { await model.organize.removeRule(id: rule.id) }
            }
        }
    }

    /// "Folder not found" when its top folder is gone (Dom skips the rule); "Not made yet" when the folder isn't made
    /// and isn't a topic on the list.
    private func state(of rule: SortingRule) -> (text: String, isProblem: Bool)? {
        let paths = model.library?.folderPaths ?? []
        if !rule.isTopOnDisk(paths) { return ("Folder not found", true) }
        let path = rule.folder.matched(in: paths)
        if !paths.contains(path.path) && !model.topics.isOnList(path, folders: paths) { return ("Not made yet", false) }
        return nil
    }

    private func move(_ index: Int, to offset: Int) {
        change { await model.organize.moveRules(fromOffsets: IndexSet(integer: index), toOffset: offset) }
    }

    private func change(_ action: @escaping () async -> String?) {
        Task {
            if let message = await action() { problem = message }
        }
    }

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
