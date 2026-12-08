import DomCore
import SwiftUI

/// "Use company topics": one tap gives a top folder the six topics a company's papers sort into. Shown only where
/// `TopicList.offersCompanyTopics` says so.
struct CompanyTopicsRow: View {
    @Environment(AppModel.self) private var model
    let area: String
    @State private var isWorking = false

    var body: some View {
        Button {
            isWorking = true
            Task {
                if let message = await model.organize.useCompanyTopics(in: area) {
                    model.notice = Notice(title: "Couldn't add the topics", message: message)
                }
                isWorking = false
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Label("Use company topics", systemImage: "plus")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(DomTheme.ink)
                Text(TopicList.companyTopics.joined(separator: ", "))
                    .font(.subheadline)
                    .foregroundStyle(DomTheme.muted)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(isWorking)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Use company topics")
        .accessibilityValue(TopicList.companyTopics.joined(separator: ", "))
        .accessibilityHint("Adds these six topics to \(area).")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("use-company-topics")
    }
}
