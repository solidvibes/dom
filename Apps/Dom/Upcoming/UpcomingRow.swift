import DomCore
import SwiftUI

/// One thing coming up: an event (a plane for a flight), a reminder with its tick, or a birthday with photo or initials.
/// Dom's own to-dos get a button that opens their document; a card's deadline, one that opens the card.
struct UpcomingRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.routeZoom) private var zoom
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .headline) private var dot: CGFloat = 8
    let item: UpcomingItem
    let document: DocumentID?
    /// `.card(id, slot:)` for a card's deadline reminder.
    var card: Route?
    /// Off in Day and Week, whose headers name the day.
    var showsDay = true
    var tick: (() -> Void)?

    /// A to-do in Dom's own list: marked with the blue dot, always next to its words.
    private var isDomToDo: Bool {
        if case .reminder(let reminder) = item.kind { return reminder.isInDomList }
        return false
    }

    var body: some View {
        HStack(spacing: 12) {
            leading
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    if isDomToDo {
                        Circle()
                            .fill(DomTheme.accent)
                            .frame(width: dot, height: dot)
                            .accessibilityHidden(true)
                    }
                    Text(item.title.isEmpty ? "No title" : item.title)
                        .font(.headline)
                }
                Text(Self.subtitle(of: item, today: Day(date: .now, calendar: .grid), showsDay: showsDay))
                    .font(.subheadline)
                    .foregroundStyle(DomTheme.muted)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                    .minimumScaleFactor(0.85)
                    .allowsTightening(true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            if let document {
                Button {
                    model.navigation.show(.document(document))
                } label: {
                    Image(systemName: "doc.text")
                        .font(.title3)
                        .foregroundStyle(DomTheme.ink)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.borderless)
                .routeZoomSource(.document(document), in: zoom)
                .accessibilityLabel("Open document")
            } else if let card {
                Button {
                    model.navigation.show(card)
                } label: {
                    Image(systemName: "rectangle.stack")
                        .font(.title3)
                        .foregroundStyle(DomTheme.ink)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Open card")
                .help("Open card")
            }
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private var leading: some View {
        switch item.kind {
        case .reminder where tick == nil:
            Image(systemName: "list.bullet")
                .font(.title3)
                .foregroundStyle(DomTheme.muted)
                .frame(width: 44, height: 44)
                .accessibilityHidden(true)
        case .reminder:
            Button {
                tick?()
            } label: {
                Image(systemName: "circle")
                    .font(.title2)
                    .foregroundStyle(DomTheme.ink)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Mark as done")
            .accessibilityValue(item.title)
        case .birthday(let birthday, _):
            Avatar(birthday: birthday)
        case .event(let event) where event.flight != nil:
            Image(systemName: "airplane")
                .font(.title3)
                .foregroundStyle(DomTheme.muted)
                .frame(width: 44, height: 44)
                .accessibilityLabel("Flight")
        case .event:
            Image(systemName: "calendar")
                .font(.title3)
                .foregroundStyle(DomTheme.muted)
                .frame(width: 44, height: 44)
                .accessibilityHidden(true)
        }
    }

    /// "09:30 · Work", "Tue 4 Nov · All day · Home", "Overdue since 3 Nov · Dom", "Turns 34".
    static func subtitle(of item: UpcomingItem, today: Day, showsDay: Bool) -> String {
        var parts: [String] = []
        if let day = item.day {
            if day < today, case .reminder = item.kind {
                parts.append("Overdue since \(DomFormat.day(day))")
            } else if showsDay, item.section != .today {
                parts.append(DomFormat.weekday(day))
            }
        }
        switch item.kind {
        case .event(let event):
            parts.append(item.time.map { $0.formatted(date: .omitted, time: .shortened) } ?? "All day")
            parts.append(event.calendarTitle)
        case .reminder(let reminder):
            if let time = item.time { parts.append(time.formatted(date: .omitted, time: .shortened)) }
            parts.append(reminder.listTitle)
        case .birthday(_, let turns):
            parts.append(turns.map { "Turns \($0)" } ?? "Birthday")
        }
        return parts.joined(separator: " · ")
    }
}

/// The contact's photo, or their initials in a circle.
private struct Avatar: View {
    let birthday: Birthday

    var body: some View {
        Group {
            if let data = birthday.thumbnail, let image = Image(data: data) {
                image.resizable().scaledToFill()
            } else {
                Text(birthday.initials)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(DomTheme.ink)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(DomTheme.surface)
            }
        }
        .frame(width: 44, height: 44)
        .clipShape(.circle)
        .accessibilityHidden(true)
    }
}

private extension Image {
    init?(data: Data) {
        #if os(iOS)
        guard let image = UIImage(data: data) else { return nil }
        self.init(uiImage: image)
        #else
        guard let image = NSImage(data: data) else { return nil }
        self.init(nsImage: image)
        #endif
    }
}
