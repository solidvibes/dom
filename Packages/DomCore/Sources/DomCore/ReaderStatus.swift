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
    /// What the reader was doing when it last wrote; `nil` from a reader that doesn't write it, or a kind Dom doesn't know.
    public var state: ReaderState?

    public init(hostName: String, heartbeat: Date, lastReadAt: Date?) {
        self.hostName = hostName
        self.heartbeat = heartbeat
        self.lastReadAt = lastReadAt
    }

    private enum CodingKeys: String, CodingKey {
        case hostName, heartbeat, lastReadAt, unreadable, reading, queue, syncing, model, readerID, readerName, cardsSince, state
    }

    /// `state` is decoded on its own: a kind Dom doesn't know yet reads as `nil` and every other field stays, so the
    /// file never reads as "no heartbeat" and lets another Mac take the role.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        hostName = try values.decode(String.self, forKey: .hostName)
        heartbeat = try values.decode(Date.self, forKey: .heartbeat)
        lastReadAt = try values.decodeIfPresent(Date.self, forKey: .lastReadAt)
        unreadable = try values.decodeIfPresent([String].self, forKey: .unreadable)
        reading = try values.decodeIfPresent(DocumentID.self, forKey: .reading)
        queue = try values.decodeIfPresent([DocumentID].self, forKey: .queue)
        syncing = try values.decodeIfPresent([DocumentID].self, forKey: .syncing)
        model = try values.decodeIfPresent(String.self, forKey: .model)
        readerID = try values.decodeIfPresent(String.self, forKey: .readerID)
        readerName = try values.decodeIfPresent(String.self, forKey: .readerName)
        cardsSince = try values.decodeIfPresent(Date.self, forKey: .cardsSince)
        state = try? values.decodeIfPresent(ReaderState.self, forKey: .state)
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

/// What the reader is doing, as written into `sorter.json`: enum values and counts only, never a name or an amount.
/// `{"kind": "reading", "current": 2, "total": 5}`, or `{"kind": "idle"}`.
public enum ReaderState: Codable, Equatable, Sendable {
    /// Nothing waits and the model answered.
    case idle
    case reading(current: Int, total: Int)
    case cannotReachModel
    case chooseModel
    case modelNotInstalled
    /// The chosen model runs online, so nothing is sent to it.
    case onlineModel
    /// The chosen online AI has no working key here (none, refused, or out of credit), so nothing is read.
    case needsKey
    case paused
    case off
    /// This Mac's own state only: a reader that can't open the folder can't write the file.
    case cannotOpenFolder

    private enum CodingKeys: String, CodingKey { case kind, current, total }

    private enum Kind: String, Codable {
        case idle, reading, cannotReachModel, chooseModel, modelNotInstalled, onlineModel, needsKey, paused, off, cannotOpenFolder
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        switch try values.decode(Kind.self, forKey: .kind) {
        case .idle: self = .idle
        case .reading: self = .reading(current: try values.decode(Int.self, forKey: .current), total: try values.decode(Int.self, forKey: .total))
        case .cannotReachModel: self = .cannotReachModel
        case .chooseModel: self = .chooseModel
        case .modelNotInstalled: self = .modelNotInstalled
        case .onlineModel: self = .onlineModel
        case .needsKey: self = .needsKey
        case .paused: self = .paused
        case .off: self = .off
        case .cannotOpenFolder: self = .cannotOpenFolder
        }
    }

    public func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .idle: try values.encode(Kind.idle, forKey: .kind)
        case .reading(let current, let total):
            try values.encode(Kind.reading, forKey: .kind)
            try values.encode(current, forKey: .current)
            try values.encode(total, forKey: .total)
        case .cannotReachModel: try values.encode(Kind.cannotReachModel, forKey: .kind)
        case .chooseModel: try values.encode(Kind.chooseModel, forKey: .kind)
        case .modelNotInstalled: try values.encode(Kind.modelNotInstalled, forKey: .kind)
        case .onlineModel: try values.encode(Kind.onlineModel, forKey: .kind)
        case .needsKey: try values.encode(Kind.needsKey, forKey: .kind)
        case .paused: try values.encode(Kind.paused, forKey: .kind)
        case .off: try values.encode(Kind.off, forKey: .kind)
        case .cannotOpenFolder: try values.encode(Kind.cannotOpenFolder, forKey: .kind)
        }
    }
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
