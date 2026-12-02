import SwiftUI

/// Every first-run screen has this shape: an ink tile with a symbol, a title, what it is about, and the buttons at the
/// bottom within thumb reach.
struct OnboardingPage<Content: View, Actions: View>: View {
    @ScaledMetric(relativeTo: .largeTitle) private var tracking: CGFloat = -0.6
    @ScaledMetric(relativeTo: .largeTitle) private var tile: CGFloat = 72
    let symbol: String
    let title: String
    @ViewBuilder var content: Content
    @ViewBuilder var actions: Actions

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                VStack(spacing: 20) {
                    TestBadge()
                    Image(systemName: symbol)
                        .font(.system(size: tile * 0.44, weight: .medium))
                        .foregroundStyle(DomTheme.onPrimary)
                        .frame(width: tile, height: tile)
                        .background(DomTheme.ink, in: .rect(cornerRadius: tile * 0.26, style: .continuous))
                        .accessibilityHidden(true)
                    Text(title)
                        .font(.largeTitle.weight(.semibold))
                        .tracking(tracking)
                        .foregroundStyle(DomTheme.ink)
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                }
                content
            }
            .padding(.horizontal, 24)
            .padding(.top, 48)
            .padding(.bottom, 24)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 12) { actions }
                .padding(.horizontal, 24)
                .padding(.top, 12)
                .padding(.bottom, 12)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
                .background(DomTheme.paper)
        }
        .background(DomTheme.paper)
    }
}

/// One line of a first-run screen: a symbol, a short heading and one plain sentence.
struct OnboardingRow: View {
    @ScaledMetric(relativeTo: .title2) private var symbolWidth: CGFloat = 36
    let symbol: String
    let title: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(DomTheme.ink)
                .frame(width: symbolWidth)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(DomTheme.ink)
                Text(text)
                    .font(.body)
                    .foregroundStyle(DomTheme.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The one sentence under a first-run title.
struct OnboardingText: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.body)
            .foregroundStyle(DomTheme.muted)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }
}
