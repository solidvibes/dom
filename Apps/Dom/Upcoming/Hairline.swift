import SwiftUI

/// A one-pixel Line rule, the only divider in the calendar grids.
struct Hairline: View {
    enum Axis { case horizontal, vertical }

    @Environment(\.displayScale) private var displayScale
    var axis = Axis.horizontal

    var body: some View {
        DomTheme.line
            .frame(width: axis == .vertical ? 1 / displayScale : nil, height: axis == .horizontal ? 1 / displayScale : nil)
            .accessibilityHidden(true)
    }
}
