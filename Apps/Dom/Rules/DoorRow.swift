import DomCore
import SwiftUI

/// One rule: what it fits in ink ("To Example Ventures"), where it comes from and how many letters it fits in muted
/// ("Your rule · fits 64 letters", "From your Car card · fits 5 letters"), then a line per flag. A tap opens the rule,
/// or a card rule's card.
struct DoorRow: View {
    @Environment(AppModel.self) private var model
    let door: SortingRule
    /// Settings lists rules under their folder: VoiceOver still names it.
    var namesFolder = false
    let action: () -> Void

    var body: some View {
        let result = model.doorResults[door.id]
        let flags = (result?.flags ?? []).map { $0.message(for: door) }
        Button(action: action) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(door.summary)
                        .foregroundStyle(DomTheme.ink)
                    Text(Self.source(of: door, result: result, model: model))
                        .font(.subheadline)
                        .foregroundStyle(DomTheme.muted)
                    ForEach(flags, id: \.self) { flag in
                        Label(flag, systemImage: "exclamationmark.circle")
                            .font(.subheadline)
                            .foregroundStyle(DomTheme.ink)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(DomTheme.muted)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(.rect)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(namesFolder ? "\(door.summary), \(door.folder.components.joined(separator: ", "))" : door.summary)
            .accessibilityValue(([Self.source(of: door, result: result, model: model)] + flags).joined(separator: ". "))
        }
        .buttonStyle(.plain)
        .accessibilityHint(door.isCardDoor ? "Opens the card." : "Opens the rule.")
    }

    /// "Your rule · fits 64 letters", "From your Car card · fits 1 letter"; without the count until it is known.
    static func source(of door: SortingRule, result: DoorCheck.Result?, model: AppModel) -> String {
        let source: String = switch door.source {
        case .card(let id, _): model.card(id).map { "From your \($0.shortTitle) card" } ?? "From your card"
        case .idea: "Dom suggests"
        case .owner: "Your rule"
        }
        guard let result else { return source }
        return "\(source) · fits \(result.count == 1 ? "1 letter" : "\(result.count) letters")"
    }
}
