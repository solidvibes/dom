#if os(macOS)
import DomCore
import DomSorting
import SwiftUI

/// "How should Dom read your letters?" on the Mac: in first run after the folder, and once per Mac for installs from
/// before the choice (`ReadingChoiceSheet`). Mistral comes first. Continue writes the household's choice and names this
/// Mac the reader; Dom's own AI then downloads (with Apple's AI reading meanwhile), an online AI first shows its key page
/// and, after Save Key, who reads Health and Me papers here. Not Now (Escape) changes nothing.
struct ReadingSetupView: View {
    @Environment(AppModel.self) private var model
    @Bindable var reader: ReaderModel
    let done: () -> Void
    @State private var option: Option?
    @State private var page = Page.choice
    @State private var provider = ReaderKind.mistral
    /// The download started from the Health and Me papers page, so the online AI reads meanwhile.
    @State private var downloadAfterKey = false

    private enum Option: Hashable {
        case builtIn, apple, online, ollama
    }

    private enum Page {
        case choice, download, key, local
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
            case .local: local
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
    /// sees what reads today; Mistral on a first open, Dom's own AI when that reader can't be picked here.
    private var selected: Option {
        if let option { return option }
        switch model.readingChoice.choice?.reader {
        case nil, .mistral, .claude: return .online
        case .apple where model.readingChoice.apple == .ready: return .apple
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
                    title: "Online with Mistral",
                    detail: "Best results. Needs your Mistral key. Each letter's text goes to Mistral.",
                    tag: Chip(text: "Recommended"), isSelected: selected == .online
                ) { option = .online }
                OptionRow(
                    title: "On this Mac",
                    detail: reader.ownModelReady
                        ? "\(appName)'s own AI (\(builtIn.displayName)), already on this Mac. Nothing leaves your Mac."
                        : "\(appName)'s own AI (\(builtIn.displayName)). Nothing leaves your Mac. One download, \(size).",
                    isSelected: selected == .builtIn
                ) { option = .builtIn }
                OptionRow(
                    title: "Start now, no download", detail: "Apple's AI on this Mac. Ready at once, simpler readings.",
                    tag: model.readingChoice.apple == .ready ? Chip(text: "Instant") : AppleChip.make(model.readingChoice.apple, device: "Mac"),
                    isSelected: selected == .apple
                ) { option = .apple }
                .disabled(model.readingChoice.apple != .ready)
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
                        page = downloadAfterKey ? .local : .choice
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
        if downloadAfterKey {
            return "Meanwhile \(ReadingSettings.name(provider)) reads new letters. Health and Me papers wait in Inbox until it's done."
        }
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
            if readsHere { page = .local } else { done() }
        }
        .id(provider)
    }

    // MARK: Health and Me papers never go online

    /// After Save Key: the local reader that reads the letters the folder check keeps off the online AI, or the
    /// download of Dom's own AI. Later leaves them waiting in Inbox; Settings › Reading offers the download.
    private var local: some View {
        let localName = reader.localModel.map(ReaderKind.name(of:))
        return ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SheetHeader(eyebrow: appName, title: Text("Health and Me papers stay on your Mac"))
                Text(localName.map { "Health and Me papers are read by \($0) on this Mac." }
                    ?? "\(appName)'s own AI reads them. One download, \(size).")
                    .foregroundStyle(DomTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if localName == nil {
                    Button("Later", action: done)
                        .buttonStyle(SecondaryButtonStyle(isMain: true))
                        .keyboardShortcut(.cancelAction)
                }
            }
            .padding(24)
            .frame(maxWidth: 560, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .domActionBar {
            if localName == nil {
                Button("Download") {
                    reader.getBuiltInModel()
                    downloadAfterKey = true
                    page = .download
                }
            } else {
                Button("Continue", action: done)
            }
        }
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
#else
import DomCore
import SwiftUI

/// "How should Dom read your letters?" on the iPhone, in first run after the folder: Mistral first, then Apple's AI on
/// this iPhone, then the Mac. Continue writes the household's choice; Mistral first shows its key page and nothing is
/// chosen before Save Key, then who reads Health and Me papers. Not Now changes nothing.
struct ReadingSetupView: View {
    @Environment(AppModel.self) private var model
    let done: () -> Void
    @State private var option: Option?
    @State private var page = Page.choice
    @State private var provider = ReaderKind.mistral

    private enum Option: Hashable {
        case online, apple, mac
    }

    private enum Page {
        case choice, key, local
    }

    private var appName: String { Flavor.current.appName }
    private var readingChoice: ReadingChoiceModel { model.readingChoice }
    /// A first `reading.json` from a Mac has Ollama as its reader without `macReader`, so Your Mac keeps it.
    private var macReader: ReaderKind {
        readingChoice.choice?.macReader ?? (readingChoice.choice?.reader == .ollama ? .ollama : .builtIn)
    }

    var body: some View {
        Group {
            switch page {
            case .choice: choice
            case .key: key
            case .local: local
            }
        }
        .background(DomTheme.paper)
    }

    /// The person's pick, else the household's reader as it is now; Mistral on a first open.
    private var selected: Option {
        if let option { return option }
        switch readingChoice.choice?.reader {
        case .apple where readingChoice.apple == .ready: return .apple
        case .builtIn, .ollama: return .mac
        default: return .online
        }
    }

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
                    title: "Online with Mistral",
                    detail: "Best results. Needs your Mistral key. Each letter's text goes to Mistral.",
                    tag: Chip(text: "Recommended"), isSelected: selected == .online
                ) { option = .online }
                OptionRow(
                    title: "Apple's AI", detail: "On this iPhone, built in. Simpler readings.",
                    tag: AppleChip.make(readingChoice.apple, device: "iPhone"), isSelected: selected == .apple
                ) { option = .apple }
                .disabled(readingChoice.apple != .ready)
                OptionRow(
                    title: "Your Mac", detail: "\(ReadingSettings.name(macReader)) on your Mac. Nothing leaves your devices.",
                    isSelected: selected == .mac
                ) { option = .mac }
            }
            Section {
                Button("Not Now", action: done)
                    .buttonStyle(SecondaryButtonStyle(isMain: true))
                    .listRowBackground(Color.clear)
            }
        }
        .domList()
        .domActionBar {
            Button("Continue", action: next)
        }
    }

    private func next() {
        switch selected {
        case .online:
            provider = readingChoice.choice?.reader == .claude ? .claude : .mistral
            page = .key
        case .apple:
            readingChoice.choose(.apple)
            done()
        case .mac:
            readingChoice.choose(macReader)
            done()
        }
    }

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
            page = .local
        }
        .id(provider)
    }

    /// After Save Key: letters the folder check keeps off the online AI are read by Apple's AI here, or wait for the Mac.
    private var local: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SheetHeader(eyebrow: appName, title: Text("Health and Me papers stay on your devices"))
                Text(readingChoice.apple == .ready
                    ? "Health and Me papers are read by Apple's AI on this iPhone."
                    : "Health and Me papers wait for your Mac.")
                    .foregroundStyle(DomTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 24)
            .frame(maxWidth: 560, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .domActionBar {
            Button("Continue", action: done)
        }
    }
}
#endif
