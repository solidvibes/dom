import DomCore
import DomSorting

extension SorterActivity {
    var words: String {
        switch self {
        case .allSorted: "All sorted"
        case let .reading(current, total): "Reading \(current) of \(total)…"
        case .waitingForOllama: "Waiting for Ollama. Open Ollama to continue."
        case .waitingForAI(.keyLocked): "Unlock your Mac to continue."
        case .waitingForAI(.unreachable): "Can't reach the AI. Dom Sorter tries again in a moment."
        case .waitingForAI(.appleNotReady): "Apple's AI isn't ready yet. Dom Sorter tries again in a moment."
        case .chooseModel: "Choose a model in Settings."
        case let .modelNotInstalled(name): "The model \(name) isn't installed on this Mac."
        case .cloudModel: "This model runs on ollama.com, not on this Mac. Choose a model that runs here."
        case .needsKey: "The chosen AI needs your key. Add it in Settings."
        case .noLocalReader: "Nothing on this Mac can read now. Set it up in Settings."
        case let .waitingForLocalReader(letters): letters == 1
            ? "1 letter stays off the online AI and waits for an AI on this Mac."
            : "\(letters) letters stay off the online AI and wait for an AI on this Mac."
        case let .otherReader(name): "\(name) reads your letters now."
        case .oldSorterReading: "Another app reads your letters now."
        case .paused: "Paused"
        case .cannotOpenFolder: "Can't open the Dom folder."
        }
    }

    var symbol: String {
        switch self {
        case .allSorted, .paused: "tray.and.arrow.down"
        case .reading: "tray.and.arrow.down.fill"
        case .waitingForOllama, .waitingForAI, .chooseModel, .modelNotInstalled, .cloudModel, .needsKey, .noLocalReader, .waitingForLocalReader, .otherReader, .oldSorterReading, .cannotOpenFolder: "exclamationmark.triangle"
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
