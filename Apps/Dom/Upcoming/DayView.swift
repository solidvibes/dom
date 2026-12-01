import DomCore
import SwiftUI

/// One day's things, with the same rows as the List. On today, overdue reminders come first.
struct DayView: View {
    @Environment(UpcomingModel.self) private var upcoming
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var forward = true

    private var day: Day { upcoming.focusDay }
    private var today: Day { Day(date: .now, calendar: .grid) }

    var body: some View {
        VStack(spacing: 0) {
            PeriodHeader(title: Self.title(day, today: today), unit: "day", move: move, today: { go(to: today) })
            ZStack {
                content
                    .id(day)
                    .transition(.period(forward: forward, reduceMotion: reduceMotion))
            }
            .clipped()
        }
        .background(DomTheme.paper)
        .task(id: day) { await upcoming.show(.day(day)) }
    }

    @ViewBuilder
    private var content: some View {
        if upcoming.window?.contains(day) == true {
            list
        } else {
            ProgressView()
                .domScreen()
        }
    }

    private var list: some View {
        let items = upcoming.days.items(on: day)
        let overdue = day == today ? upcoming.days.overdue : []
        return RouteList {
            if !upcoming.off.isEmpty {
                Section {
                    ForEach(upcoming.off) { AccessRow(kind: $0) }
                }
                .domRows()
            }
            if !overdue.isEmpty {
                Section {
                    ForEach(overdue) { UpcomingItemRow(item: $0, showsDay: false) }
                } header: {
                    SectionHeader(title: "Overdue", count: overdue.count)
                }
                .domRows()
            }
            Section {
                if items.isEmpty {
                    Text("Nothing on this day.")
                        .foregroundStyle(DomTheme.muted)
                } else {
                    ForEach(items) { UpcomingItemRow(item: $0, showsDay: false) }
                }
            }
            .domRows()
        }
        .refreshable { await upcoming.load() }
    }

    private func move(_ step: Int) {
        go(to: day.adding(days: step))
    }

    private func go(to target: Day) {
        guard target != day else { return }
        forward = target > day
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .snappy) {
            upcoming.focusDay = target
        }
    }

    /// "Tuesday 15 December"; another year adds it: "Friday 15 January 2027".
    static func title(_ day: Day, today: Day) -> String {
        let style = Date.FormatStyle(calendar: .grid, timeZone: Calendar.grid.timeZone).weekday(.wide).day().month(.wide)
        let date = day.start(in: .grid)
        return day.year == today.year ? date.formatted(style) : date.formatted(style.year())
    }
}
