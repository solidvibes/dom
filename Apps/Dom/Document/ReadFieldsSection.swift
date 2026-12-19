import DomCore
import DomSorting
import SwiftUI

extension ReadField {
    /// "Due" for a letter with nothing to pay.
    func label(_ details: DocumentDetails) -> String {
        switch self {
        case .sender: "From"
        case .amount: "Amount"
        case .payBy: details.payment == .toPay ? "Pay by" : "Due"
        case .payTo: "Pay to"
        case .iban: "IBAN"
        case .reference: "Reference"
        case .objectBy: "Object by"
        case .appointment: "Appointment"
        }
    }

    /// The value as it is shown, or `nil` when Dom found none.
    func value(_ details: DocumentDetails) -> String? {
        switch self {
        case .sender: details.sender
        case .amount: details.amount.map(DomFormat.amount)
        case .payBy: details.dueDate.map { DomFormat.day($0, withYear: true) }
        case .payTo: details.paymentDetails?.recipient
        case .iban: details.paymentDetails?.iban.map(PaymentDetails.grouped)
        case .reference: details.paymentDetails?.reference
        case .objectBy: details.objectBy.map { DomFormat.day($0, withYear: true) }
        case .appointment:
            if let appointment = details.appointment, let due = details.dueDate { "\(DomFormat.weekday(due)), \(appointment.text)" } else { nil }
        }
    }

    /// What a screen reader says for the value: a full date, never "18 Dec".
    func spokenValue(_ details: DocumentDetails) -> String? {
        switch self {
        case .payBy: details.dueDate.map(Self.spoken)
        case .objectBy: details.objectBy.map(Self.spoken)
        case .iban: details.paymentDetails?.iban.map { PaymentDetails.grouped($0) }
        default: value(details)
        }
    }

    private static func spoken(_ day: Day) -> String {
        (Calendar.current.date(from: DateComponents(year: day.year, month: day.month, day: day.day)) ?? .now)
            .formatted(.dateTime.day().month(.wide).year())
    }
}

/// "What Dom read" as one block: label, value, "You corrected this" when it is yours, or "Not found" and an Add button,
/// a hairline between rows. A tap opens a small sheet for that one field. Used on the letter page (one list row) and on
/// the iPhone's "Letter saved" screen.
struct ReadFieldRows: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let item: LibraryItem
    let details: DocumentDetails
    @State private var editing: ReadField?
    @State private var saves = 0
    @State private var moved: String?

    private var corrections: Corrections { model.library?.corrections[details.id] ?? Corrections() }

    var body: some View {
        let fields = ReadField.shown(
            for: details, corrections: corrections, readOnline: details.readWith.map { ReaderKind(model: $0.model).isOnline } ?? false
        )
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(fields.enumerated()), id: \.element.id) { index, field in
                row(field)
                if index < fields.count - 1 {
                    Divider().overlay(DomTheme.line)
                }
            }
            if let moved {
                Label(moved, systemImage: "bell")
                    .font(.subheadline)
                    .foregroundStyle(DomTheme.muted)
                    .frame(minHeight: 44, alignment: .leading)
                    .accessibilityIdentifier("reminder-moved")
                    .transition(.opacity)
            }
        }
        .sheet(item: $editing) { field in
            CorrectFieldSheet(field: field, details: details) { change in
                let outcome = await model.details.correct(change, for: item)
                guard outcome.saved else { return false }
                saves += 1
                if let day = outcome.reminderMovedTo { show("Reminder moved to \(DomFormat.day(day))") }
                return true
            }
        }
        .sensoryFeedback(.success, trigger: saves)
    }

    private func row(_ field: ReadField) -> some View {
        let label = field.label(details)
        let value = field.value(details)
        let corrected = corrections.entry(field.correction) != nil
        return Button {
            editing = field
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(label)
                        .font(.footnote)
                        .foregroundStyle(DomTheme.muted)
                    Text(value ?? "Not found")
                        .font(field == .iban ? .body.monospaced() : .body)
                        .foregroundStyle(value == nil ? DomTheme.muted : DomTheme.ink)
                        .multilineTextAlignment(.leading)
                    if corrected {
                        Text("You corrected this")
                            .font(.footnote)
                            .foregroundStyle(DomTheme.muted)
                    }
                }
                Spacer(minLength: 8)
                if value == nil {
                    Text("Add")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(DomTheme.ink)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .background(DomTheme.chip, in: .capsule)
                } else {
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(DomTheme.muted)
                        .accessibilityHidden(true)
                }
            }
            .frame(minHeight: 44)
            .padding(.vertical, 2)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.spoken(label: label, value: field.spokenValue(details), corrected: corrected))
        .accessibilityHint(value == nil ? "Adds it" : "Corrects it")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("read-field-\(field.rawValue)")
    }

    /// "Pay by, 18 December 2026, you corrected this" / "Pay to, not found".
    static func spoken(label: String, value: String?, corrected: Bool) -> String {
        [label, value ?? "not found", corrected ? "you corrected this" : nil].compactMap { $0 }.joined(separator: ", ")
    }

    private func show(_ message: String) {
        withAnimation(reduceMotion ? nil : .smooth) { moved = message }
        AccessibilityNotification.Announcement(message).post()
        Task {
            try? await Task.sleep(for: .seconds(4))
            withAnimation(reduceMotion ? nil : .smooth) { if moved == message { moved = nil } }
        }
    }
}

/// The letter page's block, above Payment.
struct ReadFieldsSection: View {
    let item: LibraryItem
    let details: DocumentDetails

    var body: some View {
        Section {
            ReadFieldRows(item: item, details: details)
        } header: {
            SectionHeader(title: "What Dom read")
        } footer: {
            Text("Tap a field to correct it. Your corrections stay when Dom reads the letter again.")
                .font(.footnote)
                .foregroundStyle(DomTheme.muted)
        }
        .domRows()
    }
}
