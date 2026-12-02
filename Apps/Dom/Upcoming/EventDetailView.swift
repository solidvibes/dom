import DomCore
import SwiftUI

/// What the event sheet over Upcoming shows: an event's details, its editor straight away (a flight's Edit), or a new event.
enum EventSheet: Identifiable {
    case show(CalendarEvent)
    case edit(CalendarEvent)
    case add(EventDraft)

    var id: String {
        switch self {
        case .show(let event): "show/\(event.eventID)/\(event.start.timeIntervalSince1970)"
        case .edit(let event): "edit/\(event.eventID)/\(event.start.timeIntervalSince1970)"
        case .add: "add"
        }
    }
}

/// The event sheet: the details, and Edit swaps in the editor in the same sheet. A failed write shows its notice on the
/// sheet and keeps it open, so unsaved edits stay.
struct EventSheetView: View {
    @Environment(AppModel.self) private var model
    @Environment(UpcomingModel.self) private var upcoming
    let sheet: EventSheet
    @State private var editing: Editing?
    @State private var notice: Notice?

    private struct Editing {
        let event: CalendarEvent?
        let original: EventDraft
        let keepsOtherAlerts: Bool
    }

    init(sheet: EventSheet) {
        self.sheet = sheet
        if case .add(let draft) = sheet {
            _editing = State(initialValue: Editing(event: nil, original: draft, keepsOtherAlerts: false))
        }
    }

    var body: some View {
        NavigationStack {
            if let editing {
                EventEditorView(
                    event: editing.event, original: editing.original, keepsOtherAlerts: editing.keepsOtherAlerts,
                    cancel: cancelEditing, saved: saved
                )
            } else if case .show(let event) = sheet {
                EventDetailView(event: event, edit: { startEditing(event) }, close: close, deleted: deleted)
            } else {
                ProgressView().domScreen()
            }
        }
        .onAppear {
            if case .edit(let event) = sheet { startEditing(event) }
        }
        .sensoryFeedback(.warning, trigger: notice?.id) { _, id in id != nil }
        .alert(
            notice?.title ?? "",
            isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } }),
            presenting: notice
        ) { _ in
            Button("OK", role: .cancel) {
                // A flight's Edit that couldn't open has nothing behind it.
                if editing == nil, case .edit = sheet { close() }
            }
        } message: { notice in
            Text(notice.message)
        }
        #if os(macOS)
        .frame(minWidth: 440, minHeight: 520)
        #else
        .presentationDetents(editing == nil ? [.medium, .large] : [.large])
        #endif
    }

    private func startEditing(_ event: CalendarEvent) {
        guard let found = upcoming.draft(for: event) else {
            notice = Notice(title: "Couldn't open this event", message: "Check that Calendar works, then try again.")
            return
        }
        editing = Editing(event: event, original: found.draft, keepsOtherAlerts: found.keepsOtherAlerts)
    }

    private func cancelEditing() {
        if case .show = sheet {
            editing = nil
        } else {
            close()
        }
    }

    private func saved(_ done: Bool) {
        guard done else {
            notice = Notice(title: "Couldn't save this event", message: "Check that Calendar works, then try again.")
            return
        }
        // A flight's screen shows the event as it was; back to Upcoming, where it shows as saved.
        if case .edit = sheet { model.navigation.closeDocument() }
        close()
    }

    private func deleted(_ done: Bool) {
        guard done else {
            notice = Notice(title: "Couldn't delete this event", message: "Check that Calendar works, then try again.")
            return
        }
        close()
    }

    private func close() {
        upcoming.eventSheet = nil
    }
}

