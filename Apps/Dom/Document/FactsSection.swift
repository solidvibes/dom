import DomCore
import SwiftUI

/// What the letter keeps track of: the kind, the thing, every field that is set, extra facts, and the letter it replaces or
/// that replaced it (tap to open). No facts, no section.
struct FactsSection: View {
    @Environment(AppModel.self) private var model
    @ScaledMetric(relativeTo: .headline) private var tracking: CGFloat = -0.2
    let details: DocumentDetails

    var body: some View {
        if let facts = details.facts {
            Section {
                VStack(alignment: .leading, spacing: 2) {
                    Text(facts.heading)
                        .font(.headline)
                        .tracking(tracking)
                        .foregroundStyle(DomTheme.ink)
                    if let thing = facts.thing {
                        Text(thing)
                            .font(.subheadline)
                            .foregroundStyle(DomTheme.muted)
                    }
                }
                .accessibilityElement(children: .combine)
                ForEach(facts.setFields, id: \.field.key) { field, value in
                    LabeledContent(field.label) {
                        Text(DomFormat.fact(value))
                            .monospacedDigit()
                            .foregroundStyle(DomTheme.muted)
                    }
                }
                if !facts.extra.isEmpty {
                    Text(FactTile.extra(facts.extra))
                        .font(.footnote)
                        .foregroundStyle(DomTheme.muted)
                }
                if let old = model.replacedLetter(of: details) {
                    link("Replaces", old)
                }
                if let new = model.replacingLetter(of: details) {
                    link("Replaced by", new)
                }
            } header: {
                SectionHeader(title: "Facts")
            }
            .domRows()
            .accessibilityIdentifier("facts-section")
        }
    }

    /// "Replaces Kestrel · Insurance policy, 10 Nov 2025 ›"
    private func link(_ words: String, _ other: DocumentDetails) -> some View {
        Button {
            model.navigation.show(.document(other.id))
        } label: {
            HStack(spacing: 8) {
                Text("\(words) \(ReplacementsToCheck.title(other))")
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(DomTheme.muted)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens that letter.")
    }
}
