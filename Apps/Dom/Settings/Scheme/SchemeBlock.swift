#if os(macOS)
import DomCore
import SwiftUI

/// One rule in the scheme: its summary in ink, where it comes from and how many letters it fits in muted, and "1 to
/// check" when it has flags. A click opens the rule, or a card rule's card. A suggested rule is dashed, with Add and
/// No thanks. VoiceOver reads it as a line of the outline: "Level 2, rule 2 of 3: From Kestrel, leads to Claims, fits
/// 7 letters".
struct SchemeBlock: View {
    @Environment(AppModel.self) private var model
    let block: DoorScheme.Block
    let level: DoorScheme.Level
    let folder: FolderPath
    let isSelected: Bool
    let open: () -> Void
    let add: () -> Void
    let decline: () -> Void

    static let width: CGFloat = 200

    var body: some View {
        if block.isSuggested {
            suggested
        } else {
            Button(action: open) { content }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(outline)
                .accessibilityValue(block.flags.map { $0.message(for: block.door) }.joined(separator: " "))
                .accessibilityHint(block.door.isCardDoor ? "Opens the card." : "Opens the rule.")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .help(block.flags.map { $0.message(for: block.door) }.joined(separator: "\n"))
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(block.door.summary)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(DomTheme.ink)
                Spacer(minLength: 0)
                if !block.flags.isEmpty {
                    Text("\(block.flags.count) to check")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(DomTheme.ink)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(DomTheme.paper, in: .capsule)
                        .overlay(Capsule().strokeBorder(DomTheme.ink, lineWidth: 1))
                        .fixedSize()
                }
            }
            Text(source)
                .font(.footnote)
                .foregroundStyle(DomTheme.muted)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: Self.width - 24, alignment: .leading)
        .schemeBox(.rule, isSelected: isSelected)
        .contentShape(.rect)
    }

    private var suggested: some View {
        VStack(alignment: .leading, spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
                Text(block.door.summary)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(DomTheme.ink)
                Text(ideaLine)
                    .font(.footnote)
                    .foregroundStyle(DomTheme.muted)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(outline)
            .accessibilityValue(ideaLine)
            HStack(spacing: 6) {
                Button("Add", action: add)
                    .accessibilityLabel("Add \(block.door.summary)")
                Button("No thanks", action: decline)
                    .accessibilityLabel("No thanks to \(block.door.summary)")
            }
            .controlSize(.small)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: Self.width - 24, alignment: .leading)
        .schemeBox(.dashed, isSelected: isSelected)
        .accessibilityElement(children: .contain)
    }

    private var source: String {
        DoorRow.source(of: block.door, result: model.doorResults[block.id], model: model)
    }

    private var ideaLine: String {
        let count = block.count ?? 0
        return "Dom suggests · \(count == 1 ? "1 letter" : "\(count) letters") here"
    }

    /// "Level 2, rule 2 of 3: From Kestrel, leads to Claims, fits 7 letters"
    private var outline: String {
        let fits = block.isSuggested ? "" : block.count.map { $0 == 1 ? ", fits 1 letter" : ", fits \($0) letters" } ?? ""
        let kind = block.isSuggested ? "suggested rule" : block.door.isCardDoor ? "card rule" : "rule"
        return "Level \(level.depth), \(kind) \(block.position) of \(level.doorCount): \(block.door.summary), leads to \(folder.name)\(fits)"
    }
}
#endif
