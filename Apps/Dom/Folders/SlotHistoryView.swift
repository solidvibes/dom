import DomCore
import SwiftUI

/// One section's history: what a newer letter says about a value the owner typed ("Use it"), the values now, and
/// each earlier letter's values with one button that brings them all back ("Use these values"). Both offer Undo.
struct SlotHistoryView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let id: CardID
    let slotID: String

    var body: some View {
        NavigationStack {
            Group {
                if let card = model.card(id), let slot = card.slot(slotID) {
                    content(card, slot)
                } else {
                    ContentUnavailableView("Section not found", systemImage: "clock.arrow.circlepath", description: Text("It isn't on this card any more."))
                        .domScreen()
                }
            }
            .navigationTitle(title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .accessibilityIdentifier("slot-history")
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 420)
        #endif
    }

    private var title: String {
        guard let card = model.card(id), let slot = card.slot(slotID) else { return "History" }
        return "\(card.shortTitle) · \(slot.heading)"
    }

    private func content(_ card: Card, _ slot: CardSlot) -> some View {
        let sources = slot.sources
        let says = (sources?.letterSays ?? [:]).compactMap { fieldID, says in slot.field(fieldID).map { ($0, says) } }
            .sorted { $0.0.line < $1.0.line }
        let history = Array((sources?.history ?? []).reversed())
        return Form {
            if !says.isEmpty {
                Section {
                    ForEach(says, id: \.0.id) { field, says in
                        letterSays(field, says, slot: slot)
                    }
                } header: {
                    SectionHeader(title: "Letter says")
                }
                .domRows()
            }
            Section {
                ForEach(slot.fields.filter { $0.text != nil }, id: \.id) { field in
                    VStack(alignment: .leading, spacing: 2) {
                        valueRow(field.label, Self.display(field.text!, type: field.type))
                        Text(origin(field.origin))
                            .font(.footnote)
                            .foregroundStyle(DomTheme.muted)
                    }
                }
                if slot.fields.allSatisfy({ $0.text == nil }) {
                    Text("Nothing on this section yet.")
                        .foregroundStyle(DomTheme.muted)
                }
            } header: {
                SectionHeader(title: "Now")
            }
            .domRows()
            ForEach(Array(history.enumerated()), id: \.offset) { _, entry in
                Section {
                    ForEach(entry.fields.sorted { line(of: $0.key, in: slot) < line(of: $1.key, in: slot) }, id: \.key) { fieldID, text in
                        valueRow(label(of: fieldID, in: slot), Self.display(text, type: type(of: fieldID, in: slot)))
                    }
                    let use = entry.fields.count == 1 ? "Use this value" : "Use these values"
                    Button(use) {
                        Task {
                            dismiss()
                            await model.cardEdits.useHistory(entry, slot: slot.id, of: card.id)
                        }
                    }
                    .buttonStyle(SecondaryButtonStyle(onCard: true, isMain: true))
                    .padding(.vertical, 4)
                    .disabled(model.cardEdits.isWorking)
                    .accessibilityLabel("\(use), \(entryTitle(entry))")
                } header: {
                    SectionHeader(title: entryTitle(entry))
                }
                .domRows()
            }
            if history.isEmpty && says.isEmpty {
                Section {
                    Text("No earlier values yet. When a letter changes a value, the old one stays here.")
                        .foregroundStyle(DomTheme.muted)
                }
                .domRows()
            }
        }
        .formStyle(.grouped)
        .domList()
    }

    private func letterSays(_ field: CardField, _ says: CardSources.LetterSays, slot: CardSlot) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            valueRow(field.label, Self.display(says.value, type: field.type))
            Text("\(CardWords.letter(says.letter, model: model)) · you typed \(field.text.map { Self.display($0, type: field.type) } ?? "nothing")")
                .font(.footnote)
                .foregroundStyle(DomTheme.muted)
            Button("Use it") {
                Task {
                    dismiss()
                    await model.cardEdits.useLetterValue(slot: slot.id, field: field.id, of: id)
                }
            }
            .buttonStyle(SecondaryButtonStyle(onCard: true, isMain: true))
            .padding(.vertical, 4)
            .disabled(model.cardEdits.isWorking)
            .accessibilityLabel("Use it, \(field.label) \(Self.display(says.value, type: field.type))")
        }
    }

    private func valueRow(_ label: String, _ value: String) -> some View {
        LabeledContent(label) {
            Text(value)
                .monospacedDigit()
                .foregroundStyle(DomTheme.ink)
                .multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(value)
    }

    /// "Kestrel insurance policy, Nov 2025", or "You typed" for the owner's own earlier value.
    private func entryTitle(_ entry: CardSources.HistoryEntry) -> String {
        entry.letter.map { CardWords.letter($0, model: model).capitalizedFirst } ?? "You typed"
    }

    private func origin(_ origin: CardField.Origin) -> String {
        switch origin {
        case .empty: ""
        case .owner: "you typed this"
        case .letter(let letter?): "from \(CardWords.letter(letter, model: model))"
        case .letter(nil): "from a letter"
        }
    }

    /// A field no longer on the card still shows, by its catalogue label.
    private func label(of fieldID: String, in slot: CardSlot) -> String {
        slot.field(fieldID)?.label ?? slot.section?.field(fieldID)?.label ?? fieldID
    }

    private func type(of fieldID: String, in slot: CardSlot) -> FactFieldType? {
        slot.field(fieldID)?.type ?? slot.section?.field(fieldID)?.type
    }

    private func line(of fieldID: String, in slot: CardSlot) -> Int {
        slot.field(fieldID)?.line ?? .max
    }

    static func display(_ text: String, type: FactFieldType?) -> String {
        type.flatMap { FactValue(cardText: text, as: $0) }.map(DomFormat.fact) ?? text
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
