import DomCore
import SwiftUI

/// Where the letter goes, its paper copy, the name it will have, and on the iPhone "File in <Folder>"
/// (on the Mac it is in the toolbar and the Letter menu).
struct FilingSection: View {
    @Environment(AppModel.self) private var model
    let item: LibraryItem
    let details: DocumentDetails
    let edit: DetailsEdit?
    @Binding var chosenFolder: FolderPath?
    /// The chosen folder as spelled on disk, starting at the suggestion; `isNew` when filing makes it.
    let folder: (path: FolderPath, isNew: Bool)?
    let isFiling: Bool
    let file: () -> Void
    /// Into Dom Sorter's suggestion after a read again, or a folder picked with Move to… (an Inbox letter is filed there).
    let move: (FolderPath) -> Void
    @State private var isPicking = false
    @State private var isMoving = false
    @State private var ruleDraft: RuleDraft?
    @State private var suggestingIn: FolderPath?

    private var isInInbox: Bool { item.folder == DomFolder.inboxName }

    var body: some View {
        Section {
            knownNumber
            if isInInbox {
                Button {
                    isPicking = true
                } label: {
                    HStack {
                        Text("Folder")
                        Spacer(minLength: 12)
                        if let folder {
                            Label(
                                folder.isNew ? "New · \(folder.path.display)" : folder.path.display,
                                systemImage: folder.isNew ? "folder.badge.plus" : "folder"
                            )
                            .multilineTextAlignment(.trailing)
                        } else {
                            Text("Choose")
                        }
                    }
                    .frame(minHeight: 44)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(folder.map { "Folder: \($0.path.components.joined(separator: ", "))\($0.isNew ? ". New \(model.placement.newKind(of: $0.path).noun)" : "")" } ?? "Folder: choose")
                .accessibilityHint("Opens the list of folders.")
                .sheet(isPresented: $isPicking) {
                    FolderPicker(
                        suggestion: model.placement.suggestion(for: item),
                        selection: Binding(get: { folder?.path }, set: { chosenFolder = $0 })
                    )
                }
                if let rule = model.suggestingRule(for: item) {
                    Text("Suggested by your rule: \(rule.summary)")
                        .font(.subheadline)
                        .foregroundStyle(DomTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let folder, folder.isNew, let joins = Self.joinLine(folder.path, model: model) {
                    Text(joins)
                        .font(.subheadline)
                        .foregroundStyle(DomTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if details.readByRule != nil {
                    muted("Named by your rule, not read by the AI.")
                }
                hint(in: folder?.path)
                suggestRules(in: folder?.path)
            } else {
                LabeledContent("Folder") { Text(FolderPath.display(of: item.folder)).foregroundStyle(DomTheme.muted) }
                hint(in: FolderPath(path: item.folder))
                suggestRules(in: FolderPath(path: item.folder))
                if let suggestion = model.placement.moveSuggestion(for: item) {
                    Button { move(suggestion.path) } label: {
                        Label(
                            Self.moveTitle(suggestion, model: model),
                            systemImage: suggestion.isNew ? "folder.badge.plus" : "folder"
                        )
                        .foregroundStyle(DomTheme.ink)
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .disabled(isFiling)
                    .accessibilityLabel("Move to \(suggestion.path.components.joined(separator: ", "))\(suggestion.isNew ? ". New \(model.placement.newKind(of: suggestion.path).noun)" : "")")
                    .accessibilityHint("Dom read the letter again and suggests this folder.")
                }
            }
            if edit == nil {
                Button {
                    isMoving = true
                } label: {
                    Label("Move to…", systemImage: "folder")
                        .foregroundStyle(DomTheme.ink)
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .disabled(isFiling)
                .accessibilityHint(isInInbox ? "Opens the list of folders and files the letter in the one you pick." : "Opens the list of folders.")
                .sheet(isPresented: $isMoving) {
                    FolderPicker(
                        suggestion: isInInbox ? model.placement.suggestion(for: item) : model.placement.moveSuggestion(for: item),
                        selection: Binding(get: { FolderPath(path: item.folder) }, set: { if let path = $0 { move(path) } }),
                        action: isInInbox ? .fileHere : .moveHere
                    )
                }
            }
            PaperCopyPicker(details: details)
            LabeledContent("File name") {
                Text(fileName)
                    .font(.footnote)
                    .foregroundStyle(DomTheme.muted)
                    .multilineTextAlignment(.trailing)
                    .textSelection(.enabled)
            }
            // Here, not on the hint, which goes once the rule is saved.
            .sheet(item: $ruleDraft) { RuleSheet(draft: $0, letter: details.id) }
            .sheet(isPresented: Binding(get: { suggestingIn != nil }, set: { if !$0 { suggestingIn = nil } })) {
                if let suggestingIn { SuggestRulesSheet(item: item, folder: suggestingIn) }
            }
        } header: {
            SectionHeader(title: "Filing")
        }
        .domRows()
        #if os(iOS)
        if isInInbox, edit == nil {
            Section {
                Button(Self.fileTitle(folder, model: model), action: file)
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(folder == nil || isFiling)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
        }
        #endif
    }

    /// After picking a folder other than Dom's: "Dom suggested Car › Insurance." (Inbox) or "Moved here from Work."
    /// (filed by hand this session), then "Make this a rule…", which opens the rule sheet prefilled from the letter.
    @ViewBuilder
    private func hint(in path: FolderPath?) -> some View {
        if let hint = model.filing.ruleHint(for: item, in: path) {
            if isInInbox, let suggestion = model.placement.suggestion(for: item) {
                muted("Dom suggested \(suggestion.path.display).")
            } else if !isInInbox, let from = model.filing.placedFrom(item), from != DomFolder.inboxName {
                muted("Moved here from \(FolderPath.display(of: from)).")
            }
            Button {
                ruleDraft = model.filing.ruleDraft(for: item, hint: hint)
            } label: {
                Label("Make this a rule…", systemImage: "plus.circle")
                    .foregroundStyle(DomTheme.ink)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens a rule for letters like this one, going to \(hint.folder.display).")
            .accessibilityIdentifier("rule-hint")
        }
    }

    /// Opens the sentence rules Dom takes from the letter for its folder: off until it has one, and while that folder
    /// isn't made yet.
    @ViewBuilder
    private func suggestRules(in path: FolderPath?) -> some View {
        if !details.isHeld {
            let isMade = path.map { model.library?.folderPaths.contains($0.path) == true } ?? false
            let why: String? = path == nil ? "Choose a folder first." : isMade ? nil : "File the letter first."
            Button {
                suggestingIn = path
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "text.badge.plus")
                        .foregroundStyle(why == nil ? DomTheme.ink : DomTheme.muted)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Suggest rules")
                            .foregroundStyle(why == nil ? DomTheme.ink : DomTheme.muted)
                        if let why {
                            Text(why)
                                .font(.subheadline)
                                .foregroundStyle(DomTheme.muted)
                        }
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .disabled(why != nil || isFiling)
            .accessibilityLabel("Suggest rules")
            .accessibilityHint(why ?? "Shows rules Dom can make from this letter for \(path?.display ?? "its folder").")
            .accessibilityIdentifier("suggest-rules")
        }
    }

    private func muted(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(DomTheme.muted)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// "Policy 40-112-993" over "Home contents insurance · Flat Lindenstraße", opening the card at that section.
    @ViewBuilder
    private var knownNumber: some View {
        if let number = details.accountNumber, let cardID = number.card, let slotID = number.slot,
           let card = model.card(cardID), let slot = card.slot(slotID) {
            let kind = number.field.flatMap(AccountNumberKind.init(field:)) ?? .customer
            let title = "\(kind.label.prefix(1).uppercased())\(kind.label.dropFirst()) \(number.shown)"
            Button {
                model.navigation.show(.card(cardID, slot: slotID))
            } label: {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).foregroundStyle(DomTheme.ink)
                        Text("\(slot.heading) · \(card.shortTitle)")
                            .font(.subheadline)
                            .foregroundStyle(DomTheme.muted)
                    }
                    .multilineTextAlignment(.leading)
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
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(title), \(slot.heading), \(card.shortTitle)")
            .accessibilityHint("Opens the card.")
            .accessibilityIdentifier("known-number")
        }
    }

    /// "File in Insurance", or "File in new topic “Parking”", "File in new employer “Acme GmbH”",
    /// "File in new folder “Misc”" when filing makes a folder that isn't on the list.
    static func fileTitle(_ folder: (path: FolderPath, isNew: Bool)?, model: AppModel) -> String {
        guard let folder else { return "Choose a folder to file" }
        guard folder.isNew else { return "File in \(folder.path.name)" }
        return "File in new \(model.placement.newKind(of: folder.path).noun) “\(folder.path.name)”"
    }

    /// "Move to new topic Car › Parking"
    static func moveTitle(_ suggestion: (path: FolderPath, isNew: Bool), model: AppModel) -> String {
        suggestion.isNew ? "Move to new \(model.placement.newKind(of: suggestion.path).noun) \(suggestion.path.display)" : "Move to \(suggestion.path.display)"
    }

    /// Under a new folder: what filing into it does to the lists. `nil` for a plain new folder.
    static func joinLine(_ path: FolderPath, model: AppModel) -> String? {
        switch model.placement.newKind(of: path) {
        case .topic where path.depth == 3: "“\(path.name)” joins the topics for every employer, so Dom can use it next time."
        case .topic: "“\(path.name)” joins the topics for \(path.top), so Dom can use it next time."
        case .employer: "“\(path.name)” is a new employer in \(path.top)."
        case .folder: nil
        }
    }

    /// While editing a name part (date, sender, type, subject): the name it will get; otherwise the name it has.
    private var fileName: String {
        guard let edit else { return item.fileName }
        let preview = DetailsEditor.previewName(edit, addedAt: details.addedAt)
        return preview == DetailsEditor.previewName(DetailsEdit(details), addedAt: details.addedAt) ? item.fileName : preview
    }
}
