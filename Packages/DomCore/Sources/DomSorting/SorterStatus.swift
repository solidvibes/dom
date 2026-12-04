import DomCore
import Foundation

public struct SorterSettings: Equatable, Sendable {
    public var folder: URL
    /// Chosen from the models installed in Ollama; there is no default.
    public var model: String?
    public var answerTimeout: TimeInterval

    public init(folder: URL = DomFolder.defaultRoot, model: String? = nil, answerTimeout: TimeInterval = 300) {
        self.folder = folder
        self.model = model
        self.answerTimeout = answerTimeout
    }
}

public enum SorterActivity: Equatable, Sendable {
    case allSorted
    case reading(current: Int, total: Int)
    case waitingForOllama
    case chooseModel
    case modelNotInstalled(String)
    /// The chosen model runs on ollama.com, not on this Mac; nothing is sent to it.
    case cloudModel(String)
    /// Another Mac is the named reader; this one reads nothing.
    case otherReader(name: String)
    /// Dom Sorter still reads this folder; this Mac reads nothing until it is quit.
    case oldSorterReading
    case paused
    case cannotOpenFolder
}

/// Why reading stopped: Pause Reading, or Stop Reading on This Mac. Both publish `SorterActivity.paused`.
public enum PauseReason: Equatable, Sendable {
    case paused
    case off
}

extension SorterActivity {
    /// What the reader writes into `sorter.json`. `nil` when this Mac isn't the reader (it writes nothing).
    public func readerState(pauseReason: PauseReason) -> ReaderState? {
        switch self {
        case .allSorted: .idle
        case .reading(let current, let total): .reading(current: current, total: total)
        case .waitingForOllama: .cannotReachModel
        case .chooseModel: .chooseModel
        case .modelNotInstalled: .modelNotInstalled
        case .cloudModel: .onlineModel
        case .paused: pauseReason == .off ? .off : .paused
        case .cannotOpenFolder: .cannotOpenFolder
        case .otherReader, .oldSorterReading: nil
        }
    }
}

public enum NeedsLookCause: Equatable, Sendable {
    case details(NeedsLookReason)
    /// The same document is already somewhere in the Dom folder. Kept in memory only.
    case duplicate
}

public struct NeedsLookItem: Equatable, Sendable, Identifiable {
    public var url: URL
    public var cause: NeedsLookCause

    public var id: URL { url }
}

public struct SorterStatus: Equatable, Sendable {
    public var activity: SorterActivity
    public var needsLook: [NeedsLookItem]
    public var access: ToDoAccess
    /// The last to-do write found no account on this Mac that takes reminders (or events).
    public var noReminderAccount = false
    public var noCalendarAccount = false
}

struct SorterBlocked: Error {
    let activity: SorterActivity
}
