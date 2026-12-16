import DomCore
import SwiftUI

/// Dom's look (`docs/design/system.md`, decision 2026-12-16-new-look): white and black paper, soft grey surfaces, ink text
/// and buttons. Ink is what you tap; Dom blue is only the to-do dot and what is selected.
/// Contrast (WCAG), light / dark: ink on paper 19.80 / 19.29, ink on surface 18.18 / 15.63, muted on paper 5.07 / 7.31,
/// muted on surface 4.66 / 5.93, on-primary on ink 19.80 / 19.29, ink on line 15.77 / 12.80, blue on paper 5.57 / 8.00,
/// blue on surface 5.11 / 6.48, on-accent on blue 5.57 / 8.00, error on surface 5.30 / 6.03, success on surface 4.93 / 8.42,
/// black on the TEST orange 9.55. Never muted text on line (4.04 / 4.85).
enum DomTheme {
    static let paper = Color(light: 0xFFFFFF, dark: 0x000000)
    static let surface = Color(light: 0xF5F5F7, dark: 0x1C1C1E)
    static let line = Color(light: 0xE5E5EA, dark: 0x2C2C2E)
    static let ink = Color(light: 0x0A0A0A, dark: 0xF5F5F7)
    static let muted = Color(light: 0x6E6E73, dark: 0x98989D)
    static let onPrimary = Color(light: 0xFFFFFF, dark: 0x000000)
    static let accent = Color(light: 0x0066CC, dark: 0x4DA3FF)
    static let onAccent = Color(light: 0xFFFFFF, dark: 0x000000)
    static let error = Color(light: 0xC4261D, dark: 0xFF6961)
    static let success = Color(light: 0x1F7A3D, dark: 0x30D158)
    /// A chip on a Surface card. A chip on Paper uses Surface.
    static let chip = Color(light: 0xFFFFFF, dark: 0x000000)
    static let thumbnailPaper = Color(light: 0xFFFFFF, dark: 0x2C2C2E)
    static let thumbnailLines = Color(light: 0xD1D1D6, dark: 0x48484A)
    static let testBadge = Color(hex: 0xFF9500)
    /// The selected tab's pill.
    static let tabPill = line
    /// The widest a list column gets on the iPhone, its 20 pt side margins included; wider screens (the iPhone Duo open) centre it.
    static let readableWidth: CGFloat = 680
    /// Behind the tab bar and toasts when Reduce Transparency is on.
    static let solidBar = surface
}

extension View {
    /// Liquid Glass, or a solid fill with a hairline edge when Reduce Transparency is on.
    func domGlass(_ glass: Glass, solid: Color = DomTheme.solidBar, in shape: some Shape) -> some View {
        modifier(DomGlass(glass: glass, solid: solid, shape: shape))
    }

    /// Zooms out of the view marked with `matchedTransitionSource(id:in:)`; under Reduce Motion the system's plain transition.
    @ViewBuilder
    func zoomTransition(from id: some Hashable, in namespace: Namespace.ID?) -> some View {
        #if os(iOS)
        modifier(ZoomTransition(id: AnyHashable(id), namespace: namespace))
        #else
        self
        #endif
    }

    /// Paper behind a List or Form instead of the system's grey.
    /// On a wide iPhone screen (the iPhone Duo open) the rows keep a phone-wide column in the middle.
    func domList() -> some View {
        modifier(DomList())
    }

    /// A whole-screen state (empty, loading, error) on Paper instead of the system background.
    func domScreen() -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity).background(DomTheme.paper)
    }

    /// Surface behind the rows of a List or Form section. On the Mac a selectable row draws its own selection (`RouteLink`).
    func domRows() -> some View {
        listRowBackground(DomTheme.surface)
    }
}

private struct DomList: ViewModifier {
    @State private var width: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            #if os(iOS)
            .safeAreaPadding(.horizontal, max(0, (width - DomTheme.readableWidth) / 2))
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            #endif
            .background(DomTheme.paper)
    }
}

private struct DomGlass<S: Shape>: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let glass: Glass
    let solid: Color
    let shape: S

    func body(content: Content) -> some View {
        if reduceTransparency {
            content
                .background(solid, in: shape)
                .overlay(shape.stroke(DomTheme.line, lineWidth: 0.5))
        } else {
            content.glassEffect(glass, in: shape)
        }
    }
}

