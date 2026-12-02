import DomCore
import SwiftUI

/// One thing a letter keeps track of, as a flat Surface card: the kind, the provider, up to 3 rows, extra facts and where
/// it comes from. The whole tile is one button that opens the letter, and one VoiceOver element.
struct FactTile: View {
    @Environment(AppModel.self) private var model
    let tile: FolderHome.Tile

    var body: some View {
        Button {
            model.navigation.show(.document(tile.id))
        } label: {
            FactTileCard(tile: tile)
        }
        .buttonStyle(CardButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.spoken(tile))
        .accessibilityHint("Opens the letter.")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("fact-tile")
    }

    /// "From Kestrel · Insurance policy, Nov 2026 · replaces 2025"
    static func source(_ source: FolderHome.Source) -> String {
        let sender = source.sender.map { "From \($0)" }
        let kind = [source.type, DomFormat.month(source.date)].compactMap { $0 }.joined(separator: ", ")
        let replaces = source.replaces.map { "replaces \($0.year == source.date.year ? DomFormat.month($0) : String($0.year))" }
        return [sender, kind, replaces].compactMap { $0 }.joined(separator: " · ")
    }

    /// "Car insurance, Kestrel. Per year €612.00. Runs until 31 Dec 2027. Cancel by 30 Nov 2027. From Kestrel …"
    static func spoken(_ tile: FolderHome.Tile) -> String {
        var sentences = [tile.provider.map { "\(tile.heading), \($0)" } ?? tile.heading]
        sentences += tile.rows.map { "\($0.label) \(DomFormat.fact($0.value))" }
        if !tile.extra.isEmpty { sentences.append(extra(tile.extra)) }
        sentences.append(source(tile.source))
        return sentences.map { $0.hasSuffix(".") ? $0 : $0 + "." }.joined(separator: " ")
    }

    /// "Also: Parking space no. 14, Cellar no. 3"
    static func extra(_ extra: [ExtraFact]) -> String {
        "Also: " + extra.map { "\($0.label) \($0.value)" }.joined(separator: ", ")
    }
}

private struct FactTileCard: View {
    @Environment(\.isCardPressed) private var isCardPressed
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .body) private var padding: CGFloat = 20
    @ScaledMetric(relativeTo: .headline) private var tracking: CGFloat = -0.2
    let tile: FolderHome.Tile

    /// Never muted words on Line: a pressed card goes to ink.
    private var muted: Color { isCardPressed ? DomTheme.ink : DomTheme.muted }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(tile.heading)
                    .font(.footnote.weight(.semibold))
                    .textCase(.uppercase)
                    .foregroundStyle(muted)
                if let provider = tile.provider {
                    Text(provider)
                        .font(.headline)
                        .tracking(tracking)
                        .foregroundStyle(DomTheme.ink)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                ForEach(tile.rows.indices, id: \.self) { row(tile.rows[$0]) }
            }
            if !tile.extra.isEmpty {
                Text(FactTile.extra(tile.extra))
                    .font(.footnote)
                    .foregroundStyle(muted)
            }
            DomTheme.line.frame(height: 1)
            Text(FactTile.source(tile.source))
                .font(.footnote)
                .foregroundStyle(muted)
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(isCardPressed ? DomTheme.line : DomTheme.surface)
        .clipShape(.rect(cornerRadius: 24, style: .continuous))
    }

    @ViewBuilder
    private func row(_ row: FolderHome.Row) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.label).font(.subheadline).foregroundStyle(muted)
                value(row)
            }
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(row.label).font(.subheadline).foregroundStyle(muted)
                Spacer(minLength: 8)
                value(row).multilineTextAlignment(.trailing)
            }
        }
    }

    private func value(_ row: FolderHome.Row) -> some View {
        Text(DomFormat.fact(row.value))
            .font(.subheadline.weight(.medium))
            .monospacedDigit()
            .foregroundStyle(DomTheme.ink)
    }
}
