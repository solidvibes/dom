import DomCore
import SwiftUI

/// "To check": each letter that may replace an older one, with Replace and Keep both. Answers show the Undo toast.
struct ReplacementsToCheck: View {
    @ScaledMetric(relativeTo: .body) private var padding: CGFloat = 20
    let items: [FolderHome.ToCheck]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionHeader(title: "To check", count: items.count)
            ForEach(items) { item in
                if item.id != items.first?.id {
                    DomTheme.line.frame(height: 1)
                }
                row(item)
            }
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DomTheme.surface, in: .rect(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("to-check")
    }

    private func row(_ item: FolderHome.ToCheck) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(Self.title(item.letter))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(DomTheme.ink)
                Text(Self.question(item))
                    .font(.subheadline)
                    .foregroundStyle(DomTheme.muted)
            }
            .accessibilityElement(children: .combine)
            ReplacementButtons(letter: item.letter.id, old: item.old.id)
        }
    }

    /// "Kestrel · Insurance policy, 12 Nov 2026"
    static func title(_ details: DocumentDetails) -> String {
        let words = [details.sender, details.type].compactMap { $0 }.joined(separator: " · ")
        let date = DomFormat.day(details.letterDay, withYear: true)
        return words.isEmpty ? date : "\(words), \(date)"
    }

    /// "Replaces 10 Nov 2025?"
    static func question(_ item: FolderHome.ToCheck) -> String {
        "Replaces \(DomFormat.day(item.old.letterDay, withYear: true))?"
    }
}

/// Replace (ink) and Keep both (secondary): the owner's answer, saved on the newer letter, with Undo in the toast.
struct ReplacementButtons: View {
    @Environment(AppModel.self) private var model
    @State private var isAnswering = false
    let letter: DocumentID
    let old: DocumentID

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { buttons }
            VStack(spacing: 8) { buttons }
        }
    }

    @ViewBuilder
    private var buttons: some View {
        button("Replace", .replace)
            .buttonStyle(PrimaryButtonStyle())
            .accessibilityHint("The old letter stays where it is.")
            .accessibilityIdentifier("replace")
        button("Keep both", .keepBoth)
            .buttonStyle(SecondaryButtonStyle(onCard: true, isMain: true))
            .accessibilityHint("Both letters stay on the folder page.")
            .accessibilityIdentifier("keep-both")
    }

    private func button(_ title: String, _ choice: ReplacementAnswer.Choice) -> some View {
        Button(title) {
            isAnswering = true
            Task {
                await model.filing.answerReplacement(ReplacementAnswer(letter: letter, old: old, choice: choice))
                isAnswering = false
            }
        }
        .disabled(isAnswering)
    }
}
