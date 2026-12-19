import DomCore
import SwiftUI

/// "Sort this folder": why it is off, the confirm words, the reading progress, then the list of new names and places
/// with a tick on each and Apply. Leaving the sheet stops the reading; nothing moves before Apply.
struct SortFolderView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppModel.self) private var model

    private var sort: SortModel { model.sort }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle(title)
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar { toolbar }
        }
        #if os(iOS)
        .presentationDetents([.large])
        #else
        .frame(minWidth: 480, minHeight: 420)
        #endif
        .interactiveDismissDisabled(sort.phase == .applying)
        .onChange(of: sort.phase) { _, phase in
            if phase == .done { dismiss() }
        }
        .onDisappear { sort.cancel() }
    }

    private var title: String {
        switch sort.phase {
        case .confirm: "Sort \(sort.name)?"
        default: "Sort \(sort.name)"
        }
    }

    @ViewBuilder
    private var content: some View {
        switch sort.phase {
        case .confirm:
            if case .off(let why) = sort.reader {
                message(why).accessibilityIdentifier("sort-off")
            } else {
                message(sort.confirmMessage).accessibilityIdentifier("sort-confirm")
            }
        case .reading(let current, let total):
            VStack(spacing: 16) {
                ProgressView(value: Double(current), total: Double(max(total, 1)))
                    .accessibilityHidden(true)
                Text("Reading \(max(current, 1)) of \(total) \(sort.placeWords)")
                    .font(.body)
                    .foregroundStyle(DomTheme.ink)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("sort-progress")
            }
            .padding(24)
            .frame(maxWidth: DomTheme.readableWidth, maxHeight: .infinity)
        case .list(let list):
            listView(list)
        case .applying, .done:
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func message(_ text: String) -> some View {
        ScrollView {
            Text(text)
                .font(.body)
                .foregroundStyle(DomTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: DomTheme.readableWidth, alignment: .leading)
                .padding(24)
        }
    }

    private func listView(_ list: SortList) -> some View {
        List {
            if list.proposals.isEmpty {
                Text("Every letter already fits.")
                    .foregroundStyle(DomTheme.ink)
                    .frame(minHeight: 44, alignment: .leading)
            } else {
                Section {
                    ForEach(list.proposals) { proposal in
                        Toggle(isOn: tick(proposal.id)) {
                            ProposalRow(proposal: proposal)
                        }
                        .accessibilityLabel(Self.spoken(proposal))
                        .accessibilityIdentifier("sort-row")
                    }
                } footer: {
                    footer(list)
                }
                .domRows()
            }
            if list.proposals.isEmpty, !list.footer.isEmpty {
                footer(list)
                    .listRowBackground(Color.clear)
            }
        }
        .domList()
    }

    private func footer(_ list: SortList) -> some View {
        Text(list.footer)
            .font(.footnote)
            .foregroundStyle(DomTheme.muted)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func tick(_ id: DocumentID) -> Binding<Bool> {
        Binding(
            get: { !sort.unticked.contains(id) },
            set: { on in
                if on { sort.unticked.remove(id) } else { sort.unticked.insert(id) }
            }
        )
    }

    /// "Rename and move: Scan.pdf to 2026-10-28 · Kestrel · Premium · Car.pdf, from Car › Kestrel to Car › Insurance".
    static func spoken(_ proposal: SortProposal) -> String {
        let from = FolderPath.display(of: proposal.fromFolder)
        let to = FolderPath.display(of: proposal.toFolder) + (proposal.isNewFolder ? ", a new folder" : "")
        let renames = proposal.fromName != proposal.toName
        return switch (renames, proposal.moves) {
        case (true, true): "Rename and move: \(proposal.fromName) to \(proposal.toName), from \(from) to \(to)"
        case (false, true): "Move: \(proposal.fromName), from \(from) to \(to)"
        default: "Rename: \(proposal.fromName) to \(proposal.toName)"
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        switch sort.phase {
        case .confirm:
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            if sort.canStart {
                ToolbarItem(placement: .confirmationAction) {
                    Button(sort.startTitle) { sort.start() }
                        .accessibilityIdentifier("sort-start")
                }
            }
        case .reading:
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
        case .list(let list):
            ToolbarItem(placement: .cancellationAction) {
                Button(list.proposals.isEmpty ? "Done" : "Cancel") { dismiss() }
            }
            if !list.proposals.isEmpty {
                let count = list.proposals.filter { !sort.unticked.contains($0.id) }.count
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply \(count)") { Task { await sort.apply() } }
                        .disabled(count == 0)
                        .accessibilityIdentifier("sort-apply")
                }
            }
        case .applying, .done:
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") {}.disabled(true)
            }
        }
    }
}

/// Old name muted, new name in ink, and the move when the place changes ("New" for a folder not made yet).
private struct ProposalRow: View {
    let proposal: SortProposal

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if proposal.fromName != proposal.toName {
                Text(proposal.fromName)
                    .font(.subheadline)
                    .foregroundStyle(DomTheme.muted)
            }
            Text(proposal.toName)
                .foregroundStyle(DomTheme.ink)
            if proposal.moves {
                HStack(spacing: 8) {
                    Text("\(FolderPath.display(of: proposal.fromFolder)) → \(FolderPath.display(of: proposal.toFolder))")
                        .font(.subheadline)
                        .foregroundStyle(DomTheme.muted)
                    if proposal.isNewFolder {
                        Chip(text: "New")
                    }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 4)
    }
}
