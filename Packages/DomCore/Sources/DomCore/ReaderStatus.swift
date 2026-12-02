import Foundation

/// `.dom/sorter.json`, written by the reader (Dom on the Mac, or Dom Sorter) when what it is doing changes and every 10 minutes while it runs.
public struct ReaderHeartbeat: Codable, Equatable, Sendable {
    public var hostName: String
    /// When Dom Sorter was last seen.
    public var heartbeat: Date
    public var lastReadAt: Date?
    /// Inbox file names whose details Dom Sorter couldn't read; it leaves those letters alone.
    public var unreadable: [String]?
    /// The letter it is reading right now.
    public var reading: DocumentID?
    /// Letters waiting to be read, in order: new ones in Inbox, then read-again requests. The one being read is first.
    public var queue: [DocumentID]?
    /// Letters left alone until iCloud brings a newer version of their details from another device.
    public var syncing: [DocumentID]?
    /// The AI model Dom Sorter reads with; `nil` from a Dom Sorter that doesn't write it yet.
    public var model: String?
    /// The one install that reads this folder: a random ID made once per install. `nil` from Dom Sorter.
    public var readerID: String?
    /// That reader's Mac name, only for display.
    public var readerName: String?
    /// Written once by the reader that first fills cards: letters brought in from then on are read for cards once
    /// filed; older ones only through Read folder again.
    public var cardsSince: Date?

    public init(hostName: String, heartbeat: Date, lastReadAt: Date?) {
        self.hostName = hostName
        self.heartbeat = heartbeat
        self.lastReadAt = lastReadAt
    }

    /// Posted by Dom on the Mac after asking for a read again, so Dom Sorter starts a pass at once.
    public static let sortSoon = Notification.Name("app.dom.sortSoon")

    /// `nil` when there is none yet, it is still downloading, or it can't be read.
    public static func read(in folder: DomFolder) -> ReaderHeartbeat? {
        let url = folder.readerStatusURL
        let placeholder = url.deletingLastPathComponent().appending(path: ".\(url.lastPathComponent).icloud")
        if FileManager.default.fileExists(atPath: placeholder.path(percentEncoded: false)) {
            try? FileManager.default.startDownloadingUbiquitousItem(at: url)
        }
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)),
              let data = try? Coordinated.read(url)
        else { return nil }
        return try? decoder.decode(ReaderHeartbeat.self, from: data)
    }

    public func write(in folder: DomFolder) throws {
        try FileManager.default.createDirectory(at: folder.dataFolder, withIntermediateDirectories: true)
        let data = try Self.encoder.encode(self)
        try Coordinated.write(folder.readerStatusURL) { try data.write(to: $0, options: .atomic) }
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}

/// What the apps show: "Reader: on · last read 21:16" or "Reader: off since 08:02".
public enum ReaderStatus: Equatable, Sendable {
    case on(lastReadAt: Date?)
    case off(since: Date)
    /// Dom Sorter has never written a heartbeat into this folder.
    case neverSeen

    public static let offAfter: TimeInterval = 30 * 60

    public init(_ heartbeat: ReaderHeartbeat?, now: Date) {
        guard let heartbeat else {
            self = .neverSeen
            return
        }
        self = now.timeIntervalSince(heartbeat.heartbeat) > Self.offAfter
            ? .off(since: heartbeat.heartbeat)
            : .on(lastReadAt: heartbeat.lastReadAt)
    }

    public var isOn: Bool {
        if case .on = self { return true }
        return false
    }
}
