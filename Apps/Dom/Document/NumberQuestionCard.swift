import DomCore
import SwiftUI

/// "New policy 40-112-993 · What is it?" under the summary card while the question is open: the guess selected,
/// other sections of the sender's, and Something else…. Tapping a row saves at once (with Undo); the File button
/// follows the selected row because the guess is already the letter's suggestion.
struct NumberQuestionCard: View {
    @Environment(AppModel.self) private var model
    @ScaledMetric(relativeTo: .headline) private var tracking: CGFloat = -0.2
    let question: NumberQuestion
    @State private var isChoosing = false

    private var isAnswering: Bool { model.cardQuestions.isAnsweringNumber }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(question.title)
                    .font(.headline)
                    .tracking(tracking)
                    .foregroundStyle(DomTheme.ink)
                Text("What is it?")
                    .font(.subheadline)
                    .foregroundStyle(DomTheme.muted)
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(question.rows.enumerated()), id: \.element.id) { index, option in
                    row(option, isSelected: option == question.selected)
                        .accessibilityIdentifier("number-option-\(index)")
                }
                Button {
                    isChoosing = true
                } label: {
                    HStack(spacing: 12) {
                        Text("Something else…").foregroundStyle(DomTheme.ink)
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
                .disabled(isAnswering)
                .accessibilityHint("Lists every section it could be, or none of them.")
                .accessibilityIdentifier("number-something-else")
            }
            .accessibilityElement(children: .contain)
            Text("Dom remembers your answer for every letter with this number.")
                .font(.footnote)
                .foregroundStyle(DomTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 8)
        .sensoryFeedback(.selection, trigger: model.cardQuestions.numberAnswered)
        .sheet(isPresented: $isChoosing) { NumberChoiceSheet(question: question) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("number-question")
    }

    private func row(_ option: NumberQuestion.Option, isSelected: Bool) -> some View {
        Button {
            Task { await model.cardQuestions.answerNumber(question.normalised, choice: option.choice) }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? DomTheme.accent : DomTheme.muted)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(option.heading).foregroundStyle(DomTheme.ink)
                    Text(option.cardTitle)
                        .font(.subheadline)
                        .foregroundStyle(DomTheme.muted)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(isAnswering)
        .accessibilityLabel("\(option.heading), \(option.cardTitle)")
        .accessibilityValue(isSelected ? "Selected" : "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityHint("Saves your answer.")
    }
}

/// "Which is it?": every card's sections that can hold this number, then None of these.
private struct NumberChoiceSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let question: NumberQuestion

    var body: some View {
        NavigationStack {
            List {
                ForEach(question.more) { group in
                    Section {
                        ForEach(group.options) { option in
                            Button { answer(option.choice) } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(option.heading).foregroundStyle(DomTheme.ink)
                                    Text(option.cardTitle)
                                        .font(.subheadline)
                                        .foregroundStyle(DomTheme.muted)
                                }
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(option.heading), \(option.cardTitle)")
                        }
                    } header: {
                        SectionHeader(title: group.topFolder)
                    }
                    .domRows()
                }
                Section {
                    Button { answer(.none) } label: {
                        Text("None of these")
                            .foregroundStyle(DomTheme.ink)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("number-none")
                } footer: {
                    Text("Dom won't ask about this number again.")
                }
                .domRows()
            }
            .domList()
            .navigationTitle("Which is it?")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .disabled(model.cardQuestions.isAnsweringNumber)
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 420)
        #endif
        .presentationDetents([.medium, .large])
        .accessibilityIdentifier("number-sheet")
    }

    private func answer(_ choice: NumberChoice) {
        Task {
            await model.cardQuestions.answerNumber(question.normalised, choice: choice)
            dismiss()
        }
    }
}
