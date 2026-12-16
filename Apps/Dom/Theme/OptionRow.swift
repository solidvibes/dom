import SwiftUI

/// One choice among several, like a radio button: a round mark, the title in ink, an optional muted detail and an
/// optional state `Chip` ("Ready", "Needs a key"). The whole row is the button; the chosen one has the selected trait.
struct OptionRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .body) private var mark: CGFloat = 22
    /// Lines the mark's centre up with the middle of the title's first line.
    @ScaledMetric(relativeTo: .body) private var markDrop: CGFloat = 6
    let title: String
    var detail: String?
    var tag: Chip?
    let isSelected: Bool
    let action: () -> Void

    init(title: String, detail: String? = nil, tag: Chip? = nil, isSelected: Bool, action: @escaping () -> Void) {
        self.title = title
        self.detail = detail
        self.tag = tag
        self.isSelected = isSelected
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                selectionMark
                    .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + markDrop }
                let layout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                    : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
                layout {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .foregroundStyle(DomTheme.ink)
                        if let detail {
                            Text(detail)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(DomTheme.muted)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if let tag {
                        tag
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityAddTraits(tag?.style == .busy ? .updatesFrequently : [])
        .sensoryFeedback(.selection, trigger: isSelected) { _, selected in selected }
    }

    private var selectionMark: some View {
        ZStack {
            if isSelected {
                Circle().fill(DomTheme.accent)
                Circle().fill(DomTheme.onAccent).frame(width: mark * 0.36, height: mark * 0.36)
            } else {
                Circle().strokeBorder(DomTheme.muted, lineWidth: 1.5)
            }
        }
        .frame(width: mark, height: mark)
        .accessibilityHidden(true)
    }
}

private struct OptionRowSample: View {
    @State private var choice = "gemma"

    var body: some View {
        List {
            DomSection("AI that reads your letters") {
                OptionRow(
                    title: "Gemma 4 on this Mac", detail: "Nothing leaves your Mac.", tag: Chip(text: "Ready", style: .good),
                    isSelected: choice == "gemma"
                ) { choice = "gemma" }
                OptionRow(
                    title: "Claude with your own key", detail: "Only the text goes online.",
                    tag: Chip(text: "Needs a key", style: .attention), isSelected: choice == "claude"
                ) { choice = "claude" }
                OptionRow(title: "A bigger model", tag: Chip(text: "Downloading 40 %", style: .busy), isSelected: choice == "big") {
                    choice = "big"
                }
            }
        }
        .domList()
    }
}

#Preview("Light") {
    OptionRowSample()
}

#Preview("Dark") {
    OptionRowSample()
        .preferredColorScheme(.dark)
}

#Preview("Largest text") {
    OptionRowSample()
        .dynamicTypeSize(.accessibility5)
}
