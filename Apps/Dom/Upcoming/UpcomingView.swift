import DomCore
import SwiftUI

struct UpcomingView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var navigation = model.navigation
        NavigationStack(path: $navigation.upcomingPath) {
            UpcomingContent()
                .navigationTitle("Upcoming")
                .routeDestinations()
        }
    }
}

/// How Upcoming shows what's coming: the list of the next 90 days, one day, a week or a month. Remembered on each device.
/// The Mac's middle column is always the list and its calendar shows Week or Month (`onMac`).
enum UpcomingViewMode: String, CaseIterable, Identifiable {
    case list, day, week, month

    var id: Self { self }

    var title: String {
        switch self {
        case .list: "List"
        case .day: "Day"
        case .week: "Week"
        case .month: "Month"
        }
    }

    /// What the Mac's calendar shows: Week stays Week; List, Day and Month read as Month.
    var onMac: UpcomingViewMode { self == .week ? .week : .month }
}

/// Upcoming. On the iPhone, with its switch: List (the next 90 days, grouped Today, This week, Later, No date), Day, Week or
/// Month. On the Mac, always the List; the calendar is on the right (`MacCalendarView`).
struct UpcomingContent: View {
    @Environment(AppModel.self) private var model
    @Environment(UpcomingModel.self) private var upcoming
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("upcomingView") private var mode = UpcomingViewMode.list
    @State private var isChoosing = false

    var body: some View {
        #if os(macOS)
        @Bindable var navigation = model.navigation
        #endif
        Group {
            if !upcoming.isLoaded {
                ProgressView("Looking at your calendars…")
                    .domScreen()
            } else {
                #if os(macOS)
                FollowingList { list }
                #else
                switch mode {
                case .list: list
                case .day: DayView()
                case .week: WeekView()
                case .month: MonthView()
                }
                #endif
            }
        }
        #if os(iOS)
        .safeAreaInset(edge: .top, spacing: 0) {
            ViewSwitch(mode: $mode)
                .padding(.horizontal, 20)
                .frame(maxWidth: DomTheme.readableWidth)
                .padding(.bottom, 8)
                .frame(maxWidth: .infinity)
                .background(DomTheme.paper)
        }
        .onChange(of: mode) { _, mode in
            if mode == .list { upcoming.leaveCalendar() }
        }
        #endif
        .task(id: [upcoming.generation, scenePhase == .active ? 1 : 0]) {
            if scenePhase == .active { await upcoming.keepFresh(folder: model.folder) }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await upcoming.refreshAccess() } }
        }
        .toolbar {
            ToolbarItem {
                Button("New Event", systemImage: "plus", action: newEvent)
                    .disabled(newEventHint != nil)
                    .help(newEventHint ?? "New Event")
                    .accessibilityHint(newEventHint ?? "")
                    .accessibilityIdentifier("new-event")
            }
            ToolbarItem {
                Button("Show in Upcoming", systemImage: "line.3.horizontal.decrease") { isChoosing = true }
            }
        }
        .sheet(isPresented: $isChoosing) { ShowInUpcomingView() }
        .sheet(item: eventSheet) { EventSheetView(sheet: $0) }
        .sensoryFeedback(.success, trigger: upcoming.eventWrites)
        #if os(macOS)
        .sheet(item: $navigation.upcomingSheet, onDismiss: { model.navigation.upcomingSheetPath = [] }) { RouteSheet(route: $0) }
        .focusedSceneValue(\.upcoming, UpcomingCommands(
            mode: Binding(get: { mode.onMac }, set: { mode = $0 }), today: { upcoming.focusDay = Day(date: .now, calendar: .grid) },
            newEvent: newEventHint == nil ? newEvent : nil
        ))
        #endif
        .sensoryFeedback(.selection, trigger: upcoming.ticks)
    }

    /// Why "+" is off, or nil when it works.
    private var newEventHint: String? {
        if !upcoming.hasCalendarAccess { return "Calendar access is off." }
        if upcoming.writableCalendars.isEmpty { return "No calendar \(Flavor.current.appName) can write to." }
        return nil
    }

    /// The event sheet, unless a letter or flight sheet is open: that one presents it itself, over its own content.
    private var eventSheet: Binding<EventSheet?> {
        #if os(macOS)
        Binding(get: { model.navigation.upcomingSheet == nil ? upcoming.eventSheet : nil }, set: { upcoming.eventSheet = $0 })
        #else
        Binding(get: { upcoming.eventSheet }, set: { upcoming.eventSheet = $0 })
        #endif
    }

    /// On the chosen day in Day, Week and Month (always, on the Mac); on today in List.
    private func newEvent() {
        #if os(macOS)
        let day = upcoming.focusDay
        #else
        let day = mode == .list ? Day(date: .now, calendar: .grid) : upcoming.focusDay
        #endif
        if let draft = upcoming.newDraft(on: day) { upcoming.eventSheet = .add(draft) }
    }

    private var list: some View {
        RouteList {
            #if os(macOS)
            Color.clear
                .frame(height: 0)
                .id(upcomingTopID)
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .accessibilityHidden(true)
            #endif
            if !upcoming.off.isEmpty {
                Section {
                    ForEach(upcoming.off) { AccessRow(kind: $0) }
                }
                .domRows()
            }
            if upcoming.groups.isEmpty {
                Text(upcoming.off.isEmpty ? "Nothing coming up in the next 90 days." : "Nothing else coming up in the next 90 days.")
                    .foregroundStyle(DomTheme.muted)
                    .domRows()
            }
            ForEach(upcoming.groups, id: \.section) { group in
                Section {
                    ForEach(group.items) { item in
                        UpcomingItemRow(item: item)
                            .id(item.id)
                    }
                } header: {
                    SectionHeader(title: Self.title(group.section))
                }
                .domRows()
            }
            if upcoming.contactsLimited {
                Section {} footer: {
                    Text("Only the contacts you shared with \(Flavor.current.appName) show their birthdays.")
                        .foregroundStyle(DomTheme.muted)
                }
            }
        }
        .refreshable { await upcoming.load() }
    }

    static func title(_ section: UpcomingSection) -> String {
        switch section {
        case .today: "Today"
        case .thisWeek: "This week"
        case .later: "Later"
        case .noDate: "No date"
        }
    }
}

