import DomCore
import SwiftUI

/// At the top of Inbox: one rule Dom spotted in the folders ("Always put letters from Kestrel in Car?", Always /
/// No thanks), or "Dom has 3 rule ideas" (Review opens Settings, Later hides them on this device). After Always it
/// says what the rule does, then goes. Shown while `FilingModel.cardIdeas` has ideas or `ideaSaved` is set.
struct RuleIdeaCard: View {
    @Environment(AppModel.self) private var model
    #if os(macOS)
    @Environment(\.openSettings) private var openSettings
    #endif
    @ScaledMetric(relativeTo: .body) private var padding: CGFloat = 20
    @ScaledMetric(relativeTo: .headline) private var tracking: CGFloat = -0.2

    static func isShown(_ filing: FilingModel) -> Bool {
        filing.ideaSaved != nil || !filing.cardIdeas.isEmpty
    }

    var body: some View {
        Group {
            if let saved = model.filing.ideaSaved {
                Label {
                    Text(saved)
                        .foregroundStyle(DomTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(DomTheme.success)
                }
                .font(.subheadline.weight(.medium))
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            } else {
                let ideas = model.filing.cardIdeas
                if let idea = ideas.first, ideas.count == 1 {
                    content(title: FilingModel.ideaQuestion(idea), line: FilingModel.ideaReason(idea)) {
                        Button("Always") { Task { await model.filing.addIdea(idea, fromCard: true) } }
                            .buttonStyle(PrimaryButtonStyle(isBusy: model.filing.isSavingIdea))
                            .accessibilityHint("Dom suggests this folder for the next letter \(idea.kind == .from ? "from" : "to") \(idea.name).")
                        Button("No thanks") { Task { await model.filing.declineIdea(idea) } }
                            .buttonStyle(SecondaryButtonStyle(onCard: true, isMain: true))
                            .accessibilityHint("Dom won't ask about this again.")
                    }
                } else {
                    content(title: "Dom has \(ideas.count) rule ideas", line: "Senders whose letters always land in the same folder.") {
                        Button("Review", action: review)
                            .buttonStyle(PrimaryButtonStyle())
                            .accessibilityHint("Opens Settings, where you can add or skip each one.")
                        Button("Later") { model.filing.hideIdeasForNow() }
                            .buttonStyle(SecondaryButtonStyle(onCard: true, isMain: true))
                            .accessibilityHint("Hides this until Dom spots a new one.")
                    }
                }
            }
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DomTheme.surface, in: .rect(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("rule-idea")
    }

    private func content(title: String, line: String, @ViewBuilder buttons: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                    .tracking(tracking)
                    .foregroundStyle(DomTheme.ink)
                Text(line)
                    .font(.subheadline)
                    .foregroundStyle(DomTheme.muted)
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            let buttons = buttons()
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { buttons }
                VStack(spacing: 8) { buttons }
            }
        }
    }

    private func review() {
        #if os(macOS)
        openSettings()
        #else
        model.navigation.isShowingSettings = true
        #endif
    }
}
