import DomCore
import SwiftUI

/// One field of a letter, corrected in a small sheet. Save stays off until the value is valid; `save` returns whether
/// it was saved, and the sheet closes then.
struct CorrectFieldSheet: View {
    @Environment(\.dismiss) private var dismiss
    let field: ReadField
    let details: DocumentDetails
    let save: (FieldCorrection) async -> Bool
    @State private var text: String
    @State private var amount: Amount?
    @State private var day: Day?
    @State private var start: Date
    @State private var end: Date
    @State private var isSaving = false
    @FocusState private var isFocused: Bool

    init(field: ReadField, details: DocumentDetails, save: @escaping (FieldCorrection) async -> Bool) {
        self.field = field
        self.details = details
        self.save = save
        _text = State(initialValue: Self.currentText(of: field, in: details))
        _amount = State(initialValue: details.amount)
        _day = State(initialValue: field == .objectBy ? details.objectBy : details.dueDate)
        let window = details.appointment
        _start = State(initialValue: Self.date(window?.start ?? TimeOfDay(hour: 9, minute: 0)!))
        _end = State(initialValue: Self.date(window?.end ?? TimeOfDay(hour: 10, minute: 0)!))
    }

    private static func currentText(of field: ReadField, in details: DocumentDetails) -> String {
        switch field {
        case .sender: details.sender ?? ""
        case .payTo: details.paymentDetails?.recipient ?? ""
        case .reference: details.paymentDetails?.reference ?? ""
        case .iban: details.paymentDetails?.iban.map(PaymentDetails.grouped) ?? ""
        default: ""
        }
    }

    private var title: String { field.label(details) }
    private var hasValue: Bool { field.value(details) != nil }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    editor
                } footer: {
                    if let problem {
                        Label(problem, systemImage: "exclamationmark.circle")
                            .font(.footnote)
                            .foregroundStyle(DomTheme.error)
                            .accessibilityIdentifier("field-problem")
                    }
                }
                .domRows()
                if hasValue {
                    Section {
                        Button("Remove \(title.lowercased())", role: .destructive) { submit(remove: true) }
                            .frame(minHeight: 44)
                            .disabled(isSaving)
                    }
                    .domRows()
                }
            }
            .domList()
            .navigationTitle(title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { submit(remove: false) }
                        .disabled(!isValid || isSaving)
                        .accessibilityIdentifier("save-field")
                }
            }
        }
        #if os(iOS)
        .presentationDetents([.medium, .large])
        #else
        .frame(minWidth: 380, minHeight: 280)
        #endif
        .onAppear { isFocused = true }
    }

    @ViewBuilder
    private var editor: some View {
        switch field {
        case .sender, .payTo, .reference:
            TextField(title, text: $text)
                .focused($isFocused)
                .submitLabel(.done)
                .accessibilityIdentifier("field-text")
        case .iban:
            TextField("DE00 0000 0000 0000 0000 00", text: $text)
                .font(.body.monospaced())
                .focused($isFocused)
                .autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.characters)
                #endif
                .accessibilityLabel("IBAN")
                .accessibilityIdentifier("field-text")
        case .amount:
            AmountField(title: title, amount: $amount)
        case .payBy, .objectBy:
            DatePicker(title, selection: Binding(get: { OptionalDayField.date(of: day ?? Day(date: .now)) }, set: { day = Day(date: $0) }), displayedComponents: .date)
                .frame(minHeight: 44)
        case .appointment:
            DatePicker("Start", selection: $start, displayedComponents: .hourAndMinute)
                .frame(minHeight: 44)
            DatePicker("End", selection: $end, displayedComponents: .hourAndMinute)
                .frame(minHeight: 44)
        }
    }

    private var problem: String? {
        switch field {
        case .iban:
            let iban = Self.compact(text)
            return iban.isEmpty || LetterPayment.isValidIBAN(iban) ? nil : "This IBAN doesn't check out. Check it against the letter."
        case .appointment:
            return Self.time(start) < Self.time(end) ? nil : "The end has to be after the start."
        default:
            return nil
        }
    }

    private var isValid: Bool {
        switch field {
        case .sender, .payTo, .reference: !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .iban: LetterPayment.isValidIBAN(Self.compact(text))
        case .amount: amount != nil
        case .payBy, .objectBy: true
        case .appointment: problem == nil
        }
    }

    private func submit(remove: Bool) {
        isSaving = true
        Task {
            let saved = await save(change(remove: remove))
            isSaving = false
            if saved { dismiss() }
        }
    }

    private func change(remove: Bool) -> FieldCorrection {
        switch field {
        case .sender: .sender(remove ? nil : text)
        case .payTo: .recipient(remove ? nil : text)
        case .reference: .reference(remove ? nil : text)
        case .iban: .iban(remove ? nil : text)
        case .amount: .amount(remove ? nil : amount)
        case .payBy: .dueDate(remove ? nil : day ?? Day(date: .now))
        case .objectBy: .objectBy(remove ? nil : day ?? Day(date: .now))
        case .appointment: .appointment(remove ? nil : Appointment(start: Self.time(start), end: Self.time(end)))
        }
    }

    private static func compact(_ text: String) -> String {
        text.filter { !$0.isWhitespace }.uppercased()
    }

    private static func date(_ time: TimeOfDay) -> Date {
        time.date(on: Day(date: .now), calendar: .current) ?? .now
    }

    private static func time(_ date: Date) -> TimeOfDay {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return TimeOfDay(hour: parts.hour ?? 0, minute: parts.minute ?? 0) ?? TimeOfDay(hour: 0, minute: 0)!
    }
}
