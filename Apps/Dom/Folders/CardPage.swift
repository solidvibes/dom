import DomCore
import SwiftUI

/// The whole card: every section with every line, where each value came from (a value from a letter opens it), the
/// owner's own lines, and the deadlines. Opened at a section when one is given. Each section has Edit and, once a
/// letter changed it, History; the ⋯ menu renames the card, marks it sold or current, and adds or removes sections.
struct CardPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .subheadline) private var dot: CGFloat = 8
    let id: CardID
    let slot: String?
    @State private var editing: CardSlot?
    @State private var history: String?
    @State private var removing: CardSlot?
    @State private var isRenaming = false
    @State private var newTitle = ""
    @State private var isMarkingPast = false

    var body: some View {
        if let card = model.card(id) {
            ScrollViewReader { proxy in
                Form {
                    Section {
                        header(card)
                            .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                            .listRowBackground(Color.clear)
                    }
                    ForEach(card.slots, id: \.id) { slot in
                        section(slot, of: card)
                    }
                }
                #if os(macOS)
                .formStyle(.grouped)
                #endif
                .domList()
                .navigationTitle(card.shortTitle)
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .primaryAction) { menu(card) }
                }
                .sheet(item: $editing) { slot in
                    CardEditView(id: card.id, slot: slot)
                }
                .sheet(item: Binding(get: { history.map(HistoryTarget.init) }, set: { history = $0?.id })) { target in
                    SlotHistoryView(id: card.id, slotID: target.id)
                }
                .sheet(isPresented: $isMarkingPast) {
                    MarkPastView(id: card.id, kind: card.kind)
                }
                .confirmationDialog(
                    removing.map { "Remove \($0.heading) from this card?" } ?? "",
                    isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                    titleVisibility: .visible,
                    presenting: removing
                ) { slot in
                    Button("Remove \(slot.heading)", role: .destructive) {
                        Task { await model.cardEdits.removeSection(slot, of: card.id) }
                    }
                    Button("Cancel", role: .cancel) {}
                } message: { _ in
                    Text("Its values stay with \(Flavor.current.appName). Add the section again to bring them back.")
                }
                .alert("Rename card", isPresented: $isRenaming) {
                    TextField("Name", text: $newTitle)
                    Button("Rename") {
                        Task { await model.cardEdits.rename(card.id, to: newTitle) }
                    }
                    .disabled(newTitle.trimmingCharacters(in: .whitespaces).isEmpty)
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("The card's file gets the new name too.")
                }
                .sensoryFeedback(.success, trigger: model.cardEdits.changed)
                .task(id: slot) {
                    guard let slot else { return }
                    // While the page is still being pushed its rows have estimated heights, and a scroll lands too far.
                    try? await Task.sleep(for: .milliseconds(400))
                    withAnimation(reduceMotion ? nil : .smooth) { proxy.scrollTo(slot, anchor: .top) }
                }
            }
            .accessibilityIdentifier("card-page")
        } else if model.load == .loaded {
            ContentUnavailableView(
                "Card not found",
                systemImage: "rectangle.on.rectangle.slash",
                description: Text("It isn't in your \(Flavor.current.folderName) folder any more, or iCloud hasn't brought it to this device yet.")
            )
            .domScreen()
        } else {
            ProgressView().domScreen()
        }
    }

    private func header(_ card: Card) -> some View {
        let thing = CardsHome.thing(card, today: Day(date: .now))
        return VStack(alignment: .leading, spacing: 4) {
            Text(thing.title)
                .font(.title.weight(.semibold))
                .foregroundStyle(DomTheme.ink)
                .accessibilityAddTraits(.isHeader)
            if let subtitle = CardWords.subtitle(thing) {
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(DomTheme.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func section(_ slot: CardSlot, of card: Card) -> some View {
        Section {
            ForEach(slot.fields, id: \.id) { field in
                // The first line carries the section's ID, so opening at a section scrolls to its top.
                fieldRow(field, says: slot.sources?.letterSays[field.id], slot: slot)
                    .id(field.id == slot.fields.first?.id ? slot.id : "\(slot.id)/\(field.id)")
            }
            ForEach(Array(card.notes(in: slot).enumerated()), id: \.offset) { _, note in
                Text(note)
                    .font(.subheadline)
                    .foregroundStyle(DomTheme.ink)
            }
            ForEach(Deadline.next(card: card, slot: slot, today: Day(date: .now)).values.sorted { $0.day < $1.day }, id: \.title) { deadline in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Circle()
                        .fill(DomTheme.accent)
                        .frame(width: dot, height: dot)
                        .accessibilityHidden(true)
                    Text("\(deadline.title): \(DomFormat.day(deadline.day, withYear: true))")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(DomTheme.ink)
                }
                .accessibilityElement(children: .combine)
            }
            if let sources = slot.sources, !sources.history.isEmpty || !sources.letterSays.isEmpty {
                Button {
                    history = slot.id
                } label: {
                    HStack {
                        Text("History")
                            .foregroundStyle(DomTheme.ink)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(DomTheme.muted)
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                    .contentShape(.rect)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("History, \(slot.heading)")
                .accessibilityIdentifier("slot-history-button")
            }
        } header: {
            HStack(alignment: .firstTextBaseline) {
                SectionHeader(title: slot.heading)
                Button {
                    editing = slot
                } label: {
                    Text("Edit")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(DomTheme.ink)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.borderless)
                .textCase(nil)
                .disabled(slot.fields.isEmpty)
                .accessibilityLabel("Edit \(slot.heading)")
            }
        }
        .domRows()
    }

    @ViewBuilder
    private func fieldRow(_ field: CardField, says: CardSources.LetterSays?, slot: CardSlot) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            let value = field.value.map(DomFormat.fact) ?? "not known yet"
            LabeledContent(field.label) {
                Text(value)
                    .monospacedDigit()
                    .foregroundStyle(field.value == nil ? DomTheme.muted : DomTheme.ink)
                    .multilineTextAlignment(.trailing)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(field.label)
            .accessibilityValue(value)
            origin(field.origin)
            if let says, field.origin == .owner {
                Button {
                    history = slot.id
                } label: {
                    HStack(spacing: 4) {
                        Text("Letter says \(SlotHistoryView.display(says.value, type: field.type))")
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .accessibilityHidden(true)
                    }
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(DomTheme.ink)
                    .frame(minHeight: 44, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.borderless)
                .accessibilityHint("Shows the history, where you can use it.")
            }
        }
    }

    private func menu(_ card: Card) -> some View {
        let choices = CardEditor.sectionsToAdd(for: card)
        return Menu {
            Button("Rename", systemImage: "pencil") {
                newTitle = card.title
                isRenaming = true
            }
            if card.status.isCurrent {
                Button("Mark as \(card.kind?.pastWord ?? "ended")", systemImage: "archivebox") { isMarkingPast = true }
            } else {
                Button("Mark as current", systemImage: "arrow.uturn.backward") {
                    Task { await model.cardEdits.setStatus(.current, of: card.id) }
                }
            }
            Menu("Add section", systemImage: "plus") {
                ForEach(choices.filter { $0.isRemoved || $0.isStarter }) { choice in
                    Button(choice.isRemoved ? "\(choice.name) (removed)" : choice.name) {
                        Task { await model.cardEdits.addSection(choice, to: card.id) }
                    }
                }
                Menu("More sections") {
                    ForEach(choices.filter { !$0.isRemoved && !$0.isStarter }) { choice in
                        Button(choice.name) {
                            Task { await model.cardEdits.addSection(choice, to: card.id) }
                        }
                    }
                }
            }
            if !card.slots.isEmpty {
                Menu("Remove section", systemImage: "minus") {
                    ForEach(card.slots, id: \.id) { slot in
                        Button(slot.heading, role: .destructive) { removing = slot }
                    }
                }
            }
        } label: {
            Label("More", systemImage: "ellipsis")
        }
        .disabled(model.cardEdits.isWorking)
        .accessibilityIdentifier("card-menu")
    }

    @ViewBuilder
    private func origin(_ origin: CardField.Origin) -> some View {
        switch origin {
        case .empty:
            EmptyView()
        case .owner:
            Text("you typed this")
                .font(.footnote)
                .foregroundStyle(DomTheme.muted)
        case .letter(let letter):
            if let letter, model.library?.item(for: letter.id) != nil {
                Button {
                    model.navigation.show(.document(letter.id))
                } label: {
                    HStack(spacing: 4) {
                        Text("from \(CardWords.letter(letter, model: model))")
                            .multilineTextAlignment(.leading)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .accessibilityHidden(true)
                    }
                    .font(.footnote)
                    .foregroundStyle(DomTheme.muted)
                    .frame(minHeight: 44, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.borderless)
                .accessibilityHint("Opens the letter.")
                .accessibilityIdentifier("card-value-source")
            } else {
                Text(letter.map { "from \(CardWords.letter($0, model: model))" } ?? "from a letter")
                    .font(.footnote)
                    .foregroundStyle(DomTheme.muted)
            }
        }
    }
}

/// The section whose history sheet is open.
private struct HistoryTarget: Identifiable {
    let id: String
}

/// "Mark as sold": the day it ended, today unless changed; the card then folds into Earlier and makes no reminders.
private struct MarkPastView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let id: CardID
    let kind: CardKind?
    @State private var date = Date.now

    private var word: String { kind?.pastWord ?? "ended" }

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("Day", selection: $date, in: ...Date.now, displayedComponents: .date)
                    .frame(minHeight: 44)
            }
            .formStyle(.grouped)
            .domList()
            .navigationTitle("Mark as \(word)")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        Task {
                            await model.cardEdits.setStatus(.past(word, Day(date: date)), of: id)
                            dismiss()
                        }
                    }
                    .disabled(model.cardEdits.isWorking)
                }
            }
        }
        .presentationDetents([.medium])
        #if os(macOS)
        .frame(minWidth: 360, minHeight: 220)
        #endif
    }
}
