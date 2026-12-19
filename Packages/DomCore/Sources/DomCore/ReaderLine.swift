import Foundation

/// The quiet line at the top of Inbox: what the reader is doing, or why letters wait. Kinds and values only; the
/// words are the app's. `nil` when idle and fine, or when nothing waits and nothing is reading.
public struct ReaderLine: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case reading
        case cannotReachModel
        case chooseModel
        case modelNotInstalled
        case onlineModel
        case needsKey
        /// This Mac's own state only.
        case cannotOpenFolder
        case paused
        case off
        /// The file is over 30 minutes old.
        case quiet
        case neverSeen
        /// This iPhone reads a letter now (an online AI or Apple's AI).
        case readingOnThisIPhone
        /// This iPhone's chosen online AI has no working key here.
        case phoneNeedsKey
        /// This iPhone can't reach the chosen AI now (offline, busy, Apple's AI not ready); it tries again.
        case phoneCannotReachAI
    }

    public let kind: Kind
    /// For `reading`.
    public let current: Int?
    public let total: Int?
    /// For `quiet`: when the reader was last seen.
    public let since: Date?
    /// The reading Mac's name, else the name it wrote.
    public let readerName: String?
    /// The reader is this Mac, so the words say "this Mac".
    public let isThisMac: Bool

    /// The iPhone's own reading, which wins over the Mac's file while it reads or is stuck.
    public static func phone(_ kind: Kind) -> ReaderLine {
        ReaderLine(kind: kind, current: nil, total: nil, since: nil, readerName: nil, isThisMac: false)
    }

    /// `live` is this Mac's own state when it is the named reader, else `nil`; it wins over the file. `waiting` is the
    /// letters being read in Inbox plus read-again requests. A stuck line shows only while letters wait.
    public static func make(
        heartbeat: ReaderHeartbeat?, live: ReaderState?, waiting: Int, isReader: Bool, now: Date
    ) -> ReaderLine? {
        let name = heartbeat.map { $0.readerName ?? $0.hostName }
        func line(_ kind: Kind, current: Int? = nil, total: Int? = nil, since: Date? = nil) -> ReaderLine {
            ReaderLine(kind: kind, current: current, total: total, since: since, readerName: name, isThisMac: isReader)
        }
        let gone = heartbeat.map { now.timeIntervalSince($0.heartbeat) > ReaderStatus.offAfter }
        let state: ReaderState?
        if let live {
            state = live
        } else if let heartbeat, gone == false || heartbeat.state == .paused || heartbeat.state == .off {
            state = heartbeat.state
        } else if let heartbeat {
            return waiting > 0 ? line(.quiet, since: heartbeat.heartbeat) : nil
        } else {
            return waiting > 0 ? line(.neverSeen) : nil
        }
        switch state {
        case .reading(let current, let total): return line(.reading, current: current, total: total)
        case .idle, nil: return nil
        case .cannotOpenFolder: return live != nil && waiting > 0 ? line(.cannotOpenFolder) : nil
        case .cannotReachModel: return waiting > 0 ? line(.cannotReachModel) : nil
        case .chooseModel: return waiting > 0 ? line(.chooseModel) : nil
        case .modelNotInstalled: return waiting > 0 ? line(.modelNotInstalled) : nil
        case .onlineModel: return waiting > 0 ? line(.onlineModel) : nil
        case .needsKey: return waiting > 0 ? line(.needsKey) : nil
        case .paused: return waiting > 0 ? line(.paused) : nil
        case .off: return waiting > 0 ? line(.off) : nil
        }
    }
}

/// Settings › Reading on your Mac, "AI model answers": whether the reader's model answered when it last looked.
public enum ModelAnswers: Equatable, Sendable {
    case yes
    /// Why not: `cannotReachModel`, `chooseModel`, `modelNotInstalled`, `onlineModel` or `needsKey`.
    case no(ReaderState)
    case notKnown

    /// Known only from a fresh file in a state that checked the model; paused, off and old files say nothing.
    public static func make(heartbeat: ReaderHeartbeat?, now: Date) -> ModelAnswers {
        guard let heartbeat, ReaderStatus(heartbeat, now: now).isOn else { return .notKnown }
        switch heartbeat.state {
        case .idle, .reading: return .yes
        case .cannotReachModel?: return .no(.cannotReachModel)
        case .chooseModel?: return .no(.chooseModel)
        case .modelNotInstalled?: return .no(.modelNotInstalled)
        case .onlineModel?: return .no(.onlineModel)
        case .needsKey?: return .no(.needsKey)
        case .paused, .off, .cannotOpenFolder, nil: return .notKnown
        }
    }
}
