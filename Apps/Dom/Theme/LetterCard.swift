import SwiftUI

/// One letter as a flat Surface card: its first page, the sender, one muted line, then up to two chips; below them,
/// a footer with its own button or line (a Being read letter's File). At accessibility text sizes the page moves above
/// the words.
struct LetterCard<Chips: View, Footer: View>: View {
    enum Status {
        case normal
        /// Still with the Mac: "Reading on the Mac…" or "Waiting for the Mac", under a shimmering page; chips below
        /// for a suggestion from the owner's rules.
        case beingRead(String)
        /// Why Dom couldn't read it, with `exclamationmark.circle`; no chips.
        case needsLook(String)
    }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .headline) private var tracking: CGFloat = -0.2
    @ScaledMetric(relativeTo: .body) private var padding: CGFloat = 20
    @Environment(\.isCardPressed) private var isCardPressed
    @Environment(\.isCardSelected) private var isCardSelected
    @State private var showsPicture = false
    let title: String
    var line: String?
    var thumbnail = Thumbnail()
    var status = Status.normal
    @ViewBuilder var chips: Chips
    /// Outside the card's one VoiceOver element, so its button stays a button.
    @ViewBuilder var footer: Footer

    var body: some View {
        if Footer.self == EmptyView.self {
            oneElement(surface(layout))
        } else {
            surface(
                VStack(alignment: .leading, spacing: 12) {
                    oneElement(layout)
                    footer
                }
                .accessibilityElement(children: .contain)
            )
        }
    }

    /// The page, the words and the chips as one VoiceOver element.
    private func oneElement(_ content: some View) -> some View {
        content
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(isCardSelected ? .isSelected : [])
            .accessibilityIdentifier(showsPicture ? "letter-card-picture" : "letter-card-placeholder")
    }

    private func surface(_ content: some View) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isCardPressed ? DomTheme.line : DomTheme.surface)
            .overlay(alignment: .leading) {
                if isCardSelected {
                    DomTheme.accent.frame(width: 3)
                }
            }
            .clipShape(.rect(cornerRadius: 24, style: .continuous))
            .onPreferenceChange(ThumbnailShown.self) { showsPicture = $0 }
    }

    @ViewBuilder
    private var layout: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 12) {
                page
                words
            }
        } else {
            HStack(alignment: .top, spacing: 16) {
                page
                words
            }
        }
    }

    private var page: some View {
        var page = thumbnail
        if case .beingRead = status { page.isReading = true }
        return page
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.headline)
                .tracking(tracking)
                .foregroundStyle(DomTheme.ink)
                .lineLimit(2)
            if let line {
                Text(line)
                    .font(.subheadline)
                    .foregroundStyle(DomTheme.muted)
                    .lineLimit(2)
            }
            switch status {
            case .normal:
                FlowLayout { chips }
                    .padding(.top, 4)
            case .beingRead(let words):
                Text(words)
                    .font(.subheadline)
                    .foregroundStyle(DomTheme.muted)
                if Chips.self != EmptyView.self {
                    FlowLayout { chips }
                        .padding(.top, 4)
                }
            case .needsLook(let reason):
                Label(reason, systemImage: "exclamationmark.circle")
                    .font(.subheadline)
                    .foregroundStyle(DomTheme.ink)
            }
        }
    }
}

extension EnvironmentValues {
    /// Set by `CardButtonStyle` while the card is held down.
    @Entry var isCardPressed = false
    /// Set by `RouteCard` on the Mac for the letter shown on the right.
    @Entry var isCardSelected = false
}

/// A whole letter card as a button: the card goes to Line while pressed, and the list draws no highlight of its own.
struct CardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .environment(\.isCardPressed, configuration.isPressed)
            .contentShape(.rect(cornerRadius: 24, style: .continuous))
    }
}

extension View {
    /// A letter card as a list row: no row fill or separator, 12 pt between cards.
    /// On the Mac a Paper row fill covers the system highlight: the card shows selection itself.
    func cardRow() -> some View {
        listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
            .listRowSeparator(.hidden)
            #if os(macOS)
            .listRowBackground(DomTheme.paper)
            #else
            .listRowBackground(Color.clear)
            #endif
    }
}

extension LetterCard where Footer == EmptyView {
    init(title: String, line: String? = nil, thumbnail: Thumbnail = Thumbnail(), status: Status = .normal, @ViewBuilder chips: () -> Chips) {
        self.init(title: title, line: line, thumbnail: thumbnail, status: status, chips: chips) { EmptyView() }
    }
}

extension LetterCard where Chips == EmptyView, Footer == EmptyView {
    init(title: String, line: String? = nil, thumbnail: Thumbnail = Thumbnail(), status: Status = .normal) {
        self.init(title: title, line: line, thumbnail: thumbnail, status: status) { EmptyView() }
    }
}

#Preview("Letter card") {
    ScrollView {
        VStack(spacing: 12) {
            LetterCard(title: "HKV Versicherungen", line: "Car insurance · 3 Dec") {
                Chip.folder("Car", isNew: false)
                Chip.toDo("Pay €1,490.64 by 1 Jan 2027")
            }
            LetterCard(title: "Norvik GmbH", line: "Payroll statement · 30 Nov") {
                Chip.folder("Work › Norvik GmbH", isNew: true)
            }
            .environment(\.isCardPressed, true)
            LetterCard(title: "Finanzamt Berlin", line: "Tax notice · 12 Nov") {
                Chip.due("Due 15 Nov 2026")
            }
            .environment(\.isCardSelected, true)
            LetterCard(title: "Scan 29 Nov 2026.pdf", status: .beingRead("Reading on the Mac…"))
            LetterCard(title: "Scan 28 Nov 2026.pdf", status: .needsLook("Dom couldn't read this one"))
            LetterCard(title: "Lease.pdf", thumbnail: Thumbnail(kind: .ownFile))
        }
        .padding(20)
    }
    .background(DomTheme.paper)
}
