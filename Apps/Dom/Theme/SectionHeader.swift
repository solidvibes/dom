import SwiftUI

/// "Ready to file  2": a heading in ink with a muted count on the right. No box.
struct SectionHeader: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .headline) private var tracking: CGFloat = -0.2
    let title: String
    var count: Int?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .font(.headline)
                .tracking(tracking)
                .foregroundStyle(DomTheme.ink)
            if let count {
                Text(count, format: .number)
                    .font(.headline.weight(.regular))
                    .monospacedDigit()
                    .foregroundStyle(DomTheme.muted)
                    .contentTransition(reduceMotion ? .opacity : .numericText(value: Double(count)))
                    .animation(reduceMotion ? .easeInOut(duration: 0.2) : .snappy, value: count)
            }
            Spacer(minLength: 0)
        }
        .textCase(nil)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(count.map { "\(title), \($0)" } ?? title)
        .accessibilityAddTraits(.isHeader)
    }
}

#Preview("Section header") {
    VStack(alignment: .leading, spacing: 32) {
        SectionHeader(title: "Ready to file", count: 2)
        SectionHeader(title: "Needs a look", count: 1)
        SectionHeader(title: "Paper copies")
    }
    .padding(20)
    .background(DomTheme.paper)
}
