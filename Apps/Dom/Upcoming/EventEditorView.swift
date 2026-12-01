import DomCore
import SwiftUI

/// Adds or edits an event, the same on iPhone and Mac: title, place, all-day, starts, ends, repeat, calendar (only ones Dom
/// may write to), alert and notes. Add or Done stays off while something is wrong. A repeating event asks which ones to
/// save; cancelling with changes asks first.
struct EventEditorView: View {
    @Environment(UpcomingModel.self) private var upcoming
    let event: CalendarEvent?
    let original: EventDraft
    let keepsOtherAlerts: Bool
    let cancel: () -> Void
    let saved: (Bool) -> Void
    @State private var draft: EventDraft
    @State private var spans: [EventSpan] = []
    @State private var isAskingSpan = false
    @State private var isAskingDiscard = false
    @State private var isSaving = false
    @FocusState private var isTitleFocused: Bool

    init(
        event: CalendarEvent?, original: EventDraft, keepsOtherAlerts: Bool, cancel: @escaping () -> Void,
        saved: @escaping (Bool) -> Void
    ) {
        self.event = event
        self.original = original
        self.keepsOtherAlerts = keepsOtherAlerts
        self.cancel = cancel
        self.saved = saved
        _draft = State(initialValue: original)
    }

    private var problem: EventDraftProblem? { draft.problem(calendar: .grid) }
    private var isChanged: Bool { draft != original }

    var body: some View {
        Form {
            Section {
                TextField("Title", text: $draft.title)
                    .focused($isTitleFocused)
                    .frame(minHeight: 44)
                TextField("Location", text: $draft.location)
                    .frame(minHeight: 44)
            }
            .domRows()
            Section {
                Toggle("All-day", isOn: Binding(get: { draft.isAllDay }, set: { draft = draft.settingAllDay($0, calendar: .grid) }))
                    .tint(DomTheme.ink)
                    .frame(minHeight: 44)
                DatePicker(
                    "Starts", selection: Binding(get: { draft.start }, set: { draft = draft.movingStart(to: $0, calendar: .grid) }),
                    displayedComponents: components
                )
                .frame(minHeight: 44)
                .accessibilityIdentifier("event-starts")
                VStack(alignment: .leading, spacing: 4) {
                    DatePicker("Ends", selection: endBinding, displayedComponents: components)
                        .frame(minHeight: 44)
                    if problem == .endsBeforeStart {
                        Label("Ends before it starts.", systemImage: "exclamationmark.circle")
                            .font(.subheadline)
                            .foregroundStyle(DomTheme.error)
                    }
                }
                Picker("Repeat", selection: $draft.repeatRule) {
                    ForEach(repeatChoices, id: \.self) { Text($0.label).tag($0) }
                }
                .frame(minHeight: 44)
            }
            .domRows()
            .environment(\.calendar, .grid)
            .environment(\.timeZone, Calendar.grid.timeZone)
            Section {
                Picker("Calendar", selection: $draft.calendarID) {
                    ForEach(upcoming.writableCalendars) { Text("\($0.title) — \($0.account)").tag($0.id) }
                }
                .frame(minHeight: 44)
                if let chosen = upcoming.writableCalendars.first(where: { $0.id == draft.calendarID }), upcoming.isHidden(chosen) {
                    Text("\(chosen.title) is hidden in Upcoming, so this event won't show here.")
                        .font(.subheadline)
                        .foregroundStyle(DomTheme.muted)
                }
                Picker("Alert", selection: $draft.alert) {
                    ForEach(alertChoices, id: \.self) { Text($0.label(isAllDay: draft.isAllDay)).tag($0) }
                }
                .frame(minHeight: 44)
                if keepsOtherAlerts, draft.alert != original.alert {
                    Text("Its other alerts will be removed.")
                        .font(.subheadline)
                        .foregroundStyle(DomTheme.muted)
                }
            }
            .domRows()
            Section {
                TextField("Notes", text: $draft.notes, axis: .vertical)
                    .lineLimit(3...)
            }
            .domRows()
        }
        #if os(macOS)
        .formStyle(.grouped)
        #endif
        .domList()
        .navigationTitle(event == nil ? "New Event" : "Edit Event")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") {
                    if isChanged { isAskingDiscard = true } else { cancel() }
                }
                .confirmationDialog("Discard changes?", isPresented: $isAskingDiscard, titleVisibility: .visible) {
                    Button("Discard Changes", role: .destructive, action: cancel)
                    Button("Keep Editing", role: .cancel) {}
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(event == nil ? "Add" : "Done", action: save)
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(problem != nil || isSaving)
                    .confirmationDialog("Save changes to a repeating event?", isPresented: $isAskingSpan, titleVisibility: .visible) {
                        ForEach(spans, id: \.self) { span in
                            Button(span == .thisEvent ? "Save for This Event Only" : "Save for Future Events") { write(span) }
                        }
                        Button("Cancel", role: .cancel) {}
                    }
            }
        }
        .interactiveDismissDisabled(isChanged)
        .onChange(of: problem == .endsBeforeStart) { _, endsBefore in
            if endsBefore { AccessibilityNotification.Announcement("Ends before it starts.").post() }
        }
        .onAppear {
            if event == nil { isTitleFocused = true }
        }
    }

    private var components: DatePickerComponents { draft.isAllDay ? [.date] : [.date, .hourAndMinute] }

    /// All-day: the last day, which EventKit keeps as the midnight after it.
    private var endBinding: Binding<Date> {
        if draft.isAllDay {
            Binding(
                get: { draft.lastDay(calendar: .grid).start(in: .grid) },
                set: { draft = draft.settingLastDay(Day(date: $0, calendar: .grid), calendar: .grid) }
            )
        } else {
            $draft.end
        }
    }

    /// "Custom" only when the event already has a rule Dom can't show.
    private var repeatChoices: [EventRepeat] {
        [.never, .daily, .weekly, .monthly, .yearly] + (original.repeatRule == .custom ? [.custom] : [])
    }

    private var alertChoices: [EventAlert] {
        let choices = EventAlert.choices(isAllDay: draft.isAllDay)
        return choices.contains(draft.alert) ? choices : choices + [draft.alert]
    }

    /// A single event saves at once; a repeating one asks, offering only the spans the writer allows.
    private func save() {
        guard event != nil else { return write(.futureEvents) }
        let found = EventSpanChoice.forSave(
            isRepeating: original.repeatRule != .never, repeatChanged: draft.repeatRule != original.repeatRule,
            calendarChanged: draft.calendarID != original.calendarID
        )
        guard !found.isEmpty else { return write(.futureEvents) }
        spans = found
        isAskingSpan = true
    }

    private func write(_ span: EventSpan) {
        isSaving = true
        Task {
            let done = await upcoming.save(draft, editing: event, span: span)
            isSaving = false
            saved(done)
        }
    }
}

