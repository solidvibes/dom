import DomCore
import SwiftUI

/// Makes or changes one rule, read as a sentence on top: "Letters from Kestrel go to Car". Up to three parts (From,
/// For, Mentions), an older rule's other parts kept, where it goes and what else happens. Opened from Settings, a folder
/// page, the Mac scheme or a letter (prefilled from it). The last section says how many letters the rule fits and what to
/// check; the one button works with a flag too.
struct RuleSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var draft: RuleDraft
    /// The letter the sheet was opened from.
    let letter: DocumentID?
    @State private var labels: String
    @State private var choosingFolder = false
    @State private var isSaving = false
    @State private var problem: String?
    @State private var result: DoorCheck.Result?
    @FocusState private var focused: RuleDraft.Part?

    init(draft: RuleDraft, letter: DocumentID? = nil) {
        _draft = State(initialValue: draft)
        self.letter = letter
        _labels = State(initialValue: draft.labels.joined(separator: ", "))
    }

    var body: some View {
        NavigationStack {
            List {
                header
                parts
                goTo
                andThen
                fits
                if !draft.isNew {
                    DomSection {
                        Button("Delete rule", role: .destructive, action: delete)
                            .foregroundStyle(DomTheme.error)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }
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
                Button(draft.isNew ? "Add rule" : "Save", action: save)
                    .disabled(draft.rule == nil || isSaving)
                    .accessibilityIdentifier("save-rule")
            }
            .sheet(isPresented: $choosingFolder) {
                FolderPicker(suggestion: nil, selection: $draft.folder, forRule: true)
            }
            .alert(
                "Couldn't save the rule",
                isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } }),
                presenting: problem
            ) { _ in
                Button("OK", role: .cancel) {}
            } message: { problem in
                Text(problem)
            }
            .task(id: draft) { await check() }
        }
        #if os(macOS)
        .frame(minWidth: 440, minHeight: 560)
        #endif
    }

    // MARK: Sentence

    /// "NEW RULE" over the sentence, the part being typed underlined in Dom blue.
    private var header: some View {
        SheetHeader(eyebrow: draft.isNew ? "New rule" : "Edit rule", title: sentence)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .accessibilityValue(selectedValue.map { "selected: \($0)" } ?? "")
            .listRowInsets(EdgeInsets(top: 8, leading: 20, bottom: 16, trailing: 20))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }

    private var sentence: Text {
        let segments = draft.segments
        guard !segments.isEmpty else {
            return Text("Add a condition to start.").foregroundStyle(DomTheme.muted)
        }
        var text = Text(verbatim: "")
        for (offset, segment) in segments.enumerated() {
            let words = offset == 0 ? segment.text : " \(segment.text)"
            let piece = segment.part != nil && segment.part == focused
                ? Text(verbatim: words).underline(color: DomTheme.accent)
                : Text(verbatim: words)
            text = Text("\(text)\(piece)")
        }
        guard let folder = draft.folder else { return text }
        return Text("\(text) go to \(folder.display)")
    }

    /// The words of the part being typed, for VoiceOver.
    private var selectedValue: String? {
        focused.flatMap { draft.value(of: $0) }.flatMap { SortingRule.cleanName($0).isEmpty ? nil : $0 }
    }

    // MARK: Parts

    private var parts: some View {
        DomSection("Letters") {
            ForEach(RuleDraft.Part.allCases.filter { draft.value(of: $0) != nil }, id: \.self) { part in
                SentencePartRow(part: part, draft: $draft, focused: $focused)
            }
            ForEach(draft.kept.items, id: \.self) { item in
                KeptPartRow(text: draft.kept.text(item)) { draft.kept.remove(item) }
            }
            let offers = draft.offers
            if !offers.isEmpty {
                Menu {
                    ForEach(offers, id: \.self) { offer in
                        Button(Self.title(of: offer)) {
                            draft.add(offer)
                            if offer.value.isEmpty { focused = offer.part }
                        }
                    }
                } label: {
                    DomRow("Add a condition", systemImage: "plus.circle")
                }
                .menuStyle(.button)
                .menuIndicator(.hidden)
                .buttonStyle(.plain)
                .accessibilityIdentifier("add-condition")
            }
        } footer: {
            let isTooShort = RuleDraft.Part.allCases.contains(where: draft.isTooShort)
            if isTooShort || !draft.kept.items.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    if isTooShort {
                        Label("Use at least 2 letters or numbers.", systemImage: "exclamationmark.circle")
                            .foregroundStyle(DomTheme.ink)
                    }
                    if !draft.kept.items.isEmpty {
                        Text("Older rule parts still work. You can remove them, not add them.")
                    }
                }
            }
        }
    }

    /// "from Kestrel", "mention 40112993"; an empty part: "From (sender)".
    private static func title(of offer: RuleDraft.Offer) -> String {
        guard offer.value.isEmpty else { return "\(SentencePartRow.verb(offer.part)) \(offer.value)" }
        return switch offer.part {
        case .from: "From (sender)"
        case .for: "For (name on the address)"
        case .mentions: "Mentions (words or a number)"
        }
    }

    // MARK: Go to

    private var goTo: some View {
        DomSection("Go to", footer: "The rule only sets the suggestion. Nothing is filed until you tap File.") {
            Button {
                choosingFolder = true
            } label: {
                DomRow("Folder", value: draft.folder?.display ?? "Choose", systemImage: "folder", showsChevron: true)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Folder")
            .accessibilityValue(draft.folder.map { $0.components.joined(separator: ", ") } ?? "None chosen")
        }
    }

    // MARK: And then

    private var andThen: some View {
        DomSection("And then") {
            LabeledContent {
                TextField("None", text: $labels)
                    .accessibilityLabel("Labels")
                    .multilineTextAlignment(.trailing)
                    .onChange(of: labels) {
                        draft.labels = Array(labels.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                            .prefix(LabelRules.maxCount))
                    }
            } label: {
                Text("Labels")
            }
            .frame(minHeight: 44)
            Toggle("Mark as paid", isOn: $draft.paid)
                .frame(minHeight: 44)
            Toggle("No reminder", isOn: $draft.reminderOff)
                .frame(minHeight: 44)
            if draft.canFileAsIs {
                Toggle("File as-is", isOn: $draft.fileAsIs)
                    .frame(minHeight: 44)
                if draft.fileAsIs {
                    asIsField("Type", text: $draft.asIsType)
                    asIsField("Sender", text: $draft.asIsSender)
                }
            }
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text("Up to \(LabelRules.maxCount) labels, separated by commas.")
                if draft.canFileAsIs, draft.fileAsIs {
                    Text("Dom won't read it with the AI. It still finds a total, pay-by or objection date printed on the letter.")
                }
            }
        }
    }

    private func asIsField(_ title: String, text: Binding<String>) -> some View {
        LabeledContent {
            TextField(title, text: text)
                .accessibilityLabel("File as-is \(title.lowercased())")
                .multilineTextAlignment(.trailing)
                .autocorrectionDisabled()
        } label: {
            Text(title)
        }
        .frame(minHeight: 44)
    }

    // MARK: Fits

    /// "Fits this letter and 4 you already have.", then each flag; an overlap lists its letters.
    private var fits: some View {
        DomSection {
            if draft.rule == nil {
                Text(missing)
                    .foregroundStyle(DomTheme.muted)
                    .frame(minHeight: 44, alignment: .leading)
            } else if let result {
                Text(result.fitsLine(including: letter))
                    .foregroundStyle(DomTheme.ink)
                    .frame(minHeight: 44, alignment: .leading)
                    .accessibilityIdentifier("rule-fits")
                if let rule = draft.rule {
                    ForEach(Array(result.flags.enumerated()), id: \.offset) { _, flag in
                        flagRow(flag, rule: rule)
                    }
                }
            }
        }
    }

    /// Why Save is off.
    private var missing: String {
        if draft.folder == nil { return "Choose where these letters go." }
        if draft.conditions.isValid { return "File as-is needs a type and a sender." }
        return draft.conditions.count == 0 ? "Add a condition to start." : "Use at least 2 letters or numbers."
    }

    @ViewBuilder
    private func flagRow(_ flag: DoorCheck.Flag, rule: SortingRule) -> some View {
        let message = Label(flag.message(for: rule), systemImage: "exclamationmark.circle")
            .foregroundStyle(DomTheme.ink)
            .fixedSize(horizontal: false, vertical: true)
        if case .overlap(_, let letters, _) = flag {
            DisclosureGroup {
                ForEach(letters, id: \.self) { id in
                    Text(model.library?.items.first { $0.details?.id == id }.map(InboxRow.title(of:)) ?? "A letter")
                        .foregroundStyle(DomTheme.muted)
                }
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    message
                    Text(letters.count == 1 ? "Show the letter" : "Show the \(letters.count) letters")
                        .font(.subheadline)
                        .foregroundStyle(DomTheme.muted)
                }
            }
            .frame(minHeight: 44)
        } else {
            message
                .frame(minHeight: 44, alignment: .leading)
        }
    }

    /// Counts again a moment after the last change, off the main actor.
    private func check() async {
        try? await Task.sleep(for: .milliseconds(250))
        guard !Task.isCancelled else { return }
        guard let rule = draft.rule, let check = model.doorCheck else {
            result = nil
            return
        }
        let found = await Task.detached { check.check(rule) }.value
        guard !Task.isCancelled else { return }
        result = found
    }

    // MARK: Save

    private func save() {
        guard let rule = draft.rule else { return }
        isSaving = true
        Task {
            if let message = await model.organize.saveRule(rule) {
                problem = message
            } else {
                dismiss()
            }
            isSaving = false
        }
    }

    private func delete() {
        isSaving = true
        Task {
            if let message = await model.organize.removeRule(id: draft.id) {
                problem = message
            } else {
                dismiss()
            }
            isSaving = false
        }
    }
}
