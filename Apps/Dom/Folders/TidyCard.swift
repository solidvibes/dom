import DomCore
import SwiftUI

/// "Move 4 letters from Car › Kestrel to Car › Insurance" (an old folder) or "Move 2 letters from Bank & Tax › Tax to
/// Example Ventures › Tax" (a To rule) with an ink Move button. Moving: a spinner in the button
/// and every tidy-up card waits. Done: the card leaves and the Undo toast shows. Letters that stayed: a line says why.
struct TidyCard: View {
    @Environment(AppModel.self) private var model
    @ScaledMetric(relativeTo: .body) private var padding: CGFloat = 20
    @ScaledMetric(relativeTo: .headline) private var tracking: CGFloat = -0.2
    let suggestion: TidySuggestion

    var body: some View {
        let count = suggestion.ids.count
        let letters = count == 1 ? "1 letter" : "\(count) letters"
        VStack(alignment: .leading, spacing: 12) {
            Label {
                Text("Move \(letters) from \(suggestion.from.display) to \(suggestion.to.display)")
                    .font(.headline)
                    .tracking(tracking)
                    .foregroundStyle(DomTheme.ink)
            } icon: {
                Image(systemName: "folder.badge.gearshape")
                    .foregroundStyle(DomTheme.ink)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(Self.keeps(suggestion))
                if suggestion.isNew {
                    Text("\(suggestion.to.display) is made when you move.")
                }
            }
            .font(.subheadline)
            .foregroundStyle(DomTheme.muted)
            if let stayed = model.filing.tidyStayed[suggestion.id] {
                Label(stayed, systemImage: "exclamationmark.circle")
                    .font(.subheadline)
                    .foregroundStyle(DomTheme.ink)
                    .accessibilityIdentifier("tidy-stayed")
            }
            Button("Move \(letters)") {
                Task { await model.filing.tidy(suggestion) }
            }
            .buttonStyle(PrimaryButtonStyle(isBusy: model.filing.tidying == suggestion.id))
            .disabled(model.filing.tidying != nil)
            .accessibilityIdentifier("tidy-move")
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DomTheme.surface, in: .rect(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tidy-card")
        .cardRow()
    }

    /// "They get the label “Kestrel”. Car › Kestrel stays." or, for a To rule, "They're addressed to Example
    /// Ventures. Bank & Tax › Tax stays."
    static func keeps(_ suggestion: TidySuggestion) -> String {
        let stays = "\(suggestion.from.display) stays."
        let one = suggestion.ids.count == 1
        switch suggestion.reason {
        case .toRule(let name):
            return "\(one ? "It's" : "They're") addressed to \(name). \(stays)"
        case .oldFolder(let label):
            guard let label else { return stays }
            return "\(one ? "It gets" : "They get") the label “\(label)”. \(stays)"
        }
    }
}
