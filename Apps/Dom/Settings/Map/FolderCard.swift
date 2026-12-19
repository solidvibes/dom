#if os(macOS)
import DomCore
import SwiftUI

/// One folder on the rules map: its name, up to 2 rule sentences ("No rule · the AI decides" without one), "1 to check"
/// and "1 suggestion". A click (or Return when focused) selects it: a Dom blue edge and the selected trait.
/// "+ Add rule" is always there for VoiceOver and the keyboard; it shows when the card is hovered or has focus, and
/// always with VoiceOver or Full Keyboard Access. Hidden, it can't be clicked.
struct FolderCard: View {
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @FocusState private var focus: Part?
    @State private var isHovered = false
    let node: RulesMap.Node
    let isSelected: Bool
    let fullKeyboardAccess: Bool
    let select: () -> Void
    let add: () -> Void

    static let width: CGFloat = 220

    private enum Part {
        case card, add
    }

    private var showsAdd: Bool { isHovered || focus != nil || voiceOver || fullKeyboardAccess }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            summary
            addButton
        }
        .padding(12)
        .frame(width: Self.width, alignment: .leading)
        .background(DomTheme.surface, in: shape)
        .overlay {
            if isSelected {
                shape.strokeBorder(DomTheme.accent, lineWidth: 2)
            } else if node.isGone || node.isUnmade {
                shape.strokeBorder(DomTheme.muted, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            } else {
                shape.strokeBorder(DomTheme.line, lineWidth: 1)
            }
        }
        .contentShape(shape)
        .onTapGesture(perform: select)
        .onHover { isHovered = $0 }
        .animation(.snappy(duration: 0.15), value: showsAdd)
        .accessibilityElement(children: .contain)
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 12, style: .continuous) }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(node.folder.name)
                .font(.callout.weight(.semibold))
                .foregroundStyle(node.isGone ? DomTheme.muted : DomTheme.ink)
            if node.isGone || node.isUnmade {
                Text(node.isGone ? "gone" : "not made yet")
                    .font(.footnote)
                    .foregroundStyle(DomTheme.muted)
            }
            Text(node.rulesLine)
                .font(.footnote)
                .foregroundStyle(DomTheme.muted)
                .lineLimit(3)
            if node.toCheck > 0 || !node.ideas.isEmpty {
                HStack(spacing: 6) {
                    if node.toCheck > 0 {
                        Chip(text: "\(node.toCheck) to check", style: .attention)
                    }
                    if !node.ideas.isEmpty {
                        suggestions
                    }
                }
                .padding(.top, 2)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .focusable()
        .focused($focus, equals: .card)
        .onKeyPress(keys: [.return, .space]) { _ in
            select()
            return .handled
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(node.spokenLabel)
        .accessibilityValue(value)
        .accessibilityHint("Shows its rules.")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { select() }
        .accessibilityAction(named: "Add rule") { add() }
    }

    /// Dashed, like a rule only suggested.
    private var suggestions: some View {
        Text(node.ideas.count == 1 ? "1 suggestion" : "\(node.ideas.count) suggestions")
            .font(.subheadline.weight(.medium))
            .foregroundStyle(DomTheme.ink)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .overlay(Capsule().strokeBorder(DomTheme.muted, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
    }

    private var value: String {
        var parts: [String] = []
        if node.toCheck > 0 { parts.append("\(node.toCheck) to check") }
        if !node.ideas.isEmpty { parts.append(node.ideas.count == 1 ? "1 suggestion" : "\(node.ideas.count) suggestions") }
        return parts.joined(separator: ", ")
    }

    private var addButton: some View {
        Button(action: add) {
            Label("Add rule", systemImage: "plus")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(DomTheme.ink)
                .padding(.horizontal, 10)
                .frame(minHeight: 28)
                .background(DomTheme.paper, in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .focused($focus, equals: .add)
        .opacity(showsAdd ? 1 : 0)
        .allowsHitTesting(showsAdd)
        .help("Add a rule for letters that go into \(node.folder.name)")
        .accessibilityLabel("Add rule for \(node.folder.name)")
    }
}
#endif
