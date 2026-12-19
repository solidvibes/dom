#if os(macOS)
import DomCore
import SwiftUI

/// The frame of each box on the rules map, by node id; Inbox is `MapLines.inbox`.
struct MapAnchors: PreferenceKey {
    static let defaultValue: [String: Anchor<CGRect>] = [:]

    static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

extension View {
    /// Marks this box on the rules map, so the lines can reach it.
    func mapAnchor(_ id: String) -> some View {
        anchorPreference(key: MapAnchors.self, value: .bounds) { [id: $0] }
    }
}

/// The lines of the rules map: a 1 pt elbow in Line from Inbox to each top folder and from each folder to the folders
/// inside, the path to the selected folder in Dom blue on top. The boxes say what they join, so it is hidden from
/// VoiceOver.
struct MapLines: View {
    static let inbox = "inbox"

    let links: [(from: String?, to: String)]
    /// Node ids from the top down to the selected folder.
    let highlighted: Set<String>
    let anchors: [String: Anchor<CGRect>]

    var body: some View {
        GeometryReader { proxy in
            let frames = anchors.mapValues { proxy[$0] }
            let lines = links.compactMap { link -> (path: Path, isOn: Bool)? in
                guard let start = frames[link.from ?? Self.inbox], let end = frames[link.to] else { return nil }
                var path = Path()
                path.addLines(RulesMap.elbow(from: start, to: end))
                return (path, highlighted.contains(link.to))
            }
            Canvas { context, _ in
                for line in lines where !line.isOn {
                    context.stroke(line.path, with: .color(DomTheme.line), lineWidth: 1)
                }
                for line in lines where line.isOn {
                    context.stroke(line.path, with: .color(DomTheme.accent), style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
#endif
