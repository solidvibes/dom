import DomCore
import SwiftUI

/// "Replaces your 2025 Kestrel car insurance?" while a suggestion is open, in Inbox and after filing. Replace makes the folder
/// show this letter instead; the old letter stays where it is.
struct ReplacementPrompt: View {
    @ScaledMetric(relativeTo: .headline) private var tracking: CGFloat = -0.2
    let item: LibraryItem
    let old: DocumentDetails

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(Self.question(old))
                    .font(.headline)
                    .tracking(tracking)
                    .foregroundStyle(DomTheme.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(explanation)
                    .font(.subheadline)
                    .foregroundStyle(DomTheme.muted)
            }
            if let id = item.details?.id {
                ReplacementButtons(letter: id, old: old.id)
            }
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("replacement-prompt")
    }

    /// "Replaces your 2025 Kestrel car insurance?"
    static func question(_ old: DocumentDetails) -> String {
        let name = [String(old.letterDay.year), old.sender, old.facts.map { lowercasedFirst($0.heading) }]
            .compactMap { $0 }.joined(separator: " ")
        return "Replaces your \(name)?"
    }

    private var explanation: String {
        let isInInbox = item.folder == DomFolder.inboxName
        let top = FolderPath(path: isInInbox ? old.folder : item.folder)?.top ?? old.folder
        return "\(top) will show this one\(isInInbox ? " once you file it" : ""). The old letter stays where it is."
    }

    private static func lowercasedFirst(_ text: String) -> String {
        text.prefix(1).lowercased() + text.dropFirst()
    }
}