#if os(iOS)
private struct ZoomTransition: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let id: AnyHashable
    let namespace: Namespace.ID?

    func body(content: Content) -> some View {
        if let namespace, !reduceMotion {
            content.navigationTransition(.zoom(sourceID: id, in: namespace))
        } else {
            content
        }
    }
}
#endif

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255
        )
    }

    init(light: UInt32, dark: UInt32) {
        #if os(iOS)
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(Color(hex: dark)) : UIColor(Color(hex: light)) })
        #else
        self.init(nsColor: NSColor(name: nil) {
            $0.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(Color(hex: dark)) : NSColor(Color(hex: light))
        })
        #endif
    }
}

/// Ink, full width on the iPhone: the one main action on a screen. `isBusy` swaps the label for a spinner, keeping its width.
struct PrimaryButtonStyle: ButtonStyle {
    var isBusy = false

    func makeBody(configuration: Configuration) -> some View {
        DomButton(configuration: configuration, isBusy: isBusy, fill: DomTheme.ink, text: DomTheme.onPrimary, isMain: true)
    }
}

/// Surface (Paper on a card), ink words: "Open PDF", "Edit".
struct SecondaryButtonStyle: ButtonStyle {
    var onCard = false
    /// Full width and 52 high, to sit beside an ink main button.
    var isMain = false

    func makeBody(configuration: Configuration) -> some View {
        DomButton(
            configuration: configuration, isBusy: false, fill: onCard ? DomTheme.paper : DomTheme.surface, text: DomTheme.ink,
            isMain: isMain
        )
    }
}

private struct DomButton: View {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let configuration: ButtonStyleConfiguration
    let isBusy: Bool
    let fill: Color
    let text: Color
    /// Full width and 52 high; otherwise as wide as its words and 44 high.
    let isMain: Bool

    var body: some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .opacity(isBusy ? 0 : 1)
            .overlay {
                if isBusy {
                    ProgressView().tint(text)
                }
            }
            .padding(.horizontal, 20)
            .frame(maxWidth: isMain ? .infinity : nil, minHeight: isMain ? 52 : 44)
            .foregroundStyle(isEnabled ? text : DomTheme.muted)
            .background(isEnabled ? fill : DomTheme.surface, in: .capsule)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
            .contentShape(.capsule)
            .accessibilityValue(isBusy ? "Working" : "")
    }
}

/// A small capsule: ink words on the Chip fill, an optional symbol, or Dom blue's to-do dot.
/// `oneLine` cuts long text in the middle, so the last folder of a path stays visible; at accessibility text sizes it wraps instead.
struct Chip: View {
    enum Style {
        case plain
        /// The to-do: an 8 pt Dom blue dot before the words.
        case toDo
        /// A date that has passed, or a paid letter: muted words.
        case past
        /// Ready: `checkmark.circle` in Success before ink words.
        case good
        /// Needs something: `exclamationmark.circle` in Error before ink words.
        case attention
        /// Working ("Downloading 40 %"): a small spinner before ink words.
        case busy
    }

    @ScaledMetric(relativeTo: .subheadline) private var horizontal: CGFloat = 12
    @ScaledMetric(relativeTo: .subheadline) private var vertical: CGFloat = 6
    @ScaledMetric(relativeTo: .subheadline) private var dot: CGFloat = 8
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let text: String
    var systemImage: String?
    var style = Style.plain
    var oneLine = false

    var body: some View {
        HStack(spacing: 6) {
            switch style {
            case .toDo:
                Circle()
                    .fill(DomTheme.accent)
                    .frame(width: dot, height: dot)
                    .accessibilityHidden(true)
            case .good:
                Image(systemName: "checkmark.circle")
                    .foregroundStyle(DomTheme.success)
                    .accessibilityHidden(true)
            case .attention:
                Image(systemName: "exclamationmark.circle")
                    .foregroundStyle(DomTheme.error)
                    .accessibilityHidden(true)
            case .busy:
                ProgressView()
                    .controlSize(.small)
                    .tint(DomTheme.ink)
                    .accessibilityHidden(true)
            case .plain, .past:
                EmptyView()
            }
            if let systemImage {
                Image(systemName: systemImage)
                    .accessibilityHidden(true)
            }
            Text(text)
                .lineLimit(oneLine && !dynamicTypeSize.isAccessibilitySize ? 1 : nil)
                .truncationMode(.middle)
        }
        .font(.subheadline.weight(.medium))
        .foregroundStyle(style == .past ? DomTheme.muted : DomTheme.ink)
        .padding(.horizontal, horizontal)
        .padding(.vertical, vertical)
        .background(DomTheme.chip, in: .capsule)
        .accessibilityAddTraits(style == .busy ? .updatesFrequently : [])
    }

