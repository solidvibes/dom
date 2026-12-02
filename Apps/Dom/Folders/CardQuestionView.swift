import DomCore
import SwiftUI

/// "To check": each "New car: BMW 320d · B-CD 567?" with Add car and It's the VW Golf (a menu with more cards).
struct CardQuestionsCard: View {
    @ScaledMetric(relativeTo: .body) private var padding: CGFloat = 20
    let questions: [CardsHome.Question]
    let choices: [CardsHome.Thing]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionHeader(title: "To check", count: questions.count)
            ForEach(questions) { question in
                if question.id != questions.first?.id {
                    DomTheme.line.frame(height: 1)
                }
                CardQuestionView(question: question, choices: choices)
            }
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DomTheme.surface, in: .rect(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("to-check")
    }
}

/// One question: the new thing, how many letters ask it, and the two answers. Answered at once; the letters fill the card.
struct CardQuestionView: View {
    @Environment(AppModel.self) private var model
    @ScaledMetric(relativeTo: .headline) private var tracking: CGFloat = -0.2
    let question: CardsHome.Question
    let choices: [CardsHome.Thing]

    private var isAnswering: Bool { model.cardQuestions.answering != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("New \(question.question.kind.noun): \(question.question.title)?")
                    .font(.headline)
                    .tracking(tracking)
                    .foregroundStyle(DomTheme.ink)
                if question.letters.count > 1 {
                    Text("From \(question.letters.count) letters")
                        .font(.subheadline)
                        .foregroundStyle(DomTheme.muted)
                }
            }
            .accessibilityElement(children: .combine)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { buttons }
                VStack(spacing: 8) { buttons }
            }
        }
        .sensoryFeedback(.success, trigger: model.cardQuestions.answered)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("card-question")
    }

    @ViewBuilder
    private var buttons: some View {
        Button("Add \(question.question.kind.noun)") { answer(.add) }
            .buttonStyle(PrimaryButtonStyle(isBusy: model.cardQuestions.answering == question.id))
            .disabled(isAnswering)
            .accessibilityHint("Makes a new card and fills it from these letters.")
            .accessibilityIdentifier("add-card")
        if choices.count == 1, let only = choices.first {
            Button(Self.itsThe(only.title)) { answer(.card(only.id)) }
                .buttonStyle(SecondaryButtonStyle(onCard: true, isMain: true))
                .disabled(isAnswering)
                .accessibilityHint("Fills that card from these letters.")
                .accessibilityIdentifier("its-the-card")
        } else if choices.count > 1 {
            Menu {
                ForEach(choices) { choice in
                    Button(Self.itsThe(choice.title)) { answer(.card(choice.id)) }
                }
            } label: {
                Text("It's one of these")
            }
            .buttonStyle(SecondaryButtonStyle(onCard: true, isMain: true))
            .disabled(isAnswering)
            .accessibilityHint("Pick the card these letters fill.")
            .accessibilityIdentifier("its-the-card")
        }
    }

    /// "It's the VW Golf", "It's Me".
    static func itsThe(_ title: String) -> String {
        title == CardKind.meTitle ? "It's \(title)" : "It's the \(title)"
    }

    private func answer(_ choice: CardChoice) {
        Task { await model.cardQuestions.answer(question, with: choice) }
    }
}
