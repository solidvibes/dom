import DomCore
import Foundation

/// One install of Dom on a Mac: a random ID made once, and the Mac's name for display.
public struct ReaderIdentity: Equatable, Sendable {
    public let id: String
    public let name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }

    public static var macName: String { SorterHeartbeat.currentHostName }
}

/// What a Sorter reads.
public enum SorterScope: Equatable, Sendable {
    /// Dom Sorter: every letter, no reader named, no claims.
    case everyLetter
    /// Dom on the Mac: the whole pass, only while this install is the named reader.
    case namedReader(ReaderIdentity)
    /// Dom on the iPhone: only the first read of new Inbox letters it claimed (fresh, unreleased), then unclaimed ones
    /// while no Mac reader is on. No `sorter.json`, no upkeep, tidy guesses, cards, Read again or tags: the Mac's.
    case claimed(installID: String)
    /// "Sort this folder" on the iPhone or the Mac: only `sortRun()`, which reads these filed letters again in this
    /// process (the gate per letter, this device's readers). No passes, `sorter.json`, claims, upkeep or cards.
    case sortRun(ids: [DocumentID])
}

/// Who may read this Dom folder, from `sorter.json`.
public enum ReaderVerdict: Equatable, Sendable {
    /// This install is the named reader.
    case thisMac
    /// Nobody is named: this install may take the role.
    case noneNamed
    /// Another install is named; only "Read here instead" moves the role.
    case otherMac(name: String)
    /// Dom Sorter is running on this Mac, or its heartbeat (with no reader named) is fresh.
    case oldSorter
}

/// One named reader per Dom folder. Only a tap moves the role; there is no time-based takeover.
public enum ReaderRole {
    /// An old Dom Sorter heartbeat counts as an active reader this long.
    public static let oldSorterFresh: TimeInterval = 30 * 60

    public static func verdict(
        _ heartbeat: ReaderHeartbeat?, me: ReaderIdentity, oldSorterRunning: Bool, now: Date
    ) -> ReaderVerdict {
        if oldSorterRunning { return .oldSorter }
        guard let heartbeat else { return .noneNamed }
        if let id = heartbeat.readerID {
            return id == me.id ? .thisMac : .otherMac(name: heartbeat.readerName ?? heartbeat.hostName)
        }
        return now.timeIntervalSince(heartbeat.heartbeat) <= oldSorterFresh ? .oldSorter : .noneNamed
    }

    /// Dom Sorter still reads this folder: the role can't be taken until it is quit.
    public struct OldSorterReading: Error {}

    /// "Read new letters on this Mac" or "Read here instead": names this install as the reader. When two Macs tap at once,
    /// the last write wins and the other stops at its next pass. The last read and `cardsSince` are kept. Refused while Dom Sorter reads,
    /// since it names nobody and wouldn't stop.
    public static func claim(in folder: DomFolder, by me: ReaderIdentity, oldSorterRunning: Bool, now: Date) throws {
        let current = ReaderHeartbeat.read(in: folder)
        if verdict(current, me: me, oldSorterRunning: oldSorterRunning, now: now) == .oldSorter { throw OldSorterReading() }
        var next = ReaderHeartbeat(hostName: me.name, heartbeat: now, lastReadAt: current?.lastReadAt)
        next.readerID = me.id
        next.readerName = me.name
        next.cardsSince = current?.cardsSince
        try next.write(in: folder)
    }

    /// Dom Sorter's bundle ID ends in `.sorter` (`.sorter.test` for the test app) after whatever prefix it was built with.
    public static func isOldSorter(bundleID: String?, test: Bool) -> Bool {
        bundleID?.hasSuffix(test ? ".sorter.test" : ".sorter") == true
    }
}