    /// "→ Work › Norvik GmbH", or "→ New · Work › Norvik GmbH" with `folder.badge.plus` when filing makes the folder;
    /// "→ Car › Insurance · your rule" when one of the owner's rules made the suggestion.
    static func folder(_ path: String, isNew: Bool, byRule: Bool = false) -> Chip {
        let text = (isNew ? "→ New · \(path)" : "→ \(path)") + (byRule ? " · your rule" : "")
        return Chip(text: text, systemImage: isNew ? "folder.badge.plus" : nil, oneLine: true)
    }

    /// "Pay €1,490.64 by 1 Jan 2027"
    static func toDo(_ text: String) -> Chip {
        Chip(text: text, style: .toDo)
    }

    /// "Due 1 Jan 2027"
    static func due(_ text: String) -> Chip {
        Chip(text: text)
    }

    /// "To pay" with `creditcard` in ink, or "Paid" with `checkmark.circle` in muted words.
    static func payment(_ mark: PaymentMark) -> Chip {
        switch mark {
        case .toPay: Chip(text: DomFormat.payment(mark), systemImage: "creditcard")
        case .paid: Chip(text: DomFormat.payment(mark), systemImage: "checkmark.circle", style: .past)
        }
    }
}

/// The summary card's amount and due date: a title-weight value over a small muted caption ("Amount", "Due").
struct LargeChip: View {
    @ScaledMetric(relativeTo: .title2) private var horizontal: CGFloat = 16
    @ScaledMetric(relativeTo: .title2) private var vertical: CGFloat = 12
    let value: String
    let caption: String
    var style = Chip.Style.plain

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                if style == .past {
                    Image(systemName: "clock").accessibilityHidden(true)
                }
                Text(value)
                    .font(.title2.weight(.semibold))
                    .monospacedDigit()
            }
            .foregroundStyle(style == .past ? DomTheme.muted : DomTheme.ink)
            Text(caption)
                .font(.footnote)
                .foregroundStyle(DomTheme.muted)
        }
        .padding(.horizontal, horizontal)
        .padding(.vertical, vertical)
        .background(DomTheme.chip, in: .rect(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(caption): \(value)")
    }
}

/// Marks the test app on its main screens, so it is never mistaken for the real one.
struct TestBadge: View {
    var body: some View {
        if Flavor.current.isTest && !Flavor.storeLook {
            Text("TEST")
                .font(.caption.weight(.heavy))
                .foregroundStyle(.black)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(DomTheme.testBadge, in: .capsule)
                .accessibilityLabel("Test app")
        }
    }
}

enum DomFormat {
    static func day(_ day: Day, withYear: Bool = false) -> String {
        let date = Calendar.current.date(from: DateComponents(year: day.year, month: day.month, day: day.day)) ?? .now
        return withYear
            ? date.formatted(.dateTime.day().month(.abbreviated).year())
            : date.formatted(.dateTime.day().month(.abbreviated))
    }

    /// "21:16" today, "3 Nov, 21:16" before.
    static func time(_ date: Date, now: Date = .now) -> String {
        Calendar.current.isDate(date, inSameDayAs: now)
            ? date.formatted(date: .omitted, time: .shortened)
            : date.formatted(.dateTime.day().month(.abbreviated).hour().minute())
    }

    /// "Tue 4 Nov"
    static func weekday(_ day: Day) -> String {
        let date = Calendar.current.date(from: DateComponents(year: day.year, month: day.month, day: day.day)) ?? .now
        return date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }

    static func amount(_ amount: Amount) -> String {
        (Decimal(amount.minor) / 100).formatted(.currency(code: amount.currency))
    }

    /// "To pay" or "Paid".
    static func payment(_ mark: PaymentMark) -> String {
        switch mark {
        case .toPay: "To pay"
        case .paid: "Paid"
        }
    }

    /// "Nov 2026"
    static func month(_ day: Day) -> String {
        let date = Calendar.current.date(from: DateComponents(year: day.year, month: day.month, day: day.day)) ?? .now
        return date.formatted(.dateTime.month(.abbreviated).year())
    }

    /// "72", "2.5"
    static func number(_ number: Double) -> String {
        number.formatted(.number.precision(.fractionLength(0...1)))
    }

    /// "1 month", "3 months"
    static func period(_ period: FactPeriod) -> String {
        "\(period.count) \(period.unit.rawValue)\(period.count == 1 ? "" : "s")"
    }

    /// A fact as the owner reads it: "€612.00", "31 Dec 2027", "72", "3 months".
    static func fact(_ value: FactValue) -> String {
        switch value {
        case .text(let text): text
        case .day(let day): Self.day(day, withYear: true)
        case .amount(let amount): Self.amount(amount)
        case .number(let number): Self.number(number)
        case .period(let period): Self.period(period)
        }
    }

    static func pages(_ count: Int) -> String {
        count == 1 ? "1 page" : "\(count) pages"
    }
}
