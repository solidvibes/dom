import DomCore
import SwiftUI

/// The words cards share on the folder home and the card page.
@MainActor
enum CardWords {
    /// "Kestrel insurance policy, Nov 2026", from the letter's details; "a letter, Nov 2026" when they're unknown.
    static func letter(_ letter: CardLetter, model: AppModel) -> String {
        let details = model.library?.item(for: letter.id)?.details
        let words = [details?.sender, details?.type?.lowercased()].compactMap(\.self).joined(separator: " ")
        return "\(words.isEmpty ? "a letter" : words), \(DomFormat.month(letter.day))"
    }

    /// "from Kestrel insurance policy, Nov 2026", "you typed this", "not known yet".
    static func source(_ source: CardsHome.Source, model: AppModel) -> String {
        switch source {
        case .letter(let letter?): "from \(Self.letter(letter, model: model))"
        case .letter(nil): "from a letter"
        case .owner: "you typed this"
        case .notKnown: "not known yet"
        }
    }

    /// "Cancel by 30 Nov 2027", "Due 1 Mar 2036", "Expires 31 Jan 2030".
    static func deadline(_ deadline: CardsHome.RowDeadline) -> String {
        let day = DomFormat.day(deadline.day, withYear: true)
        return switch deadline.rule {
        case .cancel: "Cancel by \(day)"
        case .due: "Due \(day)"
        case .expires: "Expires \(day)"
        }
    }

    /// "sold 2023" for a past card.
    static func status(_ status: CardStatus) -> String? {
        guard case .past(let words, let day) = status else { return nil }
        return [words, day.map { String($0.year) }].compactMap(\.self).filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// "K-AB 1234 · 2019", or "Opel Corsa · sold 2023" for a past card.
    static func subtitle(_ thing: CardsHome.Thing) -> String? {
        let parts = [thing.subtitle, status(thing.status)].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// "Lindenstr. 12, 10115 Berlin · 72 m²": a number takes the unit its label ends with; read out as "72 square metres".
    static func values(_ fields: [CardField], spoken: Bool = false) -> String {
        fields.compactMap { field in
            guard let value = field.value else { return nil }
            let text = DomFormat.fact(value)
            guard case .number = value, let unit = unit(of: field.label) else { return text }
            return "\(text) \(spoken ? spokenUnits[unit, default: unit] : unit)"
        }
        .joined(separator: " · ")
    }

    private static let spokenUnits = ["m²": "square metres"]

    /// "Size (m²)" → "m²".
    private static func unit(of label: String) -> String? {
        guard label.hasSuffix(")"), let open = label.lastIndex(of: "(") else { return nil }
        let unit = label[label.index(after: open)..<label.index(before: label.endIndex)]
        return unit.isEmpty ? nil : String(unit)
    }

    /// The letter a source opens, when it is in the folder.
    static func letterID(_ source: CardsHome.Source, model: AppModel) -> DocumentID? {
        guard case .letter(let letter?) = source, model.library?.item(for: letter.id) != nil else { return nil }
        return letter.id
    }
}

/// One card on a folder home, flat on Surface: "VW Golf" over "K-AB 1234 · 2019", then one row per section with
/// its values, where they come from and a Dom-blue dot line for a deadline. A row opens the card at that section;
/// a source opens its letter.
struct CardSummary: View {
    @Environment(AppModel.self) private var model
    @ScaledMetric(relativeTo: .body) private var padding: CGFloat = 20
    @ScaledMetric(relativeTo: .headline) private var tracking: CGFloat = -0.2
    let thing: CardsHome.Thing

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                model.navigation.show(.card(thing.id, slot: nil))
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(thing.title)
                        .font(.headline)
                        .tracking(tracking)
                        .foregroundStyle(DomTheme.ink)
                    if let subtitle = CardWords.subtitle(thing) {
                        Text(subtitle)
                            .font(.subheadline)
                            .foregroundStyle(DomTheme.muted)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .accessibilityHint("Opens the card.")
            .accessibilityIdentifier("card-title")
            ForEach(thing.rows) { row in
                DomTheme.line.frame(height: 1)
                CardSummaryRow(card: thing.id, row: row)
            }
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DomTheme.surface, in: .rect(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("card-summary")
    }
}

private struct CardSummaryRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .subheadline) private var dot: CGFloat = 8
    let card: CardID
    let row: CardsHome.Row

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button {
                model.navigation.show(.card(card, slot: row.id))
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    headingAndValues
                    if let deadline = row.deadline {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Circle()
                                .fill(DomTheme.accent)
                                .frame(width: dot, height: dot)
                                .accessibilityHidden(true)
                            Text(CardWords.deadline(deadline))
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(DomTheme.ink)
                        }
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken)
            .accessibilityHint("Opens the card at this section.")
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("card-row")
            source
        }
    }

    @ViewBuilder
    private var headingAndValues: some View {
        let values = CardWords.values(row.values)
        if dynamicTypeSize.isAccessibilitySize {
            Text(row.heading).font(.subheadline.weight(.semibold)).foregroundStyle(DomTheme.ink)
            if !values.isEmpty { Text(values).font(.subheadline).foregroundStyle(DomTheme.ink) }
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(row.heading).font(.subheadline.weight(.semibold)).foregroundStyle(DomTheme.ink)
                Spacer(minLength: 8)
                Text(values)
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(DomTheme.ink)
                    .multilineTextAlignment(.trailing)
            }
        }
    }

    @ViewBuilder
    private var source: some View {
        let words = CardWords.source(row.source, model: model)
        if let letter = CardWords.letterID(row.source, model: model) {
            Button {
                model.navigation.show(.document(letter))
            } label: {
                Text(words)
                    .font(.footnote)
                    .underline()
                    .foregroundStyle(DomTheme.muted)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the letter.")
            .accessibilityIdentifier("card-source")
        } else {
            Text(words)
                .font(.footnote)
                .foregroundStyle(DomTheme.muted)
        }
    }

    /// "Insurance, Kestrel · €624.00. Cancel by 30 Nov 2036."
    private var spoken: String {
        let values = CardWords.values(row.values, spoken: true)
        // An empty row's "not known yet" is read out by the source line under it.
        var sentences = [values.isEmpty ? row.heading : "\(row.heading), \(values)"]
        if let deadline = row.deadline { sentences.append(CardWords.deadline(deadline)) }
        // A lone heading stays a plain name: "Electricity", not "Electricity.".
        guard sentences.count > 1 || !values.isEmpty else { return row.heading }
        return sentences.map { $0 + "." }.joined(separator: " ")
    }
}
