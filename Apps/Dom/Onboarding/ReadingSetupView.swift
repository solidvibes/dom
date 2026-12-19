#if os(macOS)
import DomCore
import DomSorting
import SwiftUI

/// "How should Dom read your letters?" on the Mac: in first run after the folder, and once per Mac for installs from
/// before the choice (`ReadingChoiceSheet`). Continue writes the household's choice and names this Mac the reader; Dom's
/// own AI then downloads (with Apple's AI reading meanwhile), an online AI first shows its key page. Not Now (Escape)
/// changes nothing.
struct ReadingSetupView: View {
    @Environment(AppModel.self) private var model
    @Bindable var reader: ReaderModel
    let done: () -> Void
    @State private var option: Option?
    @State private var page = Page.choice
    @State private var provider = ReaderKind.mistral

    private enum Option: Hashable {
        case builtIn, apple, online, ollama
    }

    private enum Page {
        case choice, download, key
    }

    private var appName: String { Flavor.current.appName }
    private var builtIn: BuiltInModel { reader.builtIn }
    private var size: String { builtIn.bytes.formatted(.byteCount(style: .file)) }

    var body: some View {
        Group {
            switch page {
            case .choice: choice
            case .download: download
            case .key: key
            }
        }
        .background(DomTheme.paper)
        .onAppear { reader.markReadingChoiceAsked() }
        .task {
            while !Task.isCancelled {
                await reader.refreshModels()
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    /// The person's pick, else the household's reader as it is now (read again while this shows), so a Mac from before
    /// sees what reads today; Dom's own AI on a first open or when that reader can't be picked here.
    private var selected: Option {
        if let option { return option }
        switch model.readingChoice.choice?.reader {
        case .apple where model.readingChoice.apple == .ready: return .apple
        case .mistral, .claude: return .online
        case .ollama where ollamaFound: return .ollama
        default: return .builtIn
        }
    }

    private var ollamaFound: Bool {
        if case .ready = reader.guide { return true }
        return false
    }

    /// No other Mac and no Dom Sorter reads, so Continue makes this Mac the reader.
    private var readsHere: Bool {
        switch reader.verdict {
        case .thisMac, .noneNamed: true
        case .otherMac, .oldSorter: false
        }
    }

    // MARK: The choice

    private var choice: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    TestBadge()
                    SheetHeader(eyebrow: appName, title: Text("How should \(appName) read your letters?"))
                    Text("\(appName) reads each letter to name it, sort it and find what you have to do. You can change this any time in Settings.")
                        .foregroundStyle(DomTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 8)
                .listRowBackground(Color.clear)
            }
            DomSection {
                OptionRow(
                    title: "On this Mac, private",
                    detail: reader.ownModelReady
                        ? "\(appName)'s own AI (\(builtIn.displayName)), already on this Mac. Nothing leaves your Mac."
                        : "\(appName)'s own AI (\(builtIn.displayName)). Nothing leaves your Mac. One download, \(size).",
                    tag: Chip(text: "Recommended"), isSelected: selected == .builtIn
                ) { option = .builtIn }
                OptionRow(
                    title: "Start now, no download", detail: "Apple's AI on this Mac. Ready at once, simpler readings.",
                    tag: model.readingChoice.apple == .ready ? Chip(text: "Instant") : AppleChip.make(model.readingChoice.apple, device: "Mac"),
                    isSelected: selected == .apple
                ) { option = .apple }
                .disabled(model.readingChoice.apple != .ready)
                OptionRow(
                    title: "Online, with your own key",
                    detail: "Mistral or Claude. Best readings. The letter's text goes to them, never the scan.",
                    tag: Chip(text: "Your key"), isSelected: selected == .online
                ) { option = .online }
                if case .ready(let name) = reader.guide {
                    OptionRow(
                        title: "Ollama", detail: "Found on this Mac, with \(name).", tag: Chip(text: "Found", style: .good),
                        isSelected: selected == .ollama
                    ) { option = .ollama }
                }
            }
            DomSection {
                OpenAtLoginRow(loginItem: reader.loginItem)
            } footer: {
                switch reader.verdict {
                case .otherMac, .oldSorter: Text(reader.stateWords)
                case .thisMac, .noneNamed: EmptyView()
                }
            }
            Section {
                notNow
                    .listRowBackground(Color.clear)
            }
        }
        .domList()
        .toggleStyle(.switch)
        .domActionBar {
            Button("Continue", action: next)
        }
    }

