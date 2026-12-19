import DomCore
import SwiftUI

/// One part of a rule's sentence: the verb as a menu ("from", "for", "mention") that swaps to an unused verb, picks a
/// number the letter offers or removes the part, then the text. At accessibility text sizes the menu sits above the field.
struct SentencePartRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let part: RuleDraft.Part
    @Binding var draft: RuleDraft
    var focused: FocusState<RuleDraft.Part?>.Binding

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 12))
        layout {
            verbMenu
            TextField(Self.field(part), text: text, prompt: Text(Self.field(part)))
                .labelsHidden()
                .accessibilityLabel(Self.field(part))
                .autocorrectionDisabled()
                .focused(focused, equals: part)
                .foregroundStyle(DomTheme.ink)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    }

    private var verbMenu: some View {
        Menu {
            ForEach(RuleDraft.Part.allCases.filter { $0 != part && draft.value(of: $0) == nil }, id: \.self) { other in
                Button(Self.verb(other)) { draft.change(part, to: other) }
            }
            if part == .mentions {
                ForEach(draft.numbers, id: \.shown) { number in
                    Button("mention \(number.shown) · \(number.label)") { draft.pickNumber(number.shown) }
                }
            }
            Divider()
            Button("Remove", systemImage: "minus.circle", role: .destructive) { draft.set(part, to: nil) }
        } label: {
            HStack(spacing: 4) {
                Text(Self.verb(part))
                Image(systemName: "chevron.up.chevron.down")
                    .font(.footnote.weight(.semibold))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(DomTheme.ink)
            .frame(minWidth: 44, minHeight: 44, alignment: .leading)
            .contentShape(.rect)
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityLabel(Self.verb(part))
        .accessibilityHint("Changes or removes this part.")
        .accessibilityIdentifier("part-\(Self.verb(part))")
    }

    /// Typing in Mentions decides again whether it is words or a number.
    private var text: Binding<String> {
        Binding(
            get: { draft.value(of: part) ?? "" },
            set: { value in
                if part == .mentions { draft.setMentions(typed: value) } else { draft.set(part, to: value) }
            }
        )
    }

    static func verb(_ part: RuleDraft.Part) -> String {
        switch part {
        case .from: "from"
        case .for: "for"
        case .mentions: "mention"
        }
    }

    static func field(_ part: RuleDraft.Part) -> String {
        switch part {
        case .from: "Sender"
        case .for: "Name on the address"
        case .mentions: "Words or a number"
        }
    }
}

/// A part of an older rule: its words ("Type is Invoice") and a button that removes it.
struct KeptPartRow: View {
    let text: String
    let remove: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(text)
                .foregroundStyle(DomTheme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: remove) {
                Image(systemName: "minus.circle")
                    .foregroundStyle(DomTheme.ink)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove \(text)")
        }
        .frame(minHeight: 44)
    }
}
