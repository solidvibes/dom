import DomCore
import SwiftUI

/// "Filed in Car › Insurance. Always put letters from HKV in Car › Insurance?" with Always and Just this once.
/// No timer: it stays until answered. After Always it says what the rule does, then goes.
struct RuleOfferToast: View {
    @Environment(AppModel.self) private var model
    @State private var isSaving = false
    let offer: RuleOffer

    var body: some View {
        Group {
            if let saved = offer.saved {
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
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Filed in \(offer.folder.display).")
                            .font(.subheadline)
                            .foregroundStyle(DomTheme.muted)
                        Text(FilingModel.ruleQuestion(offer))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(DomTheme.ink)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityElement(children: .combine)
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) { buttons }
                        VStack(spacing: 8) { buttons }
                    }
                }
            }
        }
        .padding(16)
        .domGlass(.regular, in: .rect(cornerRadius: 24))
        .padding(.horizontal, 16)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("rule-offer")
    }

    @ViewBuilder
    private var buttons: some View {
        Button("Always") { answer(always: true) }
            .buttonStyle(PrimaryButtonStyle(isBusy: isSaving))
            .accessibilityHint("Dom suggests this folder for the next letter \(offer.preposition) \(offer.name).")
        Button("Just this once") { answer(always: false) }
            .buttonStyle(SecondaryButtonStyle(onCard: true, isMain: true))
            .accessibilityHint("Dom remembers nothing.")
    }

    private func answer(always: Bool) {
        guard !isSaving else { return }
        isSaving = always
        Task {
            await model.filing.answerRuleOffer(always: always)
            isSaving = false
        }
    }
}
