import DomCore
import Foundation

/// Writes `.dom/sorter.json`, so the apps can tell whether the reader is on and what it is doing.
/// Written only when something the apps show changed, and every 10 minutes as a sign of life, so iCloud isn't churned.
struct SorterHeartbeat {
    static let signOfLife: TimeInterval = 10 * 60

    let hostName: String
    /// Dom on the Mac names itself as the reader; Dom Sorter names nobody.
    let reader: ReaderIdentity?
    private var written: ReaderHeartbeat?
    private var lastReadAt: Date?
    private var loaded = false

    init(hostName: String, reader: ReaderIdentity? = nil) {
        self.hostName = hostName
        self.reader = reader
    }

    /// The last read survives a restart: it is taken from the file the first time. Returns whether it wrote.
    @discardableResult
    mutating func beat(
        in folder: DomFolder, now: Date, read: Bool = false, queue: [DocumentID] = [], reading: DocumentID? = nil,
        unreadable: [String] = [], syncing: [DocumentID] = [], model: String? = nil
    ) throws -> Bool {
        if !loaded {
            lastReadAt = ReaderHeartbeat.read(in: folder)?.lastReadAt
            loaded = true
        }
        if read { lastReadAt = now }
        var next = ReaderHeartbeat(hostName: hostName, heartbeat: now, lastReadAt: lastReadAt)
        next.queue = queue.isEmpty ? nil : queue
        next.reading = reading
        next.unreadable = unreadable.isEmpty ? nil : unreadable.sorted()
        next.syncing = syncing.isEmpty ? nil : syncing.sorted { $0.hex < $1.hex }
        next.model = model?.isEmpty == false ? model : nil
        next.readerID = reader?.id
        next.readerName = reader?.name
        if let written, now.timeIntervalSince(written.heartbeat) < Self.signOfLife {
            var same = next
            same.heartbeat = written.heartbeat
            if same == written { return false }
        }
        try next.write(in: folder)
        written = next
        return true
    }

    static var currentHostName: String {
        #if os(macOS)
        Host.current().localizedName ?? ProcessInfo.processInfo.hostName
        #else
        ProcessInfo.processInfo.hostName
        #endif
    }
}
