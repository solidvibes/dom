import Foundation

/// The owner's tap on File for a letter the Mac hasn't read yet: `.dom/file-to/<id>.json`. Written and cancelled
/// only by the apps; the reader reads it and records what it did in the letter's details (`fileRequestDone`).
public struct FileRequest: Equatable, Sendable {
    /// A path such as `Apartment/Insurance`.
    public var folder: String
    /// Only for a number: the card and its section.
    public var card: CardID?
    public var slot: String?
    /// Only for a rule: its id.
    public var rule: String?
    /// When the owner tapped, to the second. A later tap is a new request.
    public var asked: Date
    /// The owner took it back with Undo.
    public var cancelled: Bool

    public init(folder: String, card: CardID? = nil, slot: String? = nil, rule: String? = nil, asked: Date, cancelled: Bool = false) {
        self.folder = folder
        self.card = card
        self.slot = slot
        self.rule = rule
        self.asked = Date(timeIntervalSince1970: asked.timeIntervalSince1970.rounded(.down))
        self.cancelled = cancelled
    }

    init?(fields: DetailsStore.Fields) {
        guard case .string(let folder)? = fields["folder"], case .string(let asked)? = fields["asked"],
              let date = try? Date(asked, strategy: .iso8601)
        else { return nil }
        func text(_ key: String) -> String? {
            if case .string(let value)? = fields[key] { value } else { nil }
        }
        var cancelled = false
        if case .bool(let value)? = fields["cancelled"] { cancelled = value }
        self.init(
            folder: folder, card: text("card").flatMap { CardID(hex: $0) }, slot: text("slot"), rule: text("rule"),
            asked: date, cancelled: cancelled
        )
    }

    var fields: DetailsStore.Fields {
        var fields: DetailsStore.Fields = ["folder": .string(folder), "asked": .string(asked.formatted(.iso8601))]
        fields["card"] = card.map { .string($0.hex) }
        fields["slot"] = slot.map { .string($0) }
        fields["rule"] = rule.map { .string($0) }
        fields["cancelled"] = cancelled ? .bool(true) : nil
        return fields
    }
}

/// Reads and writes `.dom/file-to/<id>.json`. Writes are atomic and keep keys Dom doesn't know. Never deletes.
public struct FileRequestStore: Sendable {
    public let folder: DomFolder

    public init(folder: DomFolder) {
        self.folder = folder
    }

    /// `nil` when there is none or the file doesn't read.
    public func read(_ id: DocumentID) -> FileRequest? {
        existing(id).flatMap { FileRequest(fields: $0) }
    }

    /// What the reader finds for a letter.
    public enum Found: Equatable, Sendable {
        case request(FileRequest)
        /// Only iCloud's placeholder is here; the download has started.
        case downloading
        case none
    }

    /// For the reader: a request still on its way from iCloud starts downloading and is never taken for none.
    public func find(_ id: DocumentID) -> Found {
        let url = folder.fileRequestURL(for: id)
        let fileManager = FileManager.default
        if fileManager.fileExists(atPath: url.path(percentEncoded: false)) { return read(id).map(Found.request) ?? .none }
        guard fileManager.fileExists(atPath: CloudPlaceholder.placeholderURL(for: url).path(percentEncoded: false)) else { return .none }
        try? fileManager.startDownloadingUbiquitousItem(at: url)
        return .downloading
    }

    /// Writes the request, replacing an earlier one of this letter; a new request is not cancelled.
    public func write(_ request: FileRequest, for id: DocumentID) throws {
        var fields = existing(id) ?? [:]
        for key in ["card", "slot", "rule", "cancelled"] { fields[key] = nil }
        fields.merge(request.fields) { _, new in new }
        try save(fields, for: id)
    }

    /// Marks the request cancelled. Returns whether there was one to cancel.
    @discardableResult
    public func cancel(_ id: DocumentID) throws -> Bool {
        guard var fields = existing(id), FileRequest(fields: fields) != nil else { return false }
        fields["cancelled"] = .bool(true)
        try save(fields, for: id)
        return true
    }

    private func existing(_ id: DocumentID) -> DetailsStore.Fields? {
        let url = folder.fileRequestURL(for: id)
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)), let data = try? Coordinated.read(url) else { return nil }
        return try? JSONDecoder().decode(DetailsStore.Fields.self, from: data)
    }

    private func save(_ fields: DetailsStore.Fields, for id: DocumentID) throws {
        try FileManager.default.createDirectory(at: folder.fileRequestsFolder, withIntermediateDirectories: true)
        try Coordinated.replace(folder.fileRequestURL(for: id), with: try DetailsStore.encode(fields))
    }
}
