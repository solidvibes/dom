import DomCore
import SwiftUI

/// The whole card: every section with every line, where each value came from (a value from a letter opens it), the
/// owner's own lines, and the deadlines. Opened at a section when one is given.
struct CardPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .subheadline) private var dot: CGFloat = 8
    let id: CardID
    let slot: String?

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
                .task(id: slot) {
                    guard let slot else { return }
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
                fieldRow(field).id(field.id == slot.fields.first?.id ? slot.id : "\(slot.id)/\(field.id)")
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
        } header: {
            SectionHeader(title: slot.heading)
        }
        .domRows()
    }

    @ViewBuilder
    private func fieldRow(_ field: CardField) -> some View {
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
        }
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
