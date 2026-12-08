#if os(macOS)
import SwiftUI

/// The line from one block to the next in the scheme, left to right at mid-height, with an arrowhead. Dashed where
/// the AI picks. The blocks around it say what it joins, so it is hidden from VoiceOver.
struct SchemeArrow: View {
    var dashed = false
    var width: CGFloat = 24
    var hasHead = true

    var body: some View {
        Canvas { context, size in
            let y = size.height / 2
            var line = Path()
            line.move(to: CGPoint(x: 0, y: y))
            line.addLine(to: CGPoint(x: size.width - (hasHead ? 2 : 0), y: y))
            context.stroke(line, with: .color(DomTheme.muted), style: StrokeStyle(lineWidth: 1.2, dash: dashed ? [4, 3] : []))
            guard hasHead else { return }
            var head = Path()
            head.move(to: CGPoint(x: size.width - 6, y: y - 3.5))
            head.addLine(to: CGPoint(x: size.width, y: y))
            head.addLine(to: CGPoint(x: size.width - 6, y: y + 3.5))
            head.closeSubpath()
            context.fill(head, with: .color(DomTheme.muted))
        }
        .frame(width: width)
        .frame(maxHeight: .infinity)
        .accessibilityHidden(true)
    }
}

/// A rule's or a folder's box: Surface for a rule, Paper with a Line edge for a folder, a dashed edge for what the AI
/// picks or what is only suggested, a Dom blue edge when selected.
struct SchemeBox: ViewModifier {
    enum Kind {
        case rule, folder, dashed
    }

    let kind: Kind
    var isSelected = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        content
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(kind == .rule ? DomTheme.surface : kind == .folder ? DomTheme.paper : .clear, in: shape)
            .overlay {
                if isSelected {
                    shape.strokeBorder(DomTheme.accent, lineWidth: 2)
                } else if kind == .folder {
                    shape.strokeBorder(DomTheme.line, lineWidth: 1.2)
                } else if kind == .dashed {
                    shape.strokeBorder(DomTheme.muted, style: StrokeStyle(lineWidth: 1.2, dash: [4, 3]))
                }
            }
    }
}

extension View {
    func schemeBox(_ kind: SchemeBox.Kind, isSelected: Bool = false) -> some View {
        modifier(SchemeBox(kind: kind, isSelected: isSelected))
    }
}
#endif
