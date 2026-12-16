import SwiftUI

/// The top of a sheet or a first-open page: a small muted eyebrow ("NEW RULE") over a big bold title that wraps.
/// `title` is a `Text`, so a word can be marked as selected.
struct SheetHeader: View {
    @ScaledMetric(relativeTo: .largeTitle) private var tracking: CGFloat = -0.8
    let eyebrow: String
    let title: Text

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(eyebrow)
                .font(.footnote.weight(.semibold))
                .textCase(.uppercase)
                .foregroundStyle(DomTheme.muted)
                .accessibilityLabel(eyebrow)
            title
                .font(.largeTitle.bold())
                .tracking(tracking)
                .foregroundStyle(DomTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct SheetHeaderSample: View {
    var body: some View {
        ScrollView {
            SheetHeader(
                eyebrow: "New rule",
                title: Text("Letters that mention \(Text("Grundsteuer").underline(color: DomTheme.accent)) go to Apartment › Tax")
            )
            .padding(20)
        }
        .background(DomTheme.paper)
    }
}

#Preview("Light") {
    SheetHeaderSample()
}

#Preview("Dark") {
    SheetHeaderSample()
        .preferredColorScheme(.dark)
}

#Preview("Largest text") {
    SheetHeaderSample()
        .dynamicTypeSize(.accessibility5)
}
