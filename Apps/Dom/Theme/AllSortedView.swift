import SwiftUI

/// Inbox when it is empty: "All sorted." (or "Ready for your first letter." before any) big and centred on Paper, with one muted line. No picture.
/// It fades in and grows from 96 %; under Reduce Motion it only fades.
struct AllSortedView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var tracking: CGFloat = -0.6
    @State private var isShown = false
    var title = "All sorted."
    let message: String

    var body: some View {
        VStack(spacing: 12) {
            Text(title)
                .font(.largeTitle.weight(.semibold))
                .tracking(tracking)
                .foregroundStyle(DomTheme.ink)
                .accessibilityAddTraits(.isHeader)
            Text(message)
                .font(.body)
                .foregroundStyle(DomTheme.muted)
        }
        .multilineTextAlignment(.center)
        .opacity(isShown ? 1 : 0)
        .scaleEffect(isShown || reduceMotion ? 1 : 0.96)
        .onAppear {
            withAnimation(.smooth(duration: 0.4)) { isShown = true }
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DomTheme.paper)
        .accessibilityElement(children: .combine)
    }
}

#Preview("All sorted") {
    AllSortedView(message: "Nothing new. Scan a letter, or share a PDF or photo to Dom.")
}
