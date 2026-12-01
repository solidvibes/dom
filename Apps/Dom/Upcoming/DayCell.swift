import DomCore
import SwiftUI

/// A day in the Week strip or the Month grid: its number and up to three marks (the Dom blue dot for a to-do, a ring for a
/// birthday, a muted dot for the rest; no calendar colours). Today is an ink circle.
/// One button for VoiceOver, which reads the day and its things. With `newEvent`, a long press offers New Event, and so does
/// an accessibility action.
struct DayCell: View {
    let day: Day
    let items: [UpcomingItem]
    let today: Day
    /// "Tue" above the number, in the Week strip.
    var weekday: String?
    /// A day of the month before or after, in the Month grid: muted, no marks.
    var isOutside = false
    var newEvent: (() -> Void)?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            DayCellLabel(day: day, items: items, today: today, weekday: weekday, isOutside: isOutside)
        }
        .buttonStyle(DayCellStyle())
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityLabel(UpcomingDays.spokenLabel(day: day, items: items, today: today, calendar: .grid, locale: .current))
        .accessibilityHint("Opens the day.")
        .accessibilityIdentifier("day-cell")
        .modifier(NewEventMenu(newEvent: newEvent))
        #if os(iOS)
        .accessibilityShowsLargeContentViewer {
            Text(day.day, format: .number.grouping(.never))
        }
        #endif
    }
}

private struct NewEventMenu: ViewModifier {
    let newEvent: (() -> Void)?

    func body(content: Content) -> some View {
        if let newEvent {
            content
                .contextMenu {
                    Button("New Event", systemImage: "plus", action: newEvent)
                }
                .accessibilityAction(named: "New event", newEvent)
        } else {
            content
        }
    }
}

private struct DayCellLabel: View {
    @Environment(\.isDayCellPressed) private var isPressed
    private let circle: CGFloat = 40
    let day: Day
    let items: [UpcomingItem]
    let today: Day
    let weekday: String?
    let isOutside: Bool

    private var isToday: Bool { day == today }

    var body: some View {
        VStack(spacing: 4) {
            if let weekday {
                Text(weekday)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(isPressed ? DomTheme.ink : DomTheme.muted)
            }
            Text(day.day, format: .number.grouping(.never))
                .font(.body.weight(isToday ? .semibold : .regular))
                .monospacedDigit()
                .foregroundStyle(numberColor)
                .frame(minWidth: circle, minHeight: circle)
                .background {
                    if isToday { Circle().fill(DomTheme.ink) }
                }
            DayMarks(marks: isOutside ? [] : UpcomingDays.marks(for: items))
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .padding(.vertical, 4)
        .contentShape(.rect)
    }

    /// Never muted text on Line: a pressed cell shows every number in ink.
    private var numberColor: Color {
        if isToday { return DomTheme.onPrimary }
        return isOutside && !isPressed ? DomTheme.muted : DomTheme.ink
    }
}

/// Up to three 6 pt marks in a row of fixed height, so the numbers above line up.
struct DayMarks: View {
    let marks: [DayMark]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(marks.enumerated()), id: \.offset) { _, mark in
                switch mark {
                case .domToDo:
                    Circle().fill(DomTheme.accent)
                case .other:
                    Circle().fill(DomTheme.muted)
                case .birthday:
                    Circle().strokeBorder(DomTheme.ink, lineWidth: 1.5)
                }
            }
            .frame(width: 6, height: 6)
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}

extension EnvironmentValues {
    @Entry fileprivate var isDayCellPressed = false
}

/// Pressed: the cell's fill goes to Line, as a pressed card does, and its text turns ink.
private struct DayCellStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .environment(\.isDayCellPressed, configuration.isPressed)
            .background(configuration.isPressed ? DomTheme.line : .clear)
    }
}

extension Calendar {
    /// The week's day names from its first weekday: "Mon", "Tue" … or, `veryShort`, "M", "T" ….
    func weekdaySymbols(veryShort: Bool) -> [String] {
        let symbols = veryShort ? veryShortStandaloneWeekdaySymbols : shortStandaloneWeekdaySymbols
        return Array(symbols[(firstWeekday - 1)...] + symbols[..<(firstWeekday - 1)])
    }
}