/// An event's details: when, repeat, calendar, place, alert and notes. Edit and Delete Event only when Dom may change it;
/// otherwise one line says why. Delete is always confirmed, and a repeating event asks which ones.
struct EventDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(UpcomingModel.self) private var upcoming
    let event: CalendarEvent
    let edit: () -> Void
    let close: () -> Void
    let deleted: (Bool) -> Void
    @State private var current: EventDraft?
    @State private var isConfirmingDelete = false
    @State private var isDeleting = false

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(event.title.isEmpty ? "No title" : event.title)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(DomTheme.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text(Self.when(event))
                        .foregroundStyle(DomTheme.ink)
                    if event.isRepeating {
                        Text(current.map { $0.repeatRule.repeatsLine } ?? "Repeats")
                            .foregroundStyle(DomTheme.muted)
                    }
                }
                .padding(.vertical, 4)
            }
            .domRows()
            Section {
                LabeledContent("Calendar") { Text(calendarName).foregroundStyle(DomTheme.muted) }
                if let location = event.location, !location.isEmpty {
                    LabeledContent("Location") { Text(location).foregroundStyle(DomTheme.muted) }
                }
                if let current, current.alert != .none {
                    LabeledContent("Alert") {
                        Text(current.alert.label(isAllDay: current.isAllDay)).foregroundStyle(DomTheme.muted)
                    }
                }
            }
            .domRows()
            if let notes = event.notes, !notes.isEmpty {
                Section {
                    Text(notes)
                        .foregroundStyle(DomTheme.ink)
                        .textSelection(.enabled)
                } header: {
                    Text("Notes").foregroundStyle(DomTheme.muted)
                }
                .domRows()
            }
            if let readOnly = event.readOnly {
                Section {
                    Text(Self.reason(readOnly))
                        .foregroundStyle(DomTheme.muted)
                    if readOnly == .letter, let id = event.documentID, model.library?.item(for: id) != nil {
                        Button("Open Letter") {
                            close()
                            model.navigation.open(id)
                        }
                        .frame(minHeight: 44)
                    }
                }
                .domRows()
            } else {
                Section {
                    Button(role: .destructive) {
                        isConfirmingDelete = true
                    } label: {
                        Label("Delete Event", systemImage: "trash")
                            .foregroundStyle(DomTheme.error)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.borderless)
                    .disabled(isDeleting)
                    .accessibilityIdentifier("delete-event")
                    .confirmationDialog("Delete this event?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
                        ForEach(EventSpanChoice.forDelete(isRepeating: event.isRepeating), id: \.self) { span in
                            Button(Self.deleteLabel(span, isRepeating: event.isRepeating), role: .destructive) { delete(span) }
                        }
                        Button("Cancel", role: .cancel) {}
                    }
                }
                .domRows()
            }
        }
        .domList()
        .navigationTitle("Event")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done", action: close)
            }
            if event.readOnly == nil {
                ToolbarItem(placement: .primaryAction) {
                    Button("Edit", action: edit)
                }
            }
        }
        .onAppear {
            if event.readOnly == nil { current = upcoming.draft(for: event)?.draft }
        }
    }

    private var calendarName: String {
        let account = upcoming.writableCalendars.first { $0.id == event.calendarID }?.account
            ?? upcoming.calendars.first { $0.kind == .events && $0.title == event.calendarTitle }?.account
        return [event.calendarTitle, account].compactMap { $0 }.joined(separator: " · ")
    }

    private func delete(_ span: EventSpan) {
        isDeleting = true
        Task {
            let done = await upcoming.delete(event, span: span)
            isDeleting = false
            deleted(done)
        }
    }

    static func deleteLabel(_ span: EventSpan, isRepeating: Bool) -> String {
        guard isRepeating else { return "Delete Event" }
        switch span {
        case .thisEvent: return "Delete This Event Only"
        case .futureEvents: return "Delete All Future Events"
        }
    }

    static func reason(_ readOnly: EventReadOnly) -> String {
        switch readOnly {
        case .calendar: "This calendar can't be changed."
        case .invitation: "Invitations can be changed in Calendar."
        case .letter: "This comes from a letter. Change its due date on the letter."
        }
    }

    /// "Tuesday 15 December · 10:30–11:30", "Saturday 5 December – Monday 7 December · All day".
    static func when(_ event: CalendarEvent) -> String {
        let calendar = Calendar.grid
        let today = Day(date: .now, calendar: calendar)
        let first = Day(date: event.start, calendar: calendar)
        let time = { (date: Date) in date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, calendar: calendar, timeZone: calendar.timeZone)) }
        if event.isAllDay {
            let last = max(first, EventDraft(isAllDay: true, start: event.start, end: event.end, calendarID: "").lastDay(calendar: calendar))
            let days = first == last ? DayView.title(first, today: today)
                : "\(DayView.title(first, today: today)) – \(DayView.title(last, today: today))"
            return "\(days) · All day"
        }
        let last = Day(date: event.end, calendar: calendar)
        if first == last || event.end == last.start(in: calendar) && last == first.adding(days: 1) {
            return "\(DayView.title(first, today: today)) · \(time(event.start))–\(time(event.end))"
        }
        return "\(DayView.title(first, today: today)) \(time(event.start)) – \(DayView.title(last, today: today)) \(time(event.end))"
    }
}
