import DomCore
import SwiftUI

/// A strip of the seven days, then the week's things grouped by day. Tapping a day opens it; ‹ › and a swipe on the strip
/// move a week.
struct WeekView: View {
    @Environment(AppModel.self) private var model
    @Environment(UpcomingModel.self) private var upcoming
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var forward = true

    private var today: Day { Day(date: .now, calendar: .grid) }
    private var week: [Day] { CalendarGrid.weekDays(containing: upcoming.focusDay, calendar: .grid) }

    var body: some View {
        let week = week
        VStack(spacing: 0) {
            PeriodHeader(title: Self.title(week, today: today), unit: "week", move: move, today: { go(to: today) })
            ZStack {
                strip(week)
                    .id(week[0])
                    .transition(.period(forward: forward, reduceMotion: reduceMotion))
            }
            .clipped()
            .periodSwipe(move)
            .padding(.horizontal, 8)
            .padding(.bottom, 4)
            Hairline()
            agenda(week)
        }
        .background(DomTheme.paper)
        .sensoryFeedback(.selection, trigger: week[0])
        .task(id: week[0]) { await upcoming.show(.week(week[0])) }
        .onAppear { Task { await upcoming.show(.week(week[0])) } }
    }

    private func strip(_ week: [Day]) -> some View {
        let names = Calendar.grid.weekdaySymbols(veryShort: false)
        return HStack(spacing: 0) {
            ForEach(Array(week.enumerated()), id: \.element) { index, day in
                DayCell(
                    day: day, items: upcoming.days.items(on: day), today: today, weekday: names[index], newEvent: newEvent(on: day)
                ) { open(day) }
            }
        }
    }

    @ViewBuilder
    private func agenda(_ week: [Day]) -> some View {
        if upcoming.window.map({ $0.contains(week[0]) && $0.contains(week[6]) }) == true {
            let days = week.filter { !upcoming.days.items(on: $0).isEmpty }
            RouteList {
                if !upcoming.off.isEmpty {
                    Section {
                        ForEach(upcoming.off) { AccessRow(kind: $0) }
                    }
                    .domRows()
                }
                if days.isEmpty {
                    Text("Nothing this week.")
                        .foregroundStyle(DomTheme.muted)
                        .domRows()
                }
                ForEach(days, id: \.self) { day in
                    let items = upcoming.days.items(on: day)
                    Section {
                        ForEach(items) { UpcomingItemRow(item: $0, showsDay: false) }
                    } header: {
                        SectionHeader(title: DayView.title(day, today: today), count: items.count)
                    }
                    .domRows()
                }
            }
            .refreshable { await upcoming.load() }
        } else {
            ProgressView()
                .domScreen()
        }
    }

    /// Long-press New Event; none without a calendar Dom can write to.
    private func newEvent(on day: Day) -> (() -> Void)? {
        guard upcoming.defaultCalendarID != nil else { return nil }
        return { upcoming.eventSheet = upcoming.newDraft(on: day).map(EventSheet.add) }
    }

    private func open(_ day: Day) {
        upcoming.focusDay = day
        model.navigation.show(.day)
    }

    private func move(_ step: Int) {
        go(to: upcoming.focusDay.adding(days: 7 * step))
    }

    private func go(to target: Day) {
        guard target != upcoming.focusDay else { return }
        forward = target > upcoming.focusDay
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .snappy) {
            upcoming.focusDay = target
        }
    }

    /// "7–13 December", "28 December – 3 January", and the year when it isn't this one: "4–10 January 2027".
    static func title(_ week: [Day], today: Day) -> String {
        let first = week[0].start(in: .grid)
        let last = week[6].start(in: .grid)
        var style = Date.IntervalFormatStyle(calendar: .grid, timeZone: Calendar.grid.timeZone).day().month(.wide)
        if week[0].year != today.year || week[6].year != today.year { style = style.year() }
        return (first..<last).formatted(style)
    }
}
