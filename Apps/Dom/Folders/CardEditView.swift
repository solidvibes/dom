import DomCore
import SwiftUI

/// Edit one section of a card: every `Label:` line, the owner's own ones too. What he types is his: letters never
/// write over it. A value that doesn't read for its field says how to write it, and Done waits until it does.
struct CardEditView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let id: CardID
    let slot: CardSlot
    @State private var texts: [String: String]
    @State private var isDiscarding = false
    private let today = Day(date: .now)

    init(id: CardID, slot: CardSlot) {
        self.id = id
        self.slot = slot
        _texts = State(initialValue: Dictionary(uniqueKeysWithValues: slot.fields.map { ($0.id, $0.text ?? "") }))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(slot.fields, id: \.id) { field in
                        fieldEditor(field)
                    }
                } footer: {
                    Text("What you type stays as you wrote it: letters never change it. Dom keeps the old value in History.")
                        .foregroundStyle(DomTheme.muted)
                }
            }
            .formStyle(.grouped)
            .domList()
            .navigationTitle(slot.heading)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if changes.isEmpty { dismiss() } else { isDiscarding = true }
                    }
                    .confirmationDialog("Discard your changes?", isPresented: $isDiscarding) {
                        Button("Discard Changes", role: .destructive) { dismiss() }
                        Button("Keep Editing", role: .cancel) {}
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: save)
                        .keyboardShortcut(.return, modifiers: .command)
                        .disabled(hasProblem || model.cardEdits.isWorking)
                }
            }
            .interactiveDismissDisabled(!changes.isEmpty)
        }
        .accessibilityIdentifier("card-edit")
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 360)
        #endif
    }

    @ViewBuilder
    private func fieldEditor(_ field: CardField) -> some View {
        let text = Binding(get: { texts[field.id] ?? "" }, set: { texts[field.id] = $0 })
        let problem = problem(field)
        VStack(alignment: .leading, spacing: 4) {
            LabeledContent {
                TextField(field.label, text: text, prompt: Text(Self.example(field.type)))
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    .autocorrectionDisabled(field.type != nil && field.type != .text)
                    #if os(iOS)
                    .keyboardType(field.type == .number ? .decimalPad : .default)
                    .textInputAutocapitalization(field.type == nil || field.type == .text ? .sentences : .never)
                    #endif
                    .accessibilityLabel(field.label)
                    .accessibilityHint(problem ?? "")
            } label: {
                Text(field.label)
                    .foregroundStyle(DomTheme.ink)
            }
            .frame(minHeight: 44)
            if let problem {
                Text(problem)
                    .font(.footnote)
                    .foregroundStyle(DomTheme.ink)
                    .accessibilityHidden(true)
            }
        }
    }

    /// "Write a date like 2027-12-31", "Keep it to 60 characters.": only for a changed value that doesn't read.
    private func problem(_ field: CardField) -> String? {
        guard let text = texts[field.id], text != (field.text ?? ""),
              CardEditor.check(text, type: field.type, today: today) == .notValid
        else { return nil }
        return switch field.type {
        case .day: "Write a date like 2027-12-31."
        case .amount: "Write an amount like 1212.00 EUR."
        case .period: "Write a period like 1 month or 3 months."
        case .number: "Write a number like 68."
        case .text, nil: "Keep it to \(FactRules.maxText) characters."
        }
    }

    private static func example(_ type: FactFieldType?) -> String {
        switch type {
        case .day: "2027-12-31"
        case .amount: "1212.00 EUR"
        case .period: "1 month"
        case .number: "68"
        case .text, nil: "not known yet"
        }
    }

    private var changes: [String: String] {
        slot.fields.reduce(into: [:]) { changes, field in
            if let text = texts[field.id], text != (field.text ?? "") { changes[field.id] = text }
        }
    }

    private var hasProblem: Bool {
        slot.fields.contains { problem($0) != nil }
    }

    private func save() {
        let changes = changes
        guard !changes.isEmpty else {
            dismiss()
            return
        }
        Task {
            if await model.cardEdits.save(changes, slot: slot.id, of: id) { dismiss() }
        }
    }
}