extension EventRepeat {
    var label: String {
        switch self {
        case .never: "Never"
        case .daily: "Every Day"
        case .weekly: "Every Week"
        case .monthly: "Every Month"
        case .yearly: "Every Year"
        case .custom: "Custom"
        }
    }

    /// "Repeats every week", for the event's details.
    var repeatsLine: String {
        switch self {
        case .never, .custom: "Repeats"
        case .daily: "Repeats every day"
        case .weekly: "Repeats every week"
        case .monthly: "Repeats every month"
        case .yearly: "Repeats every year"
        }
    }
}

extension EventAlert {
    /// "15 minutes before"; all-day: "On the day (09:00)".
    func label(isAllDay: Bool) -> String {
        let nine = Calendar.grid.date(from: DateComponents(hour: 9))!.formatted(date: .omitted, time: .shortened)
        switch self {
        case .none: return "None"
        case .custom: return "Custom"
        case .offset(let seconds):
            switch (isAllDay, seconds) {
            case (true, 32_400): return "On the day (\(nine))"
            case (true, -54_000): return "1 day before (\(nine))"
            case (true, -572_400): return "1 week before (\(nine))"
            case (false, 0): return "At time of event"
            case (false, -300): return "5 minutes before"
            case (false, -900): return "15 minutes before"
            case (false, -1_800): return "30 minutes before"
            case (false, -3_600): return "1 hour before"
            case (false, -86_400): return "1 day before"
            default: return "Custom"
            }
        }
    }
}
