import Foundation

/// Where a letter's read again stands, from its details and Dom Sorter's heartbeat. `nil` when there is nothing to say.
public enum ReadAgainStatus: Equatable, Sendable {
    /// In line; `ahead` is how many letters Dom Sorter reads first, when it has said.
    case waiting(ahead: Int?)
    case reading
    /// Dom Sorter hasn't been seen for 30 minutes (`since` its last sign of life), or never (`nil`).
    case sorterAway(since: Date?)
    case failed(ReadAgainFailure)
    case done

    /// How long "Read again just now" shows after it worked.
    public static let doneFor: TimeInterval = 5 * 60

    public init?(_ details: DocumentDetails, heartbeat: ReaderHeartbeat?, now: Date) {
        if details.readAgain != nil {
            switch ReaderStatus(heartbeat, now: now) {
            case .neverSeen: self = .sorterAway(since: nil)
            case .off(let since): self = .sorterAway(since: since)
            case .on:
                self = heartbeat?.reading == details.id ? .reading : .waiting(ahead: heartbeat?.queue?.firstIndex(of: details.id))
            }
        } else if let failure = details.readAgainFailed {
            self = .failed(failure)
        } else if let rereadAt = details.rereadAt, (0..<Self.doneFor).contains(now.timeIntervalSince(rereadAt)) {
            self = .done
        } else {
            return nil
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
            let time = since.formatted(date: calendar.isDate(since, inSameDayAs: now) ? .omitted : .abbreviated, time: .shortened)
            return "\(appName) on your Mac hasn't been seen since \(time). Open it there to finish this."
        case .sorterAway(nil):
            return "\(appName) on your Mac hasn't been seen yet. Open it there to finish this."
        case .failed(let failure):
            return "Couldn't read it again. \(Self.reason(failure))"
        case .done:
            return "Read again just now"
        }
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
