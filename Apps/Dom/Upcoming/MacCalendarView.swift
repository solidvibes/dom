#if os(macOS)
import DomCore
import SwiftUI

/// What a calendar scroll view reports: where it is and how far it can go, for ↑ ↓ and the month's row height.
struct ScrollMetrics: Equatable {
    var offset: CGFloat = 0
    var content: CGFloat = 0
    var container: CGFloat = 0
}

extension View {
    func reportingScroll(to metrics: Binding<ScrollMetrics>) -> some View {
        onScrollGeometryChange(for: ScrollMetrics.self) {
            ScrollMetrics(offset: $0.contentOffset.y, content: $0.contentSize.height, container: $0.containerSize.height)
        } action: { _, new in
            metrics.wrappedValue = new
        }
    }
}

/// The Mac's calendar, always on the right in Upcoming: Week (the hour grid, `MacWeekGrid`) or Month (a scrolling grid whose
/// week rows grow to show every item), switched in its own header. Clicking a day makes it the focus day the List follows;
/// clicking an event opens its details; double-clicking an empty part of a day, an hour or the Week's all-day strip adds an
/// event there. Overdue reminders sit on today. Keys: ← → a day, ↑ ↓ scroll, T today.
struct MacCalendarView: View {
    @Environment(UpcomingModel.self) private var upcoming
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("upcomingView") private var stored = UpcomingViewMode.list
    @FocusState private var isFocused: Bool
    @State private var forward = true
    @State private var position = ScrollPosition()
    @State private var metrics = ScrollMetrics()

    private var mode: UpcomingViewMode { stored.onMac }
    private var today: Day { Day(date: .now, calendar: .grid) }
    private var period: CalendarPeriod {
        mode == .week
            ? .week(CalendarGrid.weekDays(containing: upcoming.focusDay, calendar: .grid)[0])
            : .month(CalendarMonth(containing: upcoming.focusDay))
    }

    var body: some View {
        let period = period
        VStack(spacing: 0) {
            PeriodHeader(title: title(period), unit: mode == .week ? "week" : "month", move: move, today: { go(to: today) }) {
                modeSwitch
            }
            .padding(.horizontal, 4)
            ZStack {
                calendar(period)
                    .id(period)
                    .transition(.period(forward: forward, reduceMotion: reduceMotion))
            }
            .clipped()
            .periodSwipe(move)
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(DomTheme.paper)
        .navigationTitle(mode.title)
        .focusable()
        .focusEffectDisabled()
        .focused($isFocused)
        .onAppear { isFocused = true }
        .onKeyPress(.leftArrow) { step(-1) }
        .onKeyPress(.rightArrow) { step(1) }
        .onKeyPress(.upArrow) { scroll(by: -MacWeekGrid.hourHeight) }
        .onKeyPress(.downArrow) { scroll(by: MacWeekGrid.hourHeight) }
        .onKeyPress("t") {
            go(to: today)
            return .handled
        }
        .onChange(of: period) {
            metrics.offset = 0
            if mode == .month { position.scrollTo(edge: .top) }
        }
        .task(id: period) { await upcoming.show(period) }
    }

    private var modeSwitch: some View {
        Picker("View", selection: Binding(get: { mode }, set: { stored = $0 })) {
            Text(UpcomingViewMode.week.title).tag(UpcomingViewMode.week)
            Text(UpcomingViewMode.month.title).tag(UpcomingViewMode.month)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
        .sensoryFeedback(.selection, trigger: mode)
    }

    @ViewBuilder
    private func calendar(_ period: CalendarPeriod) -> some View {
        switch period {
        case .month(let month):
            MonthGrid(
                month: month, today: today, focus: upcoming.focusDay, position: $position, metrics: $metrics,
                select: select, open: open, create: create
            )
        default:
            MacWeekGrid(
                week: period.days(calendar: .grid), today: today, focus: upcoming.focusDay, position: $position, metrics: $metrics,
                select: select, open: open, create: create
            )
        }
    }

    private func title(_ period: CalendarPeriod) -> String {
        switch period {
        case .month(let month): MonthView.title(month)
        default: WeekView.title(period.days(calendar: .grid), today: today)
        }
    }

    private func open(_ event: CalendarEvent) {
        upcoming.eventSheet = .show(event)
    }

    /// A double-click's new event. Not when its first click already opened an event.
    private func create(_ draft: EventDraft?) {
        guard upcoming.eventSheet == nil, let draft else { return }
        upcoming.eventSheet = .add(draft)
    }

    private func select(_ day: Day) {
        isFocused = true
        go(to: day)
    }

    private func step(_ days: Int) -> KeyPress.Result {
        go(to: upcoming.focusDay.adding(days: days))
        return .handled
    }

    private func scroll(by points: CGFloat) -> KeyPress.Result {
        let target = min(max(metrics.offset + points, 0), max(metrics.content - metrics.container, 0))
        withAnimation(reduceMotion ? nil : .snappy) { position.scrollTo(y: target) }
        return .handled
    }

    private func move(_ step: Int) {
        go(to: mode == .week ? upcoming.focusDay.adding(days: 7 * step) : MonthView.day(upcoming.focusDay, movedBy: step))
    }

    private func go(to target: Day) {
        guard target != upcoming.focusDay else { return }
        forward = target > upcoming.focusDay
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .snappy) {
            upcoming.focusDay = target
        }
    }
}

/// The month: one scroll view with the weekday names pinned on top (so the wheel works over them too) and a row per week.
/// A row is as tall as its busiest day, and at least a share of the window, so a quiet month fills it and a busy one scrolls.
private struct MonthGrid: View {
    @Environment(UpcomingModel.self) private var upcoming
    @State private var headerHeight: CGFloat = 0
    @State private var viewportHeight: CGFloat = 0
    let month: CalendarMonth
    let today: Day
    let focus: Day
    @Binding var position: ScrollPosition
    @Binding var metrics: ScrollMetrics
    let select: (Day) -> Void
    let open: (CalendarEvent) -> Void
    let create: (EventDraft?) -> Void

