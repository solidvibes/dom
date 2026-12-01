import SwiftUI

/// "Tuesday 15 December" with ‹ Today › on the right, and an optional `accessory` (the Mac's Week · Month switch) before
/// them; under the title at large text sizes. VoiceOver hears the new title after a move, because its focus stays on the button.
struct PeriodHeader<Accessory: View>: View {
    @ScaledMetric(relativeTo: .title2) private var tracking: CGFloat = -0.4
    let title: String
    /// "day", "week" or "month", for the buttons' labels.
    let unit: String
    let move: (Int) -> Void
    let today: () -> Void
    @ViewBuilder let accessory: Accessory

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                heading
                Spacer(minLength: 8)
                accessory
                buttons
            }
            VStack(alignment: .leading, spacing: 8) {
                heading
                HStack(spacing: 8) {
                    accessory
                    buttons
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: title) { _, title in
            AccessibilityNotification.Announcement(title).post()
        }
    }

    private var heading: some View {
        Text(title)
            .font(.title2.weight(.semibold))
            .tracking(tracking)
            .foregroundStyle(DomTheme.ink)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    private var buttons: some View {
        HStack(spacing: 4) {
            arrow("chevron.left", label: "Previous \(unit)") { move(-1) }
            Button("Today", action: today)
                .buttonStyle(SecondaryButtonStyle())
            arrow("chevron.right", label: "Next \(unit)") { move(1) }
        }
        .fixedSize()
    }

    private func arrow(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.headline)
                .foregroundStyle(DomTheme.ink)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(label)
    }
}

extension PeriodHeader where Accessory == EmptyView {
    init(title: String, unit: String, move: @escaping (Int) -> Void, today: @escaping () -> Void) {
        self.init(title: title, unit: unit, move: move, today: today) { EmptyView() }
    }
}

extension AnyTransition {
    /// A period change: pushed in from the side it came from, or a crossfade under Reduce Motion.
    static func period(forward: Bool, reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .opacity : .push(from: forward ? .trailing : .leading)
    }
}

extension View {
    /// A horizontal swipe moves to the next period (to the left) or the previous one (to the right). Only on the Week strip
    /// and the Month grid: on the Day list it would fight the rows and the edge swipe back. Vertical scrolling still works.
    func periodSwipe(_ move: @escaping (Int) -> Void) -> some View {
        simultaneousGesture(
            DragGesture(minimumDistance: 24).onEnded { value in
                let width = value.translation.width
                guard abs(width) > 60, abs(width) > abs(value.translation.height) * 1.5 else { return }
                move(width < 0 ? 1 : -1)
            }
        )
    }
}
