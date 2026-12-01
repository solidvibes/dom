#if os(macOS)
import DomCore
import SwiftUI

/// The Mac's Week as Apple's hour grid: the seven days on top (today an ink circle, the chosen day on a Surface fill), an
/// all-day strip with every all-day thing and reminder, then 24 hours with timed events as blocks side by side when they
/// overlap, and an ink "now" line. The day row and the strip are pinned at the top of the one scroll view, so the wheel works
/// anywhere over the week. Opens with 07:00 just under them. Clicking a day or an empty hour chooses that day; clicking an
/// event opens its details; double-clicking an empty hour adds an event at that hour, and the all-day strip an all-day one.
/// Overdue reminders sit in today's strip.
struct MacWeekGrid: View {
    @Environment(UpcomingModel.self) private var upcoming
    @ScaledMetric(relativeTo: .caption) private var gutter: CGFloat = 48
    @ScaledMetric(relativeTo: .caption) private var lineHeight: CGFloat = 16
    let week: [Day]
    let today: Day
    let focus: Day
    @Binding var position: ScrollPosition
    @Binding var metrics: ScrollMetrics
    let select: (Day) -> Void
    let open: (CalendarEvent) -> Void
    let create: (EventDraft?) -> Void

    static let hourHeight: CGFloat = 48
    private var hourHeight: CGFloat { Self.hourHeight }
    private let minimumBlock: CGFloat = 20

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                Section {
                    hours
                } header: {
                    VStack(spacing: 0) {
                        header
                        allDayStrip
                        Hairline()
                    }
                    .background(DomTheme.paper)
                }
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollPosition($position)
        .reportingScroll(to: $metrics)
        .onAppear { position.scrollTo(y: 7 * hourHeight) }
    }

    private var header: some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: gutter)
            ForEach(week, id: \.self) { day in
                Button { select(day) } label: {
                    HStack(spacing: 4) {
                        Text(day.start(in: .grid).formatted(.dateTime.weekday(.abbreviated)))
                            .font(.footnote)
                            .foregroundStyle(DomTheme.muted)
                        DayNumber(day: day, today: today, isSelected: day == focus)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                    .background(day == focus ? DomTheme.surface : .clear)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(
                    UpcomingDays.spokenLabel(
                        day: day, items: upcoming.days.calendarItems(on: day, today: today), today: today, calendar: .grid,
                        locale: .current
                    )
                )
                .accessibilityHint("Shows the day.")
                .accessibilityAddTraits(day == focus ? .isSelected : [])
            }
        }
        .padding(.bottom, 4)
    }

    private func stripItems(_ day: Day) -> [UpcomingItem] {
        let items = upcoming.days.calendarItems(on: day, today: today)
        let bars = items.filter { if case .event = $0.kind { $0.time == nil } else { false } }
        let others = items.filter { if case .event = $0.kind { false } else { true } }
        return bars + others
    }

    private var allDayStrip: some View {
        let rows = week.map { stripItems($0).count }.max() ?? 0
        return HStack(spacing: 0) {
            Color.clear.frame(width: gutter)
            ForEach(week, id: \.self) { day in
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(stripItems(day)) { stripLine($0, on: day) }
                }
                .padding(.vertical, 2)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .contentShape(.rect)
                .onTapGesture { select(day) }
                .simultaneousGesture(TapGesture(count: 2).onEnded { create(upcoming.newAllDayDraft(on: day)) })
            }
        }
        .frame(minHeight: CGFloat(max(rows, 1)) * (lineHeight + 2) + 4, alignment: .top)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func stripLine(_ item: UpcomingItem, on day: Day) -> some View {
        if case .event(let event) = item.kind {
            Button { open(event) } label: {
                AllDayBar(
                    title: item.title, segment: CalendarLayout.segment(of: event, on: day, rowStart: week[0], calendar: .grid)
                )
                .frame(height: lineHeight)
            }
            .buttonStyle(.plain)
        } else {
            CalendarLine(item: item, showsTime: true, lineLimit: 1, isOverdue: item.isOverdue(today: today))
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, minHeight: lineHeight, maxHeight: lineHeight, alignment: .leading)
        }
    }

    private var hours: some View {
        ZStack(alignment: .topLeading) {
            hourRows
            HStack(spacing: 0) {
                Color.clear.frame(width: gutter)
                ForEach(Array(week.enumerated()), id: \.element) { column, day in
                    if column > 0 { Hairline(axis: .vertical) }
                    dayColumn(day)
                }
            }
        }
    }

    private var hourRows: some View {
        VStack(spacing: 0) {
            ForEach(0..<24, id: \.self) { hour in
                ZStack(alignment: .topLeading) {
                    VStack(spacing: 0) {
                        Hairline()
                            .padding(.leading, hour == 0 ? 0 : gutter - 6)
                        Spacer(minLength: 0)
                    }
                    if hour > 0 {
                        Text(Self.label(hour))
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(DomTheme.muted)
                            .frame(width: gutter - 10, alignment: .trailing)
                            .offset(y: -8)
                    }
                }
                .frame(height: hourHeight)
            }
        }
        .accessibilityHidden(true)
    }

    private static func label(_ hour: Int) -> String {
        Calendar.grid.date(from: DateComponents(hour: hour))!
            .formatted(Date.FormatStyle(calendar: .grid, timeZone: Calendar.grid.timeZone).hour(.twoDigits(amPM: .omitted)).minute())
    }

    private struct Block: Identifiable {
        let item: UpcomingItem
        let event: CalendarEvent
        let start: Int
        let end: Int
        var lane = 0
        var count = 1
        var id: String { item.id }
    }

    private func blocks(on day: Day) -> [Block] {
        let minimumMinutes = Int(minimumBlock / hourHeight * 60) + 1
        var found: [Block] = upcoming.days.items(on: day).compactMap { item in
            guard case .event(let event) = item.kind, item.time != nil else { return nil }
            let start = CalendarLayout.minutes(of: event.start, on: day, calendar: .grid)
            let end = max(CalendarLayout.minutes(of: event.end, on: day, calendar: .grid), start + minimumMinutes)
            return Block(item: item, event: event, start: start, end: end)
        }
        let placed = CalendarLayout.lanes(found.map { (start: $0.start, end: $0.end) })
        for index in found.indices {
            found[index].lane = placed[index].lane
            found[index].count = placed[index].count
        }
        return found
    }

    private func dayColumn(_ day: Day) -> some View {
        GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                Color.clear.contentShape(.rect)
                ForEach(blocks(on: day)) { block in
                    let width = proxy.size.width / CGFloat(block.count)
                    let height = max(CGFloat(block.end - block.start) / 60 * hourHeight - 1, minimumBlock)
                    Button { open(block.event) } label: {
                        EventBlock(item: block.item, height: height)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Shows the event.")
                    .frame(width: width - 2, height: height)
                        .offset(x: CGFloat(block.lane) * width, y: CGFloat(block.start) / 60 * hourHeight)
                }
                if day == today { nowLine }
            }
            .onTapGesture { select(day) }
            .simultaneousGesture(SpatialTapGesture(count: 2).onEnded { tap in
                create(upcoming.newDraft(on: day, hour: min(max(Int(tap.location.y / hourHeight), 0), 23)))
            })
        }
        .frame(maxWidth: .infinity)
        .frame(height: 24 * hourHeight)
    }

    private var nowLine: some View {
        TimelineView(.everyMinute) { context in
            let minutes = CalendarLayout.minutes(of: context.date, on: today, calendar: .grid)
            ZStack(alignment: .leading) {
                Rectangle().fill(DomTheme.ink).frame(height: 1)
                Circle().fill(DomTheme.ink).frame(width: 6, height: 6).offset(x: -3)
            }
            .offset(y: CGFloat(minutes) / 60 * hourHeight - 3)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// A timed event in the hour grid: Surface fill, a 2 pt ink edge on the left, the time muted and the title in ink.
private struct EventBlock: View {
    let item: UpcomingItem
    let height: CGFloat

    var body: some View {
        let title = Text(item.title.isEmpty ? "No title" : item.title).foregroundStyle(DomTheme.ink)
        let time = item.time.map { Text($0.formatted(date: .omitted, time: .shortened)).monospacedDigit().foregroundStyle(DomTheme.muted) }
        Group {
            if height < 36 {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    if let time { time }
                    title.lineLimit(1)
                }
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    if let time { time }
                    title.lineLimit(max(Int((height - 20) / 14), 1))
                }
            }
        }
        .font(.caption)
        .padding(.leading, 8)
        .padding(.trailing, 4)
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(DomTheme.surface)
        .overlay(alignment: .leading) { Rectangle().fill(DomTheme.ink).frame(width: 2) }
        .clipShape(.rect(cornerRadius: 4, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            [item.time.map { $0.formatted(date: .omitted, time: .shortened) }, item.title.isEmpty ? "No title" : item.title]
                .compactMap { $0 }.joined(separator: ", ")
        )
    }
}
#endif
