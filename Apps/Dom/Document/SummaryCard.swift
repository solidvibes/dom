import DomCore
import SwiftUI

/// The top of a letter: where it stands, who sent it, what it is, amount and due date, then the to-do and its switches.
/// Flat Surface, no glass; on the Mac the grouped form's own box is the card. Turning a switch off removes only the reminder or event Dom made, and an edit doesn't bring it back.
struct SummaryCard: View {
    @Environment(AppModel.self) private var model
    @ScaledMetric(relativeTo: .title) private var tracking: CGFloat = -0.4
    @ScaledMetric(relativeTo: .body) private var padding: CGFloat = 24
    let item: LibraryItem
    let details: DocumentDetails
    @State private var isChanging = false
    @State private var switched = 0

    private var today: Day { Day(date: .now) }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            header
            if details.amount != nil || details.dueDate != nil {
                FlowLayout(spacing: 12) { largeChips }
            }
            PaymentControl(item: item, details: details)
            Divider().overlay(DomTheme.line)
            toDo
        }
        #if os(macOS)
        .padding(.vertical, 12)
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        #else
        .padding(min(padding, 32))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DomTheme.surface, in: .rect(cornerRadius: 28, style: .continuous))
        #endif
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(status)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(DomTheme.muted)
            if model.waitsForICloud(details.id) {
                Label("Waiting for iCloud to finish syncing this letter", systemImage: "icloud")
                    .font(.subheadline)
                    .foregroundStyle(DomTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            } else if let readAgain = ReadAgainStatus(details, heartbeat: model.heartbeat, now: .now) {
                ReadAgainLine(status: readAgain, id: details.id)
            }
            if details.state == .needsLook {
                VStack(alignment: .leading, spacing: 4) {
                    Label(InboxRow.reason(details.needsLookReason), systemImage: "exclamationmark.circle")
                        .font(.body)
                        .foregroundStyle(DomTheme.ink)
                    Text("Check the details and fix them with Edit.")
                        .font(.subheadline)
                        .foregroundStyle(DomTheme.muted)
                }
                .accessibilityElement(children: .combine)
            }
            Text(details.sender ?? "Sender not found")
                .font(.title.weight(.semibold))
                .tracking(tracking)
                .foregroundStyle(details.sender == nil ? DomTheme.muted : DomTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let kind = [details.type, details.subject].compactMap({ $0 }).nilIfEmpty {
                Text(kind.joined(separator: " · "))
                    .font(.body)
                    .foregroundStyle(DomTheme.muted)
            }
            if let summary = details.summary {
                Text(summary)
                    .font(.subheadline)
                    .foregroundStyle(DomTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("letter-summary")
            }
            if let date = details.documentDate {
                Text("Letter of \(DomFormat.day(date, withYear: true))")
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(DomTheme.muted)
            }
            if let readWith = details.readWith, let place = readWith.place {
                Text(Self.readOn(model: readWith.model, place: place))
                    .font(.footnote)
                    .foregroundStyle(DomTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("read-on")
            }
        }
    }

    /// "Read on this iPhone with Mistral.", "Read on your Mac with Gemma 4."
    static func readOn(model: String, place: ReadPlace) -> String {
        #if os(iOS)
        let here = ReadPlace.iPhone
        #else
        let here = ReadPlace.mac
        #endif
        let device = switch place {
        case .iPhone: place == here ? "this iPhone" : "your iPhone"
        case .mac: place == here ? "this Mac" : "your Mac"
        }
        return "Read on \(device) with \(ReaderKind.name(of: model))."
    }

    @ViewBuilder
    private var largeChips: some View {
        if let amount = details.amount {
            LargeChip(value: DomFormat.amount(amount), caption: "Amount")
        }
        if let due = details.dueDate {
            let date = DomFormat.day(due, withYear: true)
            if DueState.of(details, today: today) == .past {
                LargeChip(value: "Was due \(date)", caption: "Due", style: .past)
            } else {
                LargeChip(value: date, caption: "Due")
            }
        }
    }

    @ViewBuilder
    private var toDo: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let toDo = details.toDo {
                Label(toDo, systemImage: "checklist")
                    .font(.headline)
                    .foregroundStyle(DomTheme.ink)
                    .accessibilityAddTraits(.isHeader)
            }
            if let appointment = details.appointment, let due = details.dueDate {
                Label("Appointment · \(DomFormat.weekday(due)), \(appointment.text)", systemImage: "clock")
                    .font(details.toDo == nil ? .headline : .body)
                    .monospacedDigit()
                    .foregroundStyle(DomTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("appointment-line")
            }
            if details.toDo != nil || (details.appointment != nil && details.dueDate != nil) {
                VStack(alignment: .leading, spacing: 4) {
                    Toggle("Reminder in \(Flavor.current.toDoLabel) list", isOn: Binding(
                        get: { details.reminder != nil },
                        set: { on in change { await model.details.setReminder(on, for: details.id) } }
                    ))
                    if DueState.showsPastLine(details: details, today: today) {
                        hint("This date has passed, so Dom made no reminder. You can still turn one on.")
                    }
                }
            } else {
                Label("Nothing to do", systemImage: "checkmark.circle")
                    .font(.headline)
                    .foregroundStyle(DomTheme.ink)
                hint("Add a to-do with Edit to get a reminder.")
            }
            if details.dueDate != nil {
                Toggle("Show on calendar", isOn: Binding(
                    get: { details.calendarEvent != nil },
                    set: { on in change { await model.details.setEvent(on, for: details.id) } }
                ))
            } else if details.toDo != nil {
                hint("Add a due date with Edit to show it on the calendar.")
            }
        }
        .disabled(isChanging)
        .sensoryFeedback(.selection, trigger: switched)
    }

    private func hint(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(DomTheme.muted)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// "Ready to file", "Needs a look", "Filed in Work › Norvik GmbH".
    private var status: String {
        switch item.status {
        case .ready: "Ready to file"
        case .needsLook: "Needs a look"
        case .beingRead: "Being read"
        case .filed, .ownFile: "Filed in \(FolderPath.display(of: item.folder))"
        }
    }

    private func change(_ action: @escaping () async -> Void) {
        switched += 1
        isChanging = true
        Task {
            await action()
            isChanging = false
        }
    }
}

private extension Array {
    var nilIfEmpty: Self? { isEmpty ? nil : self }
}

private extension ReadAgainStatus {
    var offersTryAgain: Bool {
        switch self {
        case .failed, .stalled: true
        case .waiting, .reading, .sorterAway, .done: false
        }
    }
}

/// Where a read again stands, in words: in line, being read now (with a spinner), Dom Sorter not seen, failed or
/// waited too long with Try again, or done just now.
private struct ReadAgainLine: View {
    @Environment(AppModel.self) private var model
    let status: ReadAgainStatus
    let id: DocumentID
    @State private var isAsking = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if status == .reading {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Image(systemName: icon)
                }
                Text(status.text(appName: Flavor.current.appName, now: .now))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.subheadline)
            .foregroundStyle(DomTheme.ink)
            .accessibilityElement(children: .combine)
            if status.offersTryAgain {
                Button("Try again") {
                    isAsking = true
                    Task {
                        await model.details.readAgain(id)
                        isAsking = false
                    }
                }
                .buttonStyle(SecondaryButtonStyle(onCard: true))
                .disabled(isAsking)
            }
        }
    }

    private var icon: String {
        switch status {
        case .waiting, .reading: "clock"
        case .sorterAway, .stalled(.readerAway, _): "moon.zzz"
        case .stalled, .failed: "exclamationmark.circle"
        case .done: "checkmark.circle"
        }
    }
}
