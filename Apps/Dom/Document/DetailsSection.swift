import DomCore
import SwiftUI

/// From, type, subject, date and amount; text fields while editing.
struct DetailsSection: View {
    let details: DocumentDetails
    @Binding var edit: DetailsEdit?

    var body: some View {
        Section {
            if edit != nil {
                TextField("From", text: text(\.sender))
                TextField("Type", text: text(\.type))
                TextField("Subject", text: text(\.subject))
                OptionalDayField(title: "Date", day: day(\.documentDate))
                AmountField(amount: Binding(get: { edit?.amount }, set: { edit?.amount = $0 }))
            } else {
                LabeledContent("From") { Text(details.senderFull ?? details.sender ?? "Not set").foregroundStyle(DomTheme.muted) }
                LabeledContent("Type") { Text(details.type ?? "Not set").foregroundStyle(DomTheme.muted) }
                if let subject = details.subject {
                    LabeledContent("Subject") { Text(subject).foregroundStyle(DomTheme.muted) }
                }
                LabeledContent("Date") { Text(details.documentDate.map { DomFormat.day($0, withYear: true) } ?? "Not set").foregroundStyle(DomTheme.muted) }
                if let amount = details.amount {
                    LabeledContent("Amount") { Text(DomFormat.amount(amount)).foregroundStyle(DomTheme.muted) }
                }
            }
        } header: {
            SectionHeader(title: "Details")
        }
        .domRows()
    }

    private func text(_ field: WritableKeyPath<DetailsEdit, String?>) -> Binding<String> {
        Binding(get: { edit?[keyPath: field] ?? "" }, set: { edit?[keyPath: field] = $0 })
    }

    private func day(_ field: WritableKeyPath<DetailsEdit, Day?>) -> Binding<Day?> {
        Binding(get: { edit?[keyPath: field] ?? nil }, set: { edit?[keyPath: field] = $0 })
    }
}

/// A date that can be empty: "Add date" until one is set, then a date picker with a remove button.
struct OptionalDayField: View {
    let title: String
    @Binding var day: Day?

    var body: some View {
        if let current = day {
            HStack {
                DatePicker(title, selection: Binding(get: { Self.date(of: current) }, set: { day = Day(date: $0) }), displayedComponents: .date)
                Button {
                    day = nil
                } label: {
                    Label("Remove \(title.lowercased())", systemImage: "xmark.circle.fill")
                        .labelStyle(.iconOnly)
                        .foregroundStyle(.secondary)
                        .frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(.borderless)
            }
        } else {
            Button("Add \(title.lowercased())") { day = Day(date: .now) }
                .frame(minHeight: 44)
        }
    }

    static func date(of day: Day) -> Date {
        Calendar.current.date(from: DateComponents(year: day.year, month: day.month, day: day.day)) ?? .now
    }
}

/// An amount in the letter's currency (euros when Dom found none). Empty means no amount.
struct AmountField: View {
    let title: String
    @Binding var amount: Amount?
    @State private var text: String
    private let currency: String

    init(title: String = "Amount", amount: Binding<Amount?>) {
        self.title = title
        _amount = amount
        currency = amount.wrappedValue?.currency ?? "EUR"
        _text = State(initialValue: amount.wrappedValue.map { String(format: "%.2f", Double($0.minor) / 100) } ?? "")
    }

    var body: some View {
        LabeledContent(title) {
            HStack {
                TextField("0.00", text: $text)
                    .multilineTextAlignment(.trailing)
                    #if os(iOS)
                    .keyboardType(.decimalPad)
                    #endif
                    .onChange(of: text) { amount = Self.amount(from: text, currency: currency) }
                Text(currency)
                    .foregroundStyle(DomTheme.muted)
            }
        }
    }

    /// "84,20" and "84.20" both give 8420 cents; anything else is no amount.
    static func amount(from text: String, currency: String) -> Amount? {
        let cleaned = text.trimmingCharacters(in: .whitespaces).replacing(",", with: ".")
        guard var value = Decimal(string: cleaned, locale: Locale(identifier: "en_US_POSIX")), value >= 0 else { return nil }
        value *= 100
        var rounded = Decimal()
        NSDecimalRound(&rounded, &value, 0, .plain)
        return Amount(minor: NSDecimalNumber(decimal: rounded).int64Value, currency: currency)
    }
}
