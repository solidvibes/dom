import DomCore
import SwiftUI

/// Makes or changes one rule: the conditions a letter must all have (ticked), where it goes, and what else happens.
/// Opened from Settings, a folder page or a letter's "Make this a rule…", prefilled from that letter. The last section
/// says how many letters the rule fits and what to check; Save works with a flag too. From the Mac scheme's ＋, Go to
/// offers only the folders one level inside the folder clicked (`limit`).
struct RuleSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var draft: RuleDraft
    /// The letter the sheet was opened from.
    let letter: DocumentID?
    let limit: FolderPicker.Limit?
    @State private var labels: String
    @State private var amount: String
    @State private var choosingFolder = false
    @State private var isSaving = false
    @State private var problem: String?
    @State private var result: DoorCheck.Result?

    init(draft: RuleDraft, letter: DocumentID? = nil, limit: FolderPicker.Limit? = nil) {
        _draft = State(initialValue: draft)
        self.letter = letter
        self.limit = limit
        _labels = State(initialValue: draft.labels.joined(separator: ", "))
        _amount = State(initialValue: draft.amount.map { String(format: "%.2f", Double($0.minor) / 100) } ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                conditions
                goTo
                also
                fits
                if !draft.isNew {
                    Section {
                        Button("Delete Rule", role: .destructive, action: delete)
                            .frame(minHeight: 44)
                    }
                    .domRows()
                }
            }
            .domList()
            .disabled(isSaving)
            .navigationTitle(draft.isNew ? "New Rule" : "Edit Rule")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(draft.rule == nil || isSaving)
                }
            }
            .sheet(isPresented: $choosingFolder) {
                FolderPicker(suggestion: nil, selection: $draft.folder, forRule: true, limit: limit)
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

    // MARK: Conditions

    private var conditions: some View {
        Section {
            textRow(.sender, "From", field: "Sender", text: $draft.sender)
            textRow(.addressee, "To", field: "Name on the address", text: $draft.addressee)
            textRow(.type, "Type", field: "Type", text: $draft.type)
            if draft.numbers.isEmpty {
                textRow(.number, "Has", field: "Number", text: $draft.number)
            } else {
                ForEach(draft.numbers, id: \.shown) { number in
                    row(
                        Binding(get: { draft.ticked.contains(.number) && draft.number == number.shown }, set: { pickNumber(number.shown, $0) }),
                        "Has \(number.shown)"
                    ) {
                        Text(number.label)
                            .foregroundStyle(DomTheme.muted)
                    }
                }
            }
            textRow(.words, "Words", field: "Words in the letter", text: $draft.words)
            row(tick(.amount), "Amount") {
                Picker("Over or under", selection: $draft.amountSide) {
                    Text("Over").tag(SortingRule.AmountBound.Side.over)
                    Text("Under").tag(SortingRule.AmountBound.Side.under)
                }
                .labelsHidden()
                .fixedSize()
                TextField("Amount", text: $amount, prompt: Text("0.00"))
                    .labelsHidden()
                    .accessibilityLabel("Amount")
                    .multilineTextAlignment(.trailing)
                    #if os(iOS)
                    .keyboardType(.decimalPad)
                    #endif
                    .onChange(of: amount) {
                        draft.amount = AmountField.amount(from: amount, currency: draft.amount?.currency ?? "EUR")
                        setTick(.amount, draft.amount != nil)
                    }
            }
            row(tick(.payment), "Payment") {
                Picker("Payment", selection: $draft.payment) {
                    Text("To pay").tag(SortingRule.Payment.toPay)
                    Text("Paid").tag(SortingRule.Payment.paid)
                    Text("No payment").tag(SortingRule.Payment.none)
                }
                .labelsHidden()
                .fixedSize()
            }
        } header: {
            SectionHeader(title: "Letters that match all ticked")
        } footer: {
            if isTooShort {
                Label("Use at least 2 letters or numbers.", systemImage: "exclamationmark.circle")
                    .foregroundStyle(DomTheme.ink)
            }
        }
        .domRows()
    }

    /// A ticked text that no letter could fit.
    private var isTooShort: Bool {
        [(RuleDraft.Condition.sender, draft.sender), (.addressee, draft.addressee), (.type, draft.type), (.words, draft.words)]
            .contains { condition, text in
                let name = SortingRule.cleanName(text)
                return draft.ticked.contains(condition) && !name.isEmpty && name.filter { $0.isLetter || $0.isNumber }.count < 2
            }
    }

    /// Typing ticks the row; emptying it unticks it.
    private func textRow(_ condition: RuleDraft.Condition, _ title: String, field: String, text: Binding<String>) -> some View {
        row(tick(condition), title) {
            TextField(field, text: text, prompt: Text(field))
                .labelsHidden()
                .accessibilityLabel(field)
                .multilineTextAlignment(.trailing)
                .autocorrectionDisabled()
                .onChange(of: text.wrappedValue) { setTick(condition, draft.has(condition)) }
        }
    }

    private func row(_ isOn: Binding<Bool>, _ title: String, @ViewBuilder value: () -> some View) -> some View {
        HStack(spacing: 12) {
            Toggle(title, isOn: isOn)
                .toggleStyle(TickStyle())
            Spacer(minLength: 8)
            value()
        }
        .frame(minHeight: 44)
    }

    private func tick(_ condition: RuleDraft.Condition) -> Binding<Bool> {
        Binding(get: { draft.ticked.contains(condition) }, set: { setTick(condition, $0) })
    }

    private func setTick(_ condition: RuleDraft.Condition, _ isOn: Bool) {
        if isOn { draft.ticked.insert(condition) } else { draft.ticked.remove(condition) }
    }

    /// One number per rule: ticking one unticks the other.
    private func pickNumber(_ shown: String, _ isOn: Bool) {
        if isOn {
            draft.number = shown
            draft.ticked.insert(.number)
        } else if draft.number == shown {
            draft.ticked.remove(.number)
        }
    }

    // MARK: Go to

    private var goTo: some View {
        Section {
            Button {
                choosingFolder = true
            } label: {
                LabeledContent {
                    Text(draft.folder?.display ?? "Choose")
                        .foregroundStyle(DomTheme.muted)
                        .multilineTextAlignment(.trailing)
                } label: {
                    Label("Folder", systemImage: "folder")
                        .foregroundStyle(DomTheme.ink)
                }
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Folder")
            .accessibilityValue(draft.folder.map { $0.components.joined(separator: ", ") } ?? "None chosen")
        } header: {
            SectionHeader(title: "Go to")
        } footer: {
            Text("The rule only sets the suggestion. Nothing is filed until you tap File.")
                .foregroundStyle(DomTheme.muted)
        }
        .domRows()
    }

    // MARK: Also

    private var also: some View {
        Section {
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
        } header: {
            SectionHeader(title: "Also")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text("Up to \(LabelRules.maxCount) labels, separated by commas.")
                if draft.canFileAsIs, draft.fileAsIs {
                    Text("Dom won't read it with the AI. It still finds a total, pay-by or objection date printed on the letter.")
                }
            }
            .foregroundStyle(DomTheme.muted)
        }
        .domRows()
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
    @ViewBuilder
    private var fits: some View {
        Section {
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
        .domRows()
    }

    /// Why Save is off.
    private var missing: String {
        if draft.folder == nil { return "Choose where these letters go." }
        if draft.conditions.isValid { return "File as-is needs a type and a sender." }
        return "Tick what a letter must have."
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

/// A square that is ticked (Dom blue, as a selection) or empty, before the row's title; reads as a switch.
private struct TickStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: configuration.isOn ? "checkmark.square.fill" : "square")
                    .foregroundStyle(configuration.isOn ? DomTheme.accent : DomTheme.muted)
                    .accessibilityHidden(true)
                configuration.label
                    .foregroundStyle(DomTheme.ink)
            }
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
        }
    }
}
