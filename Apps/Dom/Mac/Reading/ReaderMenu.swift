#if os(macOS)
import DomCore
import DomSorting
import SwiftUI

/// The menu bar menu, shown whenever Dom runs: what reading on this Mac is doing, and its controls.
struct ReaderMenu: View {
    @Bindable var reader: ReaderModel
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        if Flavor.current.isTest {
            Text("TEST: \(Flavor.current.appName)")
        }
        Text(reader.stateWords)

        if reader.isReadingOn {
            if let name = reader.readerName {
                Text("Reads with \(name)")
            }
            if let fallback = reader.fallbackWords {
                Text(fallback)
            }
            if !reader.needsLook.isEmpty {
                Menu("Needs a look (\(reader.needsLook.count))") {
                    ForEach(reader.needsLook) { item in
                        Button("\(item.url.lastPathComponent): \(item.cause.words)") {
                            reader.revealInFinder(item.url)
                        }
                        .accessibilityHint("Shows the file in Finder")
                    }
                }
            }
            if reader.source == .ollama {
                Picker("Model", selection: $reader.model) {
                    Text("None chosen").tag(String?.none)
                    ForEach(modelChoices, id: \.self) { name in
                        Text(name).tag(String?.some(name))
                    }
                }
            }
            Button(reader.isPaused ? "Resume Reading" : "Pause Reading") { reader.togglePause() }
            Button("Stop Reading on This Mac") { reader.stopReading() }
        } else {
            switch reader.verdict {
            case .otherMac:
                Button("Read Here Instead") { reader.readHere() }
            case .thisMac, .noneNamed:
                Button("Read New Letters on This Mac") { reader.readHere() }
            case .oldSorter:
                EmptyView()
            }
        }

        Divider()
        Button("Open \(Flavor.current.appName)") {
            NSApp.activate()
            openWindow(id: DomApp.mainWindowID)
        }
        Button("Settings…") {
            NSApp.activate()
            openSettings()
        }
        .keyboardShortcut(",")
        Divider()
        Button("Quit \(Flavor.current.appName)") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }

    private var modelChoices: [String] {
        guard let chosen = reader.model, !reader.installedModels.contains(chosen) else { return reader.installedModels }
        return [chosen] + reader.installedModels
    }
}

extension ReaderModel {
    /// The one line at the top of the menu.
    var stateWords: String {
        guard isReadingOn else {
            switch verdict {
            case .otherMac(let name) where lostTo != nil: return "\(name) reads your letters now."
            case .otherMac(let name): return "Your \(name) reads your letters. Only one Mac reads at a time."
            case .oldSorter: return Self.oldSorterWords
            case .thisMac, .noneNamed: return "Reading is off on this Mac."
            }
        }
        return activity.words
    }

    /// The AI that reads new letters here now, by its plain name.
    var readerName: String? {
        guard let model = readingModel else { return nil }
        return switch ReaderKind(model: model) {
        case .builtIn: [BuiltInModel.gemma4, .qwen3].first { $0.id == model }?.displayName ?? model
        case .apple: "Apple's AI"
        case .mistral: "Mistral"
        case .claude: "Claude"
        case .ollama: model
        }
    }

    /// Why Qwen3 4B reads although Gemma 4 is on this Mac.
    var fallbackWords: String? {
        guard gemmaFailed, readingBuiltIn == .qwen3 else { return nil }
        return "Gemma 4 couldn't read on this Mac, so Qwen3 4B reads. \(Flavor.current.appName) tries Gemma 4 again next time it opens."
    }

    nonisolated static var oldSorterWords: String {
        let oldName = Flavor.current.isTest ? "Dom Sorter Test" : "Dom Sorter"
        return "\(oldName) is still reading. Quit it and remove it; \(Flavor.current.appName) reads now."
    }

    var symbol: String {
        guard isReadingOn else { return "tray" }
        return switch activity {
        case .allSorted, .paused: "tray.and.arrow.down"
        case .reading: "tray.and.arrow.down.fill"
        case .waitingForOllama, .waitingForAI, .chooseModel, .modelNotInstalled, .cloudModel, .needsKey, .noLocalReader, .waitingForLocalReader,
             .otherReader, .oldSorterReading, .cannotOpenFolder:
            "exclamationmark.triangle"
        }
    }
}

extension SorterActivity {
    var words: String {
        switch self {
        case .allSorted: "All sorted"
        case let .reading(current, total): "Reading \(current) of \(total)…"
        case .waitingForOllama: "Waiting for Ollama. Open Ollama to continue."
        case .waitingForAI(.keyLocked): "Unlock your Mac to continue."
        case .waitingForAI(.unreachable): "Can't reach the AI. \(Flavor.current.appName) tries again in a moment."
        case .waitingForAI(.appleNotReady): "Apple's AI isn't ready yet. \(Flavor.current.appName) tries again in a moment."
        case .chooseModel: "Get a model in Settings › Reading."
        case let .modelNotInstalled(name): "The model \(name) isn't installed on this Mac."
        case .cloudModel: "This model runs on ollama.com, not on this Mac. Choose a model that runs here."
        case .needsKey: "The chosen AI needs your key. Add it in Settings › Reading."
        case .noLocalReader: "Nothing on this Mac can read now. Set it up in Settings › Reading."
        case let .waitingForLocalReader(letters): letters == 1
            ? "1 letter stays off the online AI and waits for an AI on this Mac. Set one up in Settings › Reading."
            : "\(letters) letters stay off the online AI and wait for an AI on this Mac. Set one up in Settings › Reading."
        case let .otherReader(name): "\(name) reads your letters now."
        case .oldSorterReading: ReaderModel.oldSorterWords
        case .paused: "Paused"
        case .cannotOpenFolder: "Can't open the \(Flavor.current.folderName) folder."
        }
    }
}

extension NeedsLookCause {
    var words: String {
        switch self {
        case .details(.unsupported): "Dom can't read this kind of file"
        case .details(.unreadable): "Can't be opened"
        case .details(.locked): "Locked with a password"
        case .details(.modelAnswer): "The model's answer didn't check out"
        case .details(.modelTimeout): "The model took too long"
        case .duplicate: "Already in the Dom folder"
        }
    }
}
#endif
