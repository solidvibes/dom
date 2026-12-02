import DomCore
import SwiftUI

/// The month as Apple's iPhone month: weekday letters, a hairline between weeks, up to three marks a day, edge to edge. Tapping a day opens it; ‹ › and a swipe on the grid move a month.
struct MonthView: View {
    @Environment(AppModel.self) private var model
    @Environment(UpcomingModel.self) private var upcoming
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var forward = true

    private var today: Day { Day(date: .now, calendar: .grid) }
    private var month: CalendarMonth { CalendarMonth(containing: upcoming.focusDay) }

    var body: some View {
        let month = month
        VStack(spacing: 0) {
            PeriodHeader(title: Self.title(month), unit: "month", move: move, today: { go(to: today) })
            ScrollView {
                VStack(spacing: 12) {
                    ForEach(upcoming.off) { kind in
                        AccessRow(kind: kind)
                            .padding(20)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(DomTheme.surface, in: .rect(cornerRadius: 24, style: .continuous))
                            .padding(.horizontal, 20)
                    }
                    VStack(spacing: 0) {
                        weekdays
                        ZStack {
                            grid(month)
                                .id(month)
                                .transition(.period(forward: forward, reduceMotion: reduceMotion))
                        }
                        .clipped()
                    }
                    .periodSwipe(move)
                }
                .padding(.bottom, 20)
            }
        }
        .background(DomTheme.paper)
        .sensoryFeedback(.selection, trigger: month)
        .task(id: month) { await upcoming.show(.month(month)) }
        .onAppear { Task { await upcoming.show(.month(month)) } }
    }

    /// "M T W T F S S" from the device's first weekday. Hidden from VoiceOver: each day's label names its weekday.
    private var weekdays: some View {
        HStack(spacing: 0) {
            ForEach(Array(Calendar.grid.weekdaySymbols(veryShort: true).enumerated()), id: \.offset) { _, symbol in
                Text(symbol)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(DomTheme.muted)
                    .frame(maxWidth: .infinity)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.vertical, 4)
        .accessibilityHidden(true)
    }

    private func grid(_ month: CalendarMonth) -> some View {
        VStack(spacing: 0) {
            ForEach(CalendarGrid.weeks(of: month, calendar: .grid), id: \.first) { week in
                Hairline()
                HStack(spacing: 0) {
                    ForEach(week, id: \.self) { day in
                        DayCell(
                            day: day, items: upcoming.days.items(on: day), today: today, isOutside: !month.contains(day),
                            newEvent: newEvent(on: day)
                        ) {
                            open(day)
                        }
                    }
                }
            }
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
        go(to: Self.day(upcoming.focusDay, movedBy: step))
    }

    private func go(to target: Day) {
        guard target != upcoming.focusDay else { return }
        forward = target > upcoming.focusDay
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .snappy) {
            upcoming.focusDay = target
        }
    }

    /// The same day of another month, or that month's last day when it is shorter (31 January → 28 February).
    static func day(_ day: Day, movedBy months: Int) -> Day {
        let month = CalendarMonth(containing: day).adding(months: months)
        return Day(year: month.year, month: month.month, day: min(day.day, month.lastDay.day))!
    }

    /// "December 2026"
    static func title(_ month: CalendarMonth) -> String {
        month.firstDay.start(in: .grid)
            .formatted(Date.FormatStyle(calendar: .grid, timeZone: Calendar.grid.timeZone).month(.wide).year())
    }
}
