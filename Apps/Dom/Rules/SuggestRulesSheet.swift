import DomCore
import SwiftUI

/// The rules Dom takes from one letter for one folder (`RulesFromLetter`), each a sentence to tick, with how many letters
/// it fits; one already there can't be ticked. Nothing is ticked at first and nothing is saved until Add, which adds every
/// ticked line as its own rule in one write.
struct SuggestRulesSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let item: LibraryItem
    @State var folder: FolderPath
    @State private var proposals: [RulesFromLetter.Proposal]?
    @State private var counts: [String: Int] = [:]
    @State private var ticked: Set<String> = []
    @State private var choosingFolder = false
    @State private var isSaving = false
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            List {
                header
                if let proposals {
                    if proposals.isEmpty {
                        DomSection {
                            Text(isMade ? "Dom found nothing on this letter to make a rule from." : "This folder isn't made yet. File a letter into it first.")
                                .foregroundStyle(DomTheme.muted)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(minHeight: 44, alignment: .leading)
                        }
                    } else {
                        DomSection(footer: "Each ticked line becomes its own rule. Nothing is saved until you tap Add.") {
                            ForEach(proposals) { proposal in
                                row(proposal)
                            }
                        }
                    }
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .listRowBackground(Color.clear)
                }
            }
            .domList()
            .tint(DomTheme.ink)
            .disabled(isSaving)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .domActionBar {
                Button(ticked.count > 1 ? "Add \(ticked.count) rules" : "Add rule", action: add)
                    .disabled(ticked.isEmpty || isSaving)
                    .accessibilityIdentifier("add-suggested-rules")
            }
            .sheet(isPresented: $choosingFolder) {
                FolderPicker(suggestion: nil, selection: Binding(get: { folder }, set: { if let path = $0 { folder = path } }), forRule: true)
            }
            .alert(
                "Couldn't save the rules",
                isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } }),
                presenting: problem
            ) { _ in
                Button("OK", role: .cancel) {}
            } message: { problem in
                Text(problem)
            }
            .task(id: folder) { await load() }
        }
        #if os(macOS)
        .frame(minWidth: 440, minHeight: 480)
        #endif
    }

    private var isMade: Bool { model.library?.folderPaths.contains(folder.path) == true }

    /// "SUGGEST RULES" over "For Car › Insurance", with Change.
    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            SheetHeader(eyebrow: "Suggest rules", title: Text("For \(folder.display)"))
            Button("Change") { choosingFolder = true }
                .font(.body.weight(.semibold))
                .foregroundStyle(DomTheme.ink)
                .buttonStyle(.plain)
                .frame(minHeight: 44)
                .accessibilityLabel("Change folder")
                .accessibilityHint("Opens the list of folders.")
        }
        .listRowInsets(EdgeInsets(top: 8, leading: 20, bottom: 8, trailing: 20))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    private func row(_ proposal: RulesFromLetter.Proposal) -> some View {
        let isTicked = ticked.contains(proposal.id)
        let detail = detail(of: proposal)
        return Button {
            if isTicked { ticked.remove(proposal.id) } else { ticked.insert(proposal.id) }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Image(systemName: isTicked ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isTicked ? DomTheme.accent : DomTheme.muted)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(proposal.rule.summary)
                        .foregroundStyle(proposal.blocked == nil ? DomTheme.ink : DomTheme.muted)
                    if let detail {
                        Text(detail)
                            .font(.subheadline)
                            .foregroundStyle(DomTheme.muted)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(proposal.blocked != nil)
        .accessibilityLabel(proposal.rule.summary)
        .accessibilityValue(detail ?? "")
        .accessibilityAddTraits(isTicked ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: isTicked)
    }

    /// "Already a rule", "Already a rule for Car", or "Fits 4 letters you have" once counted.
    private func detail(of proposal: RulesFromLetter.Proposal) -> String? {
        switch proposal.blocked {
        case .alreadyHere: return "Already a rule"
        case .elsewhere(let other): return "Already a rule for \(other.display)"
        case nil:
            guard let count = counts[proposal.id] else { return nil }
            return "Fits \(count == 1 ? "1 letter" : "\(count) letters") you have"
        }
    }

    private func load() async {
        proposals = nil
        ticked = []
        counts = [:]
        guard isMade else {
            proposals = []
            return
        }
        let found = await model.filing.rulesFromLetter(for: item, in: folder)
        guard !Task.isCancelled else { return }
        proposals = found
        guard let check = model.doorCheck else { return }
        let rules = found.filter { $0.blocked == nil }.map(\.rule)
        let counted = await Task.detached { Dictionary(uniqueKeysWithValues: rules.map { ($0.id, check.check($0).count) }) }.value
        guard !Task.isCancelled else { return }
        counts = counted
    }

    private func add() {
        let rules = (proposals ?? []).filter { ticked.contains($0.id) }.map(\.rule)
        guard !rules.isEmpty else { return }
        isSaving = true
        Task {
            if let message = await model.organize.saveRules(rules) {
                problem = message
            } else {
                AccessibilityNotification.Announcement(
                    "Added \(rules.count == 1 ? "1 rule" : "\(rules.count) rules") for \(folder.display)."
                ).post()
                dismiss()
            }
            isSaving = false
        }
    }
}
