import DomCore
import SwiftUI

/// While editing: the kind (None removes the facts), the thing, the kind's fields, up to 3 extra facts, and the Replaces row.
/// Changing the kind keeps the fields whose key the new kind has. Dom Sorter never writes over facts fixed here.
struct FactsEditor: View {
    @Environment(AppModel.self) private var model
    let details: DocumentDetails
    @Binding var edit: DetailsEdit?

    private var facts: Facts? { edit?.facts }

    var body: some View {
        Section {
            Picker("Kind", selection: kind) {
                Text("None").tag(FactKind?.none)
                ForEach(FactKind.allCases, id: \.self) { Text($0.label).tag(FactKind?.some($0)) }
            }
            if let facts {
                TextField("Thing", text: thing)
                ForEach(facts.kind.fields, id: \.key) { field in
                    fieldRow(field)
                }
                .id(facts.kind)
                extraRows(facts)
            }
            if let old = model.replacedLetter(of: details) {
                replacesRow(old)
            }
        } header: {
            SectionHeader(title: "Facts")
        } footer: {
            if facts != nil {
                Text("Facts you fix here stay as you set them.")
                    .foregroundStyle(DomTheme.muted)
            }
        }
        .domRows()
    }

    // MARK: Kind and thing

    private var kind: Binding<FactKind?> {
        Binding(
            get: { edit?.facts?.kind },
            set: { new in
                guard let new else {
                    edit?.facts = nil
                    return
                }
                guard var current = edit?.facts else {
                    edit?.facts = Facts(kind: new)
                    return
                }
                current.kind = new
                current.fields = current.fields.filter { new.field($0.key) != nil }
                edit?.facts = current
            }
        )
    }

    private var thing: Binding<String> {
        Binding(
            get: { edit?.facts?.thing ?? "" },
            set: { edit?.facts?.thing = $0.isEmpty ? nil : $0 }
        )
    }

    // MARK: Fields

    @ViewBuilder
    private func fieldRow(_ field: FactField) -> some View {
        switch field.type {
        case .text:
            TextField(field.label, text: Binding(
                get: { edit?.facts?.text(field.key) ?? "" },
                set: { edit?.facts?[field.key] = $0.isEmpty ? nil : .text($0) }
            ))
        case .day:
            OptionalDayField(title: field.label, day: Binding(
                get: { edit?.facts?.day(field.key) },
                set: { edit?.facts?[field.key] = $0.map(FactValue.day) }
            ))
        case .amount:
            AmountField(title: field.label, amount: Binding(
                get: { edit?.facts?.amount(field.key) },
                set: { edit?.facts?[field.key] = $0.map(FactValue.amount) }
            ))
        case .number:
            NumberField(title: field.label, number: Binding(
                get: { edit?.facts?.number(field.key) },
                set: { edit?.facts?[field.key] = $0.map(FactValue.number) }
            ))
        case .period:
            PeriodField(title: field.label, period: Binding(
                get: { edit?.facts?.period(field.key) },
                set: { edit?.facts?[field.key] = $0.map(FactValue.period) }
            ))
        }
    }

    // MARK: Extra facts

    @ViewBuilder
    private func extraRows(_ facts: Facts) -> some View {
        ForEach(facts.extra.indices, id: \.self) { index in
            HStack {
                TextField("Label", text: Binding(
                    get: { edit?.facts?.extra[safe: index]?.label ?? "" },
                    set: { if edit?.facts?.extra.indices.contains(index) == true { edit?.facts?.extra[index].label = $0 } }
                ))
                TextField("Value", text: Binding(
                    get: { edit?.facts?.extra[safe: index]?.value ?? "" },
                    set: { if edit?.facts?.extra.indices.contains(index) == true { edit?.facts?.extra[index].value = $0 } }
                ))
                .multilineTextAlignment(.trailing)
                Button {
                    if edit?.facts?.extra.indices.contains(index) == true { edit?.facts?.extra.remove(at: index) }
                } label: {
                    Label("Remove extra fact", systemImage: "xmark.circle.fill")
                        .labelStyle(.iconOnly)
                        .foregroundStyle(.secondary)
                        .frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(.borderless)
            }
        }
        if facts.extra.count < FactRules.maxExtra {
            Button("Add extra fact") {
                edit?.facts?.extra.append(ExtraFact(label: "", value: ""))
            }
            .frame(minHeight: 44)
        }
    }

    // MARK: Replaces

    private func replacesRow(_ old: DocumentDetails) -> some View {
        HStack {
            Text("Replaces \(ReplacementsToCheck.title(old))")
            Spacer(minLength: 8)
            Button("Remove") {
                Task { await model.details.removeReplaces(for: details.id) }
            }
            .buttonStyle(.borderless)
            .frame(minWidth: 44, minHeight: 44)
            .accessibilityHint("This letter no longer replaces that one.")
        }
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

/// A plain number (square metres, rooms). Empty means not set; "72,5" and "72.5" both read.
private struct NumberField: View {
    let title: String
    @Binding var number: Double?
    @State private var text: String

    init(title: String, number: Binding<Double?>) {
        self.title = title
        _number = number
        _text = State(initialValue: number.wrappedValue.map(DomFormat.number) ?? "")
    }

    var body: some View {
        LabeledContent(title) {
            TextField("0", text: $text)
                .multilineTextAlignment(.trailing)
                #if os(iOS)
                .keyboardType(.decimalPad)
                #endif
                .onChange(of: text) { number = Self.number(from: text) }
        }
    }

    static func number(from text: String) -> Double? {
        Double(text.trimmingCharacters(in: .whitespaces).replacing(",", with: "."))
    }
}

/// A notice period: "Add notice" until one is set, then a count (1 to 36), a unit and a remove button.
private struct PeriodField: View {
    let title: String
    @Binding var period: FactPeriod?

    var body: some View {
        if let current = period {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                HStack {
                    Stepper(value: Binding(get: { current.count }, set: { period?.count = $0 }), in: FactRules.periodCounts) {
                        Text(DomFormat.period(current)).monospacedDigit()
                    }
                    Picker("Unit", selection: Binding(get: { current.unit }, set: { period?.unit = $0 })) {
                        ForEach(FactPeriod.Unit.allCases, id: \.self) { Text($0.rawValue.capitalized + "s").tag($0) }
                    }
                    .labelsHidden()
                    Button {
                        period = nil
                    } label: {
                        Label("Remove \(title.lowercased())", systemImage: "xmark.circle.fill")
                            .labelStyle(.iconOnly)
                            .foregroundStyle(.secondary)
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .buttonStyle(.borderless)
                }
            }
        } else {
            Button("Add \(title.lowercased())") { period = FactPeriod(count: 1, unit: .month) }
                .frame(minHeight: 44)
        }
    }
}
