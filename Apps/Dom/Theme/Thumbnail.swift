import DomCore
import SwiftUI

/// A letter's first page, 52 × 72 pt (growing with the text up to 1.5×), or a drawn placeholder page until there is one.
/// Decorative: the card's words say what it is. Tells the card through `ThumbnailShown` whether the picture is there.
struct Thumbnail: View {
    enum Kind {
        /// A letter Dom read: its first page, or three grey lines while there is no picture.
        case letter
        /// A file Dom didn't read: a page with `doc`.
        case ownFile
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale
    @Environment(AppModel.self) private var model: AppModel?
    @ScaledMetric(relativeTo: .headline) private var scaledWidth: CGFloat = 52
    @State private var loaded: (id: DocumentID, image: CGImage)?
    var kind = Kind.letter
    /// The letter whose picture Dom Sorter wrote; nil shows the placeholder.
    var id: DocumentID?
    /// A slow shimmer while the letter is being read; still under Reduce Motion.
    var isReading = false

    private var width: CGFloat { min(scaledWidth, 78) }

    private var picture: CGImage? {
        guard let id else { return nil }
        if let loaded, loaded.id == id { return loaded.image }
        return ThumbnailStore.shared.cached(id)
    }

    var body: some View {
        let picture = picture
        ZStack {
            DomTheme.thumbnailPaper
            if let picture {
                Image(decorative: picture, scale: displayScale).resizable().scaledToFit()
            } else {
                placeholder
            }
            if isReading, !reduceMotion {
                Shimmer()
            }
        }
        .frame(width: width, height: width * 72 / 52)
        .clipShape(.rect(cornerRadius: 4, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(DomTheme.line, lineWidth: 0.5))
        .accessibilityHidden(true)
        .preference(key: ThumbnailShown.self, value: picture != nil)
        .task(id: LoadKey(id: id, refreshes: model?.refreshes ?? 0)) {
            guard let id, self.picture == nil, let folder = model?.folder else { return }
            if let image = await ThumbnailStore.shared.image(for: id, in: folder) { loaded = (id, image) }
        }
    }

    private struct LoadKey: Equatable {
        let id: DocumentID?
        let refreshes: Int
    }

    @ViewBuilder
    private var placeholder: some View {
        switch kind {
        case .letter:
            VStack(alignment: .leading, spacing: width * 0.1) {
                ForEach([0.7, 0.9, 0.55], id: \.self) { fraction in
                    Capsule()
                        .fill(DomTheme.thumbnailLines)
                        .frame(width: width * 0.7 * fraction, height: max(2, width * 0.05))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(width * 0.15)
        case .ownFile:
            Image(systemName: "doc")
                .font(.system(size: width * 0.4))
                .foregroundStyle(DomTheme.muted)
        }
    }
}

/// Whether a card's thumbnail shows the letter's first page rather than the drawn placeholder.
struct ThumbnailShown: PreferenceKey {
    static let defaultValue = false

    static func reduce(value: inout Bool, nextValue: () -> Bool) {
        value = value || nextValue()
    }
}

private struct Shimmer: View {
    @State private var phase: CGFloat = -1

    var body: some View {
        GeometryReader { proxy in
            LinearGradient(colors: [.clear, DomTheme.paper.opacity(0.7), .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: proxy.size.height * 0.6)
                .offset(y: phase * proxy.size.height)
        }
        .onAppear {
            withAnimation(.linear(duration: 1.6).repeatForever(autoreverses: false)) { phase = 1.4 }
        }
    }
}

#Preview("Thumbnail") {
    HStack(spacing: 20) {
        Thumbnail()
        Thumbnail(kind: .ownFile)
        Thumbnail(isReading: true)
    }
    .padding()
    .background(DomTheme.surface)
}