    var body: some View {
        let weeks = CalendarGrid.weeks(of: month, calendar: .grid)
        let rowMinimum = max((viewportHeight - headerHeight) / CGFloat(weeks.count), 0)
        ScrollView {
            LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                Section {
                    ForEach(Array(weeks.enumerated()), id: \.element.first) { index, week in
                        row(week, minHeight: rowMinimum)
                            .overlay(alignment: .top) {
                                if index > 0 { Hairline() }
                            }
                    }
                } header: {
                    VStack(spacing: 0) {
                        weekdays(Calendar.grid.weekdaySymbols(veryShort: false))
                        Hairline()
                    }
                    .background(DomTheme.paper)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerHeight = $0 }
                }
            }
        }
        .scrollPosition($position)
        .reportingScroll(to: $metrics)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { viewportHeight = $0 }
    }

    private func weekdays(_ names: [String]) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(names.enumerated()), id: \.offset) { _, name in
                Text(name)
                    .font(.footnote)
                    .foregroundStyle(DomTheme.muted)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, 10)
            }
        }
        .padding(.bottom, 6)
        .accessibilityHidden(true)
    }

    private func row(_ week: [Day], minHeight: CGFloat) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(week.enumerated()), id: \.element) { column, day in
                MonthDay(
                    day: day, rowStart: week[0], items: upcoming.days.calendarItems(on: day, today: today), today: today,
                    isOutside: !month.contains(day), isSelected: day == focus, action: { select(day) },
                    open: open, create: { create(upcoming.newDraft(on: day)) }
                )
                .frame(maxWidth: .infinity, minHeight: minHeight, maxHeight: .infinity, alignment: .top)
                .overlay(alignment: .leading) {
                    if column > 0 { Hairline(axis: .vertical) }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// The day number: an ink circle on today, semibold on the chosen day, muted on other months' days.
struct DayNumber: View {
    let day: Day
    let today: Day
    var isOutside = false
    let isSelected: Bool

    var body: some View {
        Text(day.day, format: .number.grouping(.never))
            .font(.callout.weight(day == today || isSelected ? .semibold : .regular))
            .monospacedDigit()
            .foregroundStyle(day == today ? DomTheme.onPrimary : isOutside ? DomTheme.muted : DomTheme.ink)
            .frame(minWidth: 26, minHeight: 26)
            .background {
                if day == today { Circle().fill(DomTheme.ink) }
            }
    }
}

/// A month day: the number top-right, then every item, one line each, cut short at the end when tight. The chosen day is a
/// Surface cell. Clicking an event's line opens it; clicking anywhere else chooses the day at once, and a double-click adds an
/// event. VoiceOver reads the day as one button, with an action per event. Another month's day shows its things muted.
private struct MonthDay: View {
    @ScaledMetric(relativeTo: .caption) private var lineHeight: CGFloat = 16
    let day: Day
    let rowStart: Day
    let items: [UpcomingItem]
    let today: Day
    let isOutside: Bool
    let isSelected: Bool
    let action: () -> Void
    let open: (CalendarEvent) -> Void
    let create: () -> Void

    private var events: [(item: UpcomingItem, event: CalendarEvent)] {
        items.compactMap { item in
            if case .event(let event) = item.kind { (item, event) } else { nil }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            DayNumber(day: day, today: today, isOutside: isOutside, isSelected: isSelected)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.trailing, 6)
            ForEach(items) { line($0) }
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(isSelected ? DomTheme.surface : .clear)
        .contentShape(.rect)
        .onTapGesture(perform: action)
        .simultaneousGesture(TapGesture(count: 2).onEnded(create))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(UpcomingDays.spokenLabel(day: day, items: items, today: today, calendar: .grid, locale: .current))
        .accessibilityHint("Shows the day.")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(.default, action)
        .accessibilityActions { eventActions }
    }

    @ViewBuilder
    private var eventActions: some View {
        ForEach(events, id: \.item.id) { found in
            Button("Show \(found.item.title.isEmpty ? "No title" : found.item.title)") { open(found.event) }
        }
    }

    @ViewBuilder
    private func line(_ item: UpcomingItem) -> some View {
        if case .event(let event) = item.kind {
            Button { open(event) } label: {
                if item.time == nil {
                    AllDayBar(
                        title: item.title, segment: CalendarLayout.segment(of: event, on: day, rowStart: rowStart, calendar: .grid),
                        isMuted: isOutside
                    )
                    .frame(height: lineHeight)
                } else {
                    CalendarLine(item: item, showsTime: true, lineLimit: 1, isMuted: isOutside)
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity, minHeight: lineHeight, maxHeight: lineHeight, alignment: .leading)
                }
            }
            .buttonStyle(.plain)
            .contentShape(.rect)
        } else {
            CalendarLine(item: item, showsTime: true, lineLimit: 1, isMuted: isOutside, isOverdue: item.isOverdue(today: today))
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, minHeight: lineHeight, maxHeight: lineHeight, alignment: .leading)
        }
    }
}

