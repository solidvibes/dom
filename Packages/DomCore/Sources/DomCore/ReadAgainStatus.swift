import Foundation

/// Where a letter's read again, or a first read that is taking too long, stands, from its details and the reader's
/// heartbeat. `nil` when there is nothing to say.
public enum ReadAgainStatus: Equatable, Sendable {
    /// Why a letter has waited longer than `patience` without being read.
    public enum Stall: Equatable, Sendable {
        /// The reader has it in line but isn't reading anything.
        case inLine
        /// The reader is on but doesn't have it in line.
        case notPickedUp
        /// The reader hasn't been seen for 30 minutes (`since` its last sign of life), or never (`nil`).
        case readerAway(since: Date?)
    }

    /// In line; `ahead` is how many letters Dom Sorter reads first, when it has said.
    case waiting(ahead: Int?)
    case reading
    /// Dom Sorter hasn't been seen for 30 minutes (`since` its last sign of life), or never (`nil`).
    case sorterAway(since: Date?)
    /// Waited `patience` and still not read: Read again is offered again. `firstRead` when it was never read.
    case stalled(Stall, firstRead: Bool)
    case failed(ReadAgainFailure)
    case done

    /// How long "Read again just now" shows after it worked.
    public static let doneFor: TimeInterval = 5 * 60
    /// How long a first read or a read-again request waits before the letter says why and offers Read again again;
    /// also how long the reader waits for a file to be found or downloaded.
    public static let patience: TimeInterval = 15 * 60

    public init?(_ details: DocumentDetails, heartbeat: ReaderHeartbeat?, now: Date) {
        let firstRead = details.state == .reading
        if details.readAgain == nil {
            if let failure = details.readAgainFailed {
                self = .failed(failure)
                return
            }
            guard firstRead else {
                guard let rereadAt = details.rereadAt, (0..<Self.doneFor).contains(now.timeIntervalSince(rereadAt)) else { return nil }
                self = .done
                return
            }
        }
        let reader = ReaderStatus(heartbeat, now: now)
        let isOn = if case .on = reader { true } else { false }
        let isReadingIt = isOn && heartbeat?.reading == details.id
        // In line behind another letter being read is no stall: the reader is busy.
        let isBusy = isOn && heartbeat?.reading != nil && heartbeat?.queue?.contains(details.id) == true
        let waited = now.timeIntervalSince(details.readAgain ?? details.addedAt) >= Self.patience
        if waited, !isReadingIt, !isBusy {
            let stall: Stall = switch reader {
            case .neverSeen: .readerAway(since: nil)
            case .off(let since): .readerAway(since: since)
            case .on: heartbeat?.queue?.contains(details.id) == true ? .inLine : .notPickedUp
            }
            self = .stalled(stall, firstRead: firstRead)
            return
        }
        guard details.readAgain != nil else { return nil }
        switch reader {
        case .neverSeen: self = .sorterAway(since: nil)
        case .off(let since): self = .sorterAway(since: since)
        case .on: self = isReadingIt ? .reading : .waiting(ahead: heartbeat?.queue?.firstIndex(of: details.id))
        }
    }

    /// Read again is offered unless the letter is being read for the first time or a request waits; after `patience`
    /// of either, or a failed request, it is offered again.
    public static func canAsk(_ details: DocumentDetails, heartbeat: ReaderHeartbeat?, now: Date) -> Bool {
        switch ReadAgainStatus(details, heartbeat: heartbeat, now: now) {
        case .stalled, .failed: true
        case .waiting, .reading, .sorterAway: false
        case .done, nil: details.state != .reading
        }
    }

    /// The words on the letter. `appName` is "Dom" (or the test app's name).
    public func text(appName: String, now: Date, calendar: Calendar = .current) -> String {
        switch self {
        case .waiting(let ahead):
            let line = "In line to be read again. \(appName) on your Mac checks about once a minute."
            guard let ahead, ahead > 0 else { return line }
            return "\(line) \(ahead) \(ahead == 1 ? "letter" : "letters") ahead."
        case .reading:
            return "Being read again now…"
        case .sorterAway(let since?):
            return "\(appName) on your Mac hasn't been seen since \(Self.time(since, now: now, calendar: calendar)). Open it there to finish this."
        case .sorterAway(nil):
            return "\(appName) on your Mac hasn't been seen yet. Open it there to finish this."
        case .stalled(let stall, let firstRead):
            let start = firstRead ? "Not read yet" : "Not read again yet"
            switch stall {
            case .inLine:
                return "\(start): it has been in line on your Mac for over 15 minutes."
            case .notPickedUp:
                return "\(start): \(appName) on your Mac hasn't picked it up in 15 minutes."
            case .readerAway(let since?):
                return "\(start): \(appName) on your Mac hasn't been seen since \(Self.time(since, now: now, calendar: calendar))."
            case .readerAway(nil):
                return "\(start): \(appName) on your Mac hasn't been seen yet."
            }
        case .failed(let failure):
            return "Couldn't read it again. \(Self.reason(failure))"
        case .done:
            return "Read again just now"
        }
    }

    private static func time(_ date: Date, now: Date, calendar: Calendar) -> String {
        date.formatted(date: calendar.isDate(date, inSameDayAs: now) ? .omitted : .abbreviated, time: .shortened)
    }

    static func reason(_ failure: ReadAgainFailure) -> String {
        switch failure {
        case .noText: "Dom found no text in it."
        case .noAnswer: "The AI on your Mac gave no usable answer."
        case .tooSlow: "The AI on your Mac took too long."
        case .notFound: "The file wasn't found on your Mac."
        case .notDownloaded: "The file didn't finish downloading to your Mac."
        }
    }
}