#if os(iOS)
/// List · Day · Week · Month, segmented; a menu ("View: Month") at accessibility text sizes, where the segments would not fit.
private struct ViewSwitch: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Binding var mode: UpcomingViewMode

    var body: some View {
        Picker("View", selection: $mode) {
            ForEach(UpcomingViewMode.allCases) { Text($0.title).tag($0) }
        }
        .modifier(SwitchStyle(isMenu: typeSize.isAccessibilitySize, mode: mode))
        .sensoryFeedback(.selection, trigger: mode)
    }
}

private struct SwitchStyle: ViewModifier {
    let isMenu: Bool
    let mode: UpcomingViewMode

    func body(content: Content) -> some View {
        if isMenu {
            Menu {
                content.pickerStyle(.inline)
            } label: {
                Text("View: \(mode.title)")
                    .font(.headline)
                    .foregroundStyle(DomTheme.ink)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
        } else {
            content
                .pickerStyle(.segmented)
                .labelsHidden()
        }
    }
}

#endif

/// Calendar, Reminders or Contacts is off: what the owner misses, and a button to turn it on.
struct AccessRow: View {
    @Environment(AppModel.self) private var model
    @Environment(UpcomingModel.self) private var upcoming
    @Environment(\.openURL) private var openURL
    let kind: AccessKind

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: "lock")
                .font(.headline)
                .foregroundStyle(DomTheme.ink)
            Text(kind.isUndecided ? message : "\(message) \(kind.deniedMessage)")
                .font(.subheadline)
                .foregroundStyle(DomTheme.muted)
            if kind.isUndecided {
                Button("Allow") {
                    Task {
                        if !(await upcoming.allow(kind)) { model.notice = .denied(kind) }
                    }
                }
                .accessibilityLabel("Allow \(Flavor.current.appName) to use \(kind.appName)")
                .accessibilityIdentifier("allow-\(kind.rawValue)")
                .buttonStyle(SecondaryButtonStyle(onCard: true))
            } else {
                Button("Open Settings") { openURL(kind.settingsURL) }
                    .accessibilityLabel("Open Settings for \(kind.appName)")
                    .buttonStyle(SecondaryButtonStyle(onCard: true))
            }
        }
        .padding(.vertical, 4)
    }

    private var title: String {
        switch kind {
        case .calendar: "Your events aren't shown"
        case .reminders: "Your reminders aren't shown"
        case .contacts, .camera: "Birthdays aren't shown"
        }
    }

    private var message: String {
        switch kind {
        case .calendar: "\(Flavor.current.appName) can show what's coming up from all your calendars."
        case .reminders: "\(Flavor.current.appName) can show your open reminders and tick them off."
        case .contacts, .camera: "\(Flavor.current.appName) can show your contacts' birthdays."
        }
    }
}

#if os(macOS)
private let upcomingTopID = "upcoming-top"

/// Scrolls its list to the chosen day: the first thing on or after it, or the top for today and the past. Moves with a
/// change of day (animated, unless Reduce Motion is on), and without animation when the list appears or reloads.
private struct FollowingList<Content: View>: View {
    @Environment(UpcomingModel.self) private var upcoming
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ViewBuilder let content: Content

    var body: some View {
        ScrollViewReader { proxy in
            content
                .onAppear { follow(proxy, animated: false) }
                .onChange(of: upcoming.groups) { follow(proxy, animated: false) }
                .onChange(of: upcoming.focusDay) { follow(proxy, animated: !reduceMotion) }
        }
    }

    private func follow(_ proxy: ScrollViewProxy, animated: Bool) {
        let target = switch UpcomingFeed.anchor(for: upcoming.focusDay, in: upcoming.groups, today: Day(date: .now, calendar: .grid)) {
        case .top: upcomingTopID
        case .item(let id): id
        }
        withAnimation(animated ? .snappy : nil) { proxy.scrollTo(target, anchor: .top) }
    }
}

/// A letter or flight opened in Upcoming, over the calendar. Done (Esc) closes it, except while the letter is being edited:
/// then the letter's own Cancel and Done take those keys. A flight's Edit opens the event editor over it.
private struct RouteSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(UpcomingModel.self) private var upcoming
    @FocusedValue(\.letter) private var letter
    let route: Route

    var body: some View {
        @Bindable var navigation = model.navigation
        NavigationStack(path: $navigation.upcomingSheetPath) {
            RouteView(route: route)
                .routeDestinations()
                .toolbar {
                    if letter?.isEditing != true {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { model.navigation.upcomingSheet = nil }
                        }
                    }
                }
        }
        .frame(minWidth: 760, idealWidth: 900, minHeight: 560, idealHeight: 700)
        .sheet(item: Binding(get: { upcoming.eventSheet }, set: { upcoming.eventSheet = $0 })) { EventSheetView(sheet: $0) }
    }
}
#endif
