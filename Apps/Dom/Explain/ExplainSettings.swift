import DomCore
import SwiftUI

/// Settings › Explain letters: the switch (off by default), the owner's Claude key (Keychain only) and the answer
/// language. On the iPhone's Settings sheet and the Mac's General tab.
struct ExplainSettings: View {
    @Environment(AppModel.self) private var model
    @State private var typed = ""
    @State private var problem: ProviderKey.Problem?
    @State private var isRemoving = false

    private static let keysPage = URL(string: "https://console.anthropic.com/settings/keys")!
    private static let retentionPage = URL(string: "https://privacy.claude.com/en/articles/7996866-how-long-do-you-store-my-organization-s-data")!

    var body: some View {
        @Bindable var explain = model.explain
        DomSection("Explain letters") {
            Toggle("Explain with Claude", isOn: $explain.isOn)
                .foregroundStyle(DomTheme.ink)
                .frame(minHeight: 44)
            if explain.isOn {
                if explain.hasKey {
                    LabeledContent {
                        Text("Saved in Keychain").foregroundStyle(DomTheme.muted)
                    } label: {
                        Text("Claude key").foregroundStyle(DomTheme.ink)
                    }
                    .frame(minHeight: 44)
                    Button("Remove key", role: .destructive) { isRemoving = true }
                        .frame(minHeight: 44)
                        .confirmationDialog("Remove your Claude key?", isPresented: $isRemoving, titleVisibility: .visible) {
                            Button("Remove Key", role: .destructive) { explain.removeKey() }
                        } message: {
                            Text(removeMessage)
                        }
                } else {
                    keyField
                }
                Picker("Explain in", selection: $explain.language) {
                    Text("English").tag(ExplainLanguage.english)
                    Text(verbatim: "Български").tag(ExplainLanguage.bulgarian)
                }
                .foregroundStyle(DomTheme.ink)
                .frame(minHeight: 44)
            }
        } footer: {
            footer(isOn: explain.isOn)
        }
    }

    @ViewBuilder
    private var keyField: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                SecureField("Paste your key", text: $typed, prompt: Text("Paste your key"))
                    .labelsHidden()
                    .textContentType(.password)
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                    .autocorrectionDisabled()
                    .onSubmit(save)
                    .accessibilityLabel("Claude key")
                Button("Save", action: save)
                    .disabled(typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .frame(minHeight: 44)
            if let problem {
                Label(Self.text(for: problem), systemImage: "exclamationmark.circle")
                    .font(.subheadline)
                    .foregroundStyle(DomTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        Link(destination: Self.keysPage) {
            Label("Get a key", systemImage: "arrow.up.forward.square")
                .foregroundStyle(DomTheme.ink)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
    }

    @ViewBuilder
    private func footer(isOn: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if isOn {
                if !model.explain.hasKey {
                    Text("You pay Anthropic for what you use, with prepaid credit. A few cents a letter.")
                    if model.readingChoice.choice?.reader == .claude {
                        Text("Claude reads your household's letters too, so this key also sends their text to Claude for reading. See Settings › Reading.")
                    }
                }
                Text("Your scans never leave. Names, addresses, IBANs, tax, ID and customer numbers, phone numbers, emails and birth dates are replaced before anything is sent. By default Anthropic deletes it after a short time and doesn't train on it.")
                Link("Anthropic's privacy policy", destination: Self.retentionPage)
                    .underline()
            } else {
                Text("Sends one letter's text to Claude (Anthropic) when you tap Send. Your details are taken out first.")
            }
        }
    }

    /// The same key reads letters while Claude is the household's AI.
    private var removeMessage: String {
        let removed = "It's removed from all your devices. You can paste it again any time."
        return model.readingChoice.choice?.reader == .claude ? "\(removed) Online reading with Claude stops." : removed
    }

    private func save() {
        problem = model.explain.saveKey(typed)
        if problem == nil { typed = "" }
    }

    private static func text(for problem: ProviderKey.Problem) -> String {
        switch problem {
        case .notAKey: "That doesn't look like a Claude key. It starts with sk-ant-."
        case .adminKey: "That's an admin key. Create a normal API key instead."
        case .notSaved: "Couldn't save the key in Keychain. Try again."
        }
    }
}
