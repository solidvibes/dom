import DomCore
import SwiftUI

/// "Not for you?" on a letter Dom Sorter found addressed to someone else: It's for me makes the reminder and event
/// (with Undo), Not mine, keep it leaves the letter as it is. On an Inbox card and on the letter page.
struct AddresseeCard: View {
    @Environment(AppModel.self) private var model
    @ScaledMetric(relativeTo: .headline) private var tracking: CGFloat = -0.2
    @ScaledMetric(relativeTo: .body) private var padding: CGFloat = 20
    let details: DocumentDetails
    /// In Inbox: its own Surface card under the letter's.
    var onCard = false
    @State private var isAnswering = false
    @State private var answered = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Not for you?")
                    .font(.headline)
                    .tracking(tracking)
                    .foregroundStyle(DomTheme.ink)
                    .accessibilityAddTraits(.isHeader)
                Text("This letter is addressed to \(Self.addressee(details)). Dom made no reminder and filled no card.")
                    .font(.subheadline)
                    .foregroundStyle(DomTheme.muted)
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { buttons }
                VStack(spacing: 8) { buttons }
            }
        }
        .padding(onCard ? padding : 0)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(onCard ? DomTheme.surface : .clear, in: .rect(cornerRadius: 24, style: .continuous))
        .sensoryFeedback(.success, trigger: answered)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("not-for-you")
    }

    @ViewBuilder
    private var buttons: some View {
        Button("It's for me") { answer(.yes) }
            .buttonStyle(PrimaryButtonStyle(isBusy: isAnswering))
            .accessibilityHint("Dom makes the reminder and calendar event and reads it for your cards.")
        Button("Not mine, keep it") { answer(.no) }
            .buttonStyle(SecondaryButtonStyle(onCard: true, isMain: true))
            .accessibilityHint("The letter stays, with no reminder.")
    }

    private func answer(_ answer: ForYou) {
        guard !isAnswering else { return }
        isAnswering = true
        answered += 1
        Task {
            await model.details.answerForYou(answer, for: details.id)
            isAnswering = false
        }
    }

    /// The addressee as Dom read it.
    static func addressee(_ details: DocumentDetails) -> String {
        details.addressee ?? "someone else"
    }

    /// "For Jamie Muster", on a letter answered Not mine.
    static func forLine(_ details: DocumentDetails) -> String? {
        details.forYou == .no ? "For \(addressee(details))" : nil
    }
}
