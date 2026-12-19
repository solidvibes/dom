import DomCore
import SwiftUI

/// "Add your Mistral key" / "Add your Claude key", from Settings › Reading: the key page in a sheet with Cancel.
struct KeySheet: View {
    @Environment(\.dismiss) private var dismiss
    let provider: ReaderKind

    var body: some View {
        NavigationStack {
            KeyPage(provider: provider) { dismiss() }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                }
        }
        #if os(macOS)
        .frame(width: 480, height: 600)
        #endif
    }
}

/// The key page: what leaves and who it reads for, before any text does; the key field while none is saved here.
/// Save key (or Read with …, when the key is already here) saves it in the Keychain and makes this AI the household's.
/// The typed key is never shown back, logged or kept outside the Keychain.
struct KeyPage: View {
    @Environment(AppModel.self) private var model
    @ScaledMetric(relativeTo: .body) private var symbolWidth: CGFloat = 28
    let provider: ReaderKind
    /// First open's "Use Claude instead" and Back, under the lines; none in the sheet.
    var alternatives: [(title: String, action: () -> Void)] = []
    let done: () -> Void
    @State private var typed = ""
    @State private var problem: ProviderKey.Problem?

    private var name: String { ReadingSettings.name(provider) }
    private var hasKey: Bool { model.readingChoice.keyState(provider) != .none }

    /// With alternatives (first open) every button sits in the page, so none hides another at any text size; the sheet
    /// keeps Save Key in the bar.
    var body: some View {
        if alternatives.isEmpty {
            page.domActionBar { primary }
        } else {
            page
        }
    }

    private var primary: some View {
        Button(hasKey ? "Read with \(name)" : "Save Key", action: save)
            .disabled(!hasKey && typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                SheetHeader(eyebrow: "Online reading", title: Text(hasKey ? "Read with \(name)" : "Add your \(name) key"))
                if !hasKey {
                    field
                }
                VStack(alignment: .leading, spacing: 16) {
                    line("doc.text", "\(appName) sends the text of each new letter to \(company), with names in it, so it can tell who it's for. Never the photo or the PDF.")
                    if provider == .mistral {
                        retention
                    }
                    line("person.2", "This key reads the letters of everyone who uses this \(Flavor.current.folderName) folder.")
                    line("folder", foldersLine)
                    line("creditcard", costLine)
                    line("key", "Your key stays in your iCloud Keychain. Remove it in Settings › Reading to stop.")
                }
                if !alternatives.isEmpty {
                    VStack(spacing: 12) {
                        primary
                            .buttonStyle(PrimaryButtonStyle())
                            .keyboardShortcut(.defaultAction)
                        ForEach(alternatives, id: \.title) { alternative in
                            Button(alternative.title, action: alternative.action)
                                .buttonStyle(SecondaryButtonStyle(isMain: true))
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 24)
            .frame(maxWidth: 560, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(DomTheme.paper)
    }

    private var appName: String { Flavor.current.appName }
    private var company: String { provider == .claude ? "Claude (Anthropic)" : "Mistral" }

    @ViewBuilder
    private var field: some View {
        VStack(alignment: .leading, spacing: 8) {
            SecureField("Paste your \(name) key", text: $typed, prompt: Text("Paste your \(name) key"))
                .labelsHidden()
                .textContentType(.password)
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif
                .autocorrectionDisabled()
                .textFieldStyle(.plain)
                .onSubmit(save)
                .onChange(of: typed) { problem = nil }
                .padding(.horizontal, 16)
                .frame(minHeight: 48)
                .background(DomTheme.surface, in: .rect(cornerRadius: 12, style: .continuous))
                .accessibilityLabel("Paste your \(name) key")
            if let problem {
                Label(text(for: problem), systemImage: "exclamationmark.circle")
                    .font(.subheadline)
                    .foregroundStyle(DomTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Link(destination: keysPage) {
                Label("Get a key", systemImage: "arrow.up.forward.square")
                    .foregroundStyle(DomTheme.ink)
                    .underline()
                    .frame(minHeight: 44)
            }
            .accessibilityHint("Opens \(company)'s website")
        }
    }

    /// Mistral's terms as they are: it keeps the text, it is not zero data retention yet.
    private var retention: some View {
        VStack(alignment: .leading, spacing: 4) {
            line("clock.arrow.circlepath", "Mistral keeps the text under its own terms. It isn't zero data retention yet.")
            Link(destination: URL(string: "https://legal.mistral.ai/terms")!) {
                Label("Mistral's terms", systemImage: "arrow.up.forward.square")
                    .foregroundStyle(DomTheme.ink)
                    .underline()
                    .frame(minHeight: 44)
            }
            .padding(.leading, symbolWidth + 12)
            .accessibilityHint("Opens Mistral's website")
        }
    }

    private func line(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: symbol)
                .foregroundStyle(DomTheme.ink)
                .frame(width: symbolWidth)
                .accessibilityHidden(true)
            Text(text)
                .foregroundStyle(DomTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    /// The folders as they are now, so the page never promises a list the household changed.
    private var foldersLine: String {
        let choice = model.readingChoice.choice ?? ReadingChoice()
        let left = choice.excludedFolders + (choice.mePapersExcluded ? ["Me papers"] : [])
        guard !left.isEmpty else { return "Online AIs read every folder. Change it in Settings › Reading." }
        return "Online AIs read every folder except \(left.formatted(.list(type: .and))). Change it in Settings › Reading."
    }

    private var costLine: String {
        switch provider {
        case .claude: "You pay Anthropic for what you use, with prepaid credit. About 1 to 2 cents a letter."
        default: "You pay Mistral for what you use. Less than a cent a letter."
        }
    }

    private var keysPage: URL {
        provider == .claude
            ? URL(string: "https://console.anthropic.com/settings/keys")!
            : URL(string: "https://console.mistral.ai/api-keys")!
    }

    private func save() {
        if !hasKey {
            guard !typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            if let problem = model.readingChoice.addKey(typed, for: provider) {
                self.problem = problem
                return
            }
            typed = ""
        }
        model.readingChoice.choose(provider)
        done()
    }

    private func text(for problem: ProviderKey.Problem) -> String {
        switch problem {
        case .notAKey:
            provider == .claude
                ? "That doesn't look like a Claude key. It starts with sk-ant-."
                : "That doesn't look like a Mistral key. Copy it again from Mistral's console."
        case .adminKey: "That's an admin key. Create a normal API key instead."
        case .notSaved: "Couldn't save the key in Keychain. Try again."
        }
    }
}
