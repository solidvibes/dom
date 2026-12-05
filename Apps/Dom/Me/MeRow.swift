import DomCore
import SwiftUI

/// One row on the Me page: "ID card" with "Number: L01X00T47" and "Expires on: 3 Mar 2031", then where it comes from.
/// The row opens the card at that section; the source opens its letter (on screen a button, for VoiceOver an action).
struct MeRow: View {
    @Environment(AppModel.self) private var model
    let entry: ProfileEntry

    var body: some View {
        let letter = CardWords.letterID(entry.source, model: model)
        VStack(alignment: .leading, spacing: 4) {
            Button {
                model.navigation.show(.card(entry.card, slot: entry.slot))
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(DomTheme.ink)
                        .multilineTextAlignment(.leading)
                    ForEach(lines, id: \.self) { line in
                        Text(line)
                            .font(.subheadline)
                            .monospacedDigit()
                            .foregroundStyle(DomTheme.ink)
                            .multilineTextAlignment(.leading)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityValue(spokenValues)
            .accessibilityHint("Opens the card at this section.")
            .accessibilityAddTraits(.isButton)
            .accessibilityActions {
                if let letter {
                    Button("Open letter") { model.navigation.show(.document(letter)) }
                }
            }
            .accessibilityIdentifier("me-row")
            source(letter)
        }
    }

    /// "Opel Corsa · sold 2023" for a past car or home.
    private var title: String {
        guard !entry.isCurrent, entry.kind == .car || entry.kind == .home,
              let status = model.card(entry.card).flatMap({ CardWords.status($0.status) })
        else { return entry.title }
        return "\(entry.title) · \(status)"
    }

    /// "Number: L01X00T47", "Expires on: 3 Mar 2031".
    private var lines: [String] {
        entry.fields.map { "\($0.label): \(CardWords.values([$0]))" }
    }

    /// "Number: L01X00T47. Expires on: 3 Mar 2031.", read after the title.
    private var spokenValues: String {
        entry.fields.map { "\($0.label): \(CardWords.values([$0], spoken: true))." }.joined(separator: " ")
    }

    @ViewBuilder
    private func source(_ letter: DocumentID?) -> some View {
        let words = CardWords.source(entry.source, model: model)
        if let letter {
            Button {
                model.navigation.show(.document(letter))
            } label: {
                Text(words)
                    .font(.footnote)
                    .underline()
                    .foregroundStyle(DomTheme.muted)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the letter.")
            .accessibilityIdentifier("me-source")
        } else {
            Text(words)
                .font(.footnote)
                .foregroundStyle(DomTheme.muted)
        }
    }
}
