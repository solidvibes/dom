import DomCore
import SwiftUI

/// "Move 4 letters from Car › Kestrel to Car › Insurance" (an old folder), "Move 2 letters from Bank & Tax › Tax to
/// Example Ventures › Tax" (a To rule) or "Move 3 letters to Apartment › Insurance" (a number, with Not now) with an
/// ink Move button. Moving: a spinner in the button and every tidy-up card waits. Done: the card leaves and the Undo
/// toast shows. Letters that stayed: a line says why.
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
                Text(Self.title(suggestion))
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
            let move = Button("Move \(letters)") {
                Task { await model.filing.tidy(suggestion) }
            }
            .buttonStyle(PrimaryButtonStyle(isBusy: model.filing.tidying == suggestion.id))
            .disabled(model.filing.tidying != nil)
            .accessibilityIdentifier("tidy-move")
            if case .number = suggestion.reason {
                let buttons = Group {
                    move
                    Button("Not now") { model.organize.hideTidyForNow(suggestion) }
                        .buttonStyle(SecondaryButtonStyle(onCard: true, isMain: true))
                        .disabled(model.filing.tidying != nil)
                        .accessibilityHint("Hides this on this device until its letters change.")
                        .accessibilityIdentifier("tidy-not-now")
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { buttons }
                    VStack(spacing: 8) { buttons }
                }
            } else {
                move
            }
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DomTheme.surface, in: .rect(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tidy-card")
        .cardRow()
    }

    static func title(_ suggestion: TidySuggestion) -> String {
        let count = suggestion.ids.count
        let letters = count == 1 ? "1 letter" : "\(count) letters"
        if case .number = suggestion.reason { return "Move \(letters) to \(suggestion.to.display)" }
        return "Move \(letters) from \(suggestion.from.display) to \(suggestion.to.display)"
    }

    /// "They get the label “Kestrel”. Car › Kestrel stays.", for a To rule "They're addressed to Example Ventures.
    /// Bank & Tax › Tax stays.", for a number "They belong to your home contents insurance on Flat Lindenstraße.
    /// They're in Bank & Tax › Insurance now."
    static func keeps(_ suggestion: TidySuggestion) -> String {
        let stays = "\(suggestion.from.display) stays."
        let one = suggestion.ids.count == 1
        switch suggestion.reason {
        case .number(_, _, let section, let thing):
            let on = thing.map { " on \($0)" } ?? ""
            return "\(one ? "It belongs" : "They belong") to your \(lowercasedStart(section))\(on). "
                + "\(one ? "It's" : "They're") in \(suggestion.from.display) now."
        case .toRule(let name):
            return "\(one ? "It's" : "They're") addressed to \(name). \(stays)"
        case .oldFolder(let label):
            guard let label else { return stays }
            return "\(one ? "It gets" : "They get") the label “\(label)”. \(stays)"
        }
    }

    /// "Home contents insurance" → "home contents insurance"; a heading starting with a name such as "VHV" stays.
    static func lowercasedStart(_ heading: String) -> String {
        let firstWord = heading.prefix { $0 != " " }
        guard let first = firstWord.first, !firstWord.dropFirst().contains(where: \.isUppercase) else { return heading }
        return first.lowercased() + heading.dropFirst()
    }
}
