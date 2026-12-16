import SwiftUI

/// One plain row: title in ink, an optional muted detail under it, a muted value at the trailing edge, an optional
/// chevron. Read as one element ("AI model, Gemma 4"). Use it as a button or `NavigationLink` label.
/// At accessibility text sizes the value moves under the title.
struct DomRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let title: String
    var value: String?
    var detail: String?
    var systemImage: String?
    var showsChevron = false

    init(_ title: String, value: String? = nil, detail: String? = nil, systemImage: String? = nil, showsChevron: Bool = false) {
        self.title = title
        self.value = value
        self.detail = detail
        self.systemImage = systemImage
        self.showsChevron = showsChevron
    }

    var body: some View {
        HStack(spacing: 12) {
            if let systemImage {
                Image(systemName: systemImage)
                    .foregroundStyle(DomTheme.ink)
                    .accessibilityHidden(true)
            }
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                : AnyLayout(HStackLayout(spacing: 8))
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
                if !dynamicTypeSize.isAccessibilitySize {
                    Spacer(minLength: 0)
                }
                if let value {
                    Text(value)
                        .foregroundStyle(DomTheme.muted)
                        .multilineTextAlignment(dynamicTypeSize.isAccessibilitySize ? .leading : .trailing)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(DomTheme.muted)
                    .accessibilityHidden(true)
            }
        }
        .frame(minHeight: 44)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

private struct DomRowSample: View {
    var body: some View {
        List {
            DomSection("Reading on your Mac") {
                DomRow("Status", value: "Running")
                DomRow("AI model", value: "Gemma 4")
                DomRow("Mac", value: "Alex's MacBook Air", detail: "Reads new letters")
            }
            DomSection("Upcoming") {
                Button {} label: {
                    DomRow("Calendars and lists", value: "3 shown", systemImage: "calendar", showsChevron: true)
                }
                .buttonStyle(.plain)
            }
        }
        .domList()
    }
}

#Preview("Light") {
    DomRowSample()
}

#Preview("Dark") {
    DomRowSample()
        .preferredColorScheme(.dark)
}

#Preview("Largest text") {
    DomRowSample()
        .dynamicTypeSize(.accessibility5)
}