    /// Leaves without writing anything; Settings › Reading has the same choice.
    private var notNow: some View {
        Button("Not Now", action: done)
            .buttonStyle(SecondaryButtonStyle(isMain: true))
            .keyboardShortcut(.cancelAction)
    }

    private func next() {
        switch selected {
        case .builtIn:
            model.readingChoice.choose(.builtIn)
            readHere()
            if reader.ownModelReady || !readsHere {
                done()
            } else {
                reader.getBuiltInModel()
                page = .download
            }
        case .apple:
            model.readingChoice.choose(.apple)
            readHere()
            done()
        case .ollama:
            model.readingChoice.chooseOllama(reader.ollamaInUse ?? reader.model)
            readHere()
            done()
        case .online:
            provider = model.readingChoice.choice?.reader == .claude ? .claude : .mistral
            page = .key
        }
    }

    /// Only when no other Mac or the old Dom Sorter reads: taking the role from another Mac stays a choice in Settings.
    private func readHere() {
        if readsHere { reader.readHere() }
    }

    // MARK: Dom's own AI downloads

    private var download: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SheetHeader(eyebrow: appName, title: Text("Getting \(appName)'s AI"))
                switch reader.builtInDownload {
                case .downloading(let done):
                    ProgressView(value: done ?? 0) {
                        Text("\(downloaded(done)) of \(size). You can close this window; it carries on.")
                            .foregroundStyle(DomTheme.ink)
                    }
                    .tint(DomTheme.ink)
                    .accessibilityValue((done ?? 0).formatted(.percent.precision(.fractionLength(0))))
                case .failed:
                    Text("Couldn't get \(builtIn.displayName). Check the internet connection and try again.")
                        .foregroundStyle(DomTheme.ink)
                    Button("Try Again") { reader.getBuiltInModel() }
                        .buttonStyle(SecondaryButtonStyle(isMain: true))
                case .idle:
                    Text(reader.ownModelReady ? "\(builtIn.displayName) is on this Mac." : "The download stopped.")
                        .foregroundStyle(DomTheme.ink)
                }
                Text(meanwhile)
                    .foregroundStyle(DomTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                if reader.builtInDownload.isDownloading {
                    Button("Cancel Download") {
                        reader.cancelBuiltInDownload()
                        page = .choice
                    }
                    .buttonStyle(SecondaryButtonStyle(isMain: true))
                }
            }
            .padding(24)
            .frame(maxWidth: 560, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .domActionBar {
            Button("Continue", action: done)
        }
    }

    private var meanwhile: String {
        if reader.qwen3Ready {
            return "Meanwhile Qwen3 4B reads new letters, so nothing waits. When the download finishes, \(appName) switches over by itself."
        }
        if model.readingChoice.apple == .ready {
            return "Meanwhile Apple's AI reads new letters, so nothing waits. When the download finishes, \(appName) switches over by itself."
        }
        return "New letters wait in Inbox until it's done. Then \(appName) reads them by itself."
    }

    private func downloaded(_ done: Double?) -> String {
        Int64(Double(builtIn.bytes) * (done ?? 0)).formatted(.byteCount(style: .file))
    }

    // MARK: Online: the key page

    private var key: some View {
        let other: ReaderKind = provider == .mistral ? .claude : .mistral
        return KeyPage(
            provider: provider,
            alternatives: [
                (title: "Use \(ReadingSettings.name(other)) Instead", action: { provider = other }),
                (title: "Back", action: { page = .choice }),
                (title: "Not Now", action: done),
            ]
        ) {
            readHere()
            done()
        }
        .id(provider)
    }
}

/// The same question once on each Mac that used Dom before the choice, with its current reader selected.
struct ReadingChoiceSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ReadingSetupView(reader: model.reading) { dismiss() }
            .frame(width: 560, height: 680)
    }
}
#endif