/// An all-day event: a Surface bar with the title in ink (muted on another month's day), running to the cell's edge on the
/// sides it continues.
struct AllDayBar: View {
    let title: String
    let segment: CalendarLayout.BarSegment
    var isMuted = false

    var body: some View {
        Text(title.isEmpty ? "No title" : title)
            .font(.caption)
            .foregroundStyle(isMuted ? DomTheme.muted : DomTheme.ink)
            .lineLimit(1)
            .opacity(segment.showsTitle ? 1 : 0)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(
                DomTheme.surface,
                in: UnevenRoundedRectangle(
                    topLeadingRadius: segment.continuesBefore ? 0 : 4, bottomLeadingRadius: segment.continuesBefore ? 0 : 4,
                    bottomTrailingRadius: segment.continuesAfter ? 0 : 4, topTrailingRadius: segment.continuesAfter ? 0 : 4,
                    style: .continuous
                )
            )
            .padding(.leading, segment.continuesBefore ? 0 : 4)
            .padding(.trailing, segment.continuesAfter ? 0 : 4)
    }
}

/// "09:30 Team lunch": the time muted, the title in ink (muted on another month's day). An overdue reminder on today says
/// "Overdue" where the time would be. A Dom to-do has the blue dot, another reminder a ring with a tick shape, a birthday a
/// ring. No calendar colours.
struct CalendarLine: View {
    let item: UpcomingItem
    let showsTime: Bool
    var lineLimit = 2
    var isMuted = false
    var isOverdue = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            marker
            if isOverdue {
                Text("Overdue")
                    .foregroundStyle(DomTheme.muted)
            } else if showsTime, let time = item.time {
                Text(time.formatted(date: .omitted, time: .shortened))
                    .monospacedDigit()
                    .foregroundStyle(DomTheme.muted)
            }
            Text(item.title.isEmpty ? "No title" : item.title)
                .foregroundStyle(isMuted ? DomTheme.muted : DomTheme.ink)
                .lineLimit(lineLimit)
        }
        .font(.caption)
    }

    @ViewBuilder
    private var marker: some View {
        switch item.kind {
        case .reminder(let reminder) where reminder.isInDomList:
            Circle().fill(DomTheme.accent).frame(width: 6, height: 6)
        case .reminder:
            Circle().strokeBorder(DomTheme.ink, lineWidth: 1).frame(width: 6, height: 6)
        case .birthday:
            Circle().strokeBorder(DomTheme.ink, lineWidth: 1.5).frame(width: 6, height: 6)
        case .event:
            EmptyView()
        }
    }
}
#endif
