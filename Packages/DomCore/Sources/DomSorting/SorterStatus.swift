import DomCore
import Foundation

public struct SorterSettings: Equatable, Sendable {
    public var folder: URL
    /// The model this device reads with, as the apps show it. With no `choice`, the first read and Read again use it.
    public var model: String?
    public var answerTimeout: TimeInterval
    /// The household's choice (`reading.json`). Set: `ReadingPlan` picks the reader for each letter after the gate,
    /// and claims are checked. `nil`: no choice yet (Dom Sorter, or before it is written); reads with `model`.
    public var choice: ReadingChoice?
    /// The model for the steps that never go online (numbers, cards, tidy guesses, topic questions), asked of the
    /// Sorter's `localReader`. `nil`, or not ready: those steps skip this pass.
    public var localModel: String?
    /// Where this Sorter runs: written into `ReadWith.place` and its claims.
    public var place: ReadPlace

    public init(
        folder: URL = DomFolder.defaultRoot, model: String? = nil, answerTimeout: TimeInterval = 300,
        choice: ReadingChoice? = nil, localModel: String? = nil, place: ReadPlace = .mac
    ) {
        self.folder = folder
        self.model = model
        self.answerTimeout = answerTimeout
        self.choice = choice
        self.localModel = localModel
        self.place = place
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
    /// The chosen online AI has no working key here (none, refused, or out of credit); the queue waits.
    case needsKey
    /// The choice needs a reader this device doesn't have now (no local model, Apple's AI off, still downloading).
    case noLocalReader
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
        case .needsKey: .needsKey
        case .noLocalReader: .modelNotInstalled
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
