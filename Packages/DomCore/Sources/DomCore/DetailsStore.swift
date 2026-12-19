import Foundation

/// Reads and writes `.dom/<id>.json`. Writes are atomic and coordinated, keep fields Dom doesn't know,
/// and merge iCloud conflict versions field by field (newest wins).
public struct DetailsStore: Sendable {
    public typealias Fields = [String: JSONValue]

    /// A write that would make the current version newer than a conflict version not on this device yet, so the
    /// merge would later drop that version's changes. Nothing is written; try again once iCloud has brought it.
    public struct WaitingForICloud: Error {
        public let id: DocumentID

        public init(id: DocumentID) {
            self.id = id
        }
    }

    public let folder: DomFolder
    let conflicts: ConflictVersions

    public init(folder: DomFolder) {
        self.init(folder: folder, conflicts: .iCloud)
    }

    init(folder: DomFolder, conflicts: ConflictVersions) {
        self.folder = folder
        self.conflicts = conflicts
    }

    public func read(_ id: DocumentID) throws -> DocumentDetails? {
        let url = folder.detailsURL(for: id)
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return nil }
        _ = try resolveConflicts(at: url)
        return try Self.decode(try readFields(at: url))
    }

    public func write(_ details: DocumentDetails) throws {
        let url = folder.detailsURL(for: details.id)
        try FileManager.default.createDirectory(at: folder.dataFolder, withIntermediateDirectories: true)
        var existing = Fields()
        if FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) {
            guard try resolveConflicts(at: url) else { throw WaitingForICloud(id: details.id) }
            existing = try readFields(at: url)
            try Self.checkSchema(existing)
        }
        // Known fields that didn't decode (read as not set) are kept as they were, like fields Dom doesn't know.
        let unread = try Self.unreadKeys(existing)
        var fields = existing.filter { !DocumentDetails.knownKeys.contains($0.key) || unread.contains($0.key) }
        for (key, value) in try Self.fields(of: details) {
            // Keys Dom doesn't know inside a known object (e.g. a newer app's flag in `done`) are kept too.
            // Known keys left out of the new value were cleared (e.g. a paper copy's place) and stay cleared.
            if case .object(let new) = value, case .object(let old)? = existing[key] {
                let known = DocumentDetails.knownNestedKeys[key] ?? []
                fields[key] = .object(old.filter { !known.contains($0.key) }.merging(new) { _, new in new })
            } else {
                fields[key] = value
            }
        }
        try Coordinated.replace(url, with: try Self.encode(fields))
    }

    /// Removes Dom's own notes for a document that was never finished (a photo's PDF lost in a crash).
    /// Never used on a document.
    public func delete(_ id: DocumentID) throws {
        try Coordinated.delete(folder.detailsURL(for: id))
    }

    /// Every details file that decodes; others (a newer schema, a broken file) are skipped.
    public func all() throws -> [DocumentDetails] {
        guard FileManager.default.fileExists(atPath: folder.dataFolder.path(percentEncoded: false)) else { return [] }
        return try FileManager.default
            .contentsOfDirectory(at: folder.dataFolder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
            .filter { $0.pathExtension == "json" }
            .compactMap { url in
                guard let id = DocumentID(hex: url.deletingPathExtension().lastPathComponent) else { return nil }
                return try? read(id)
            }
    }

    public func find(inboxFileName fileName: String) throws -> DocumentDetails? {
        try all().first { $0.folder == DomFolder.inboxName && $0.fileName == fileName }
    }

    public func find(originalImageHash hash: DocumentID) throws -> [DocumentDetails] {
        try all().filter { $0.originalImage?.sha256 == hash }
    }

    public func writeText(_ text: String, for id: DocumentID) throws {
        try FileManager.default.createDirectory(at: folder.textFolder, withIntermediateDirectories: true)
        try Coordinated.replace(folder.textURL(for: id), with: Data(text.utf8))
    }

    /// A letter's saved text, as far as this device has it.
    public enum SavedText: Equatable, Sendable {
        case text(String)
        /// Only iCloud's placeholder is here; the download has started.
        case downloading
        case none
    }

    /// The saved text of a letter; for an iCloud placeholder, starts the download.
    public func savedText(for id: DocumentID) -> SavedText {
        let url = folder.textURL(for: id)
        let fileManager = FileManager.default
        if fileManager.fileExists(atPath: url.path(percentEncoded: false)) {
            return (try? Coordinated.read(url)).map { .text(String(decoding: $0, as: UTF8.self)) } ?? .none
        }
        guard fileManager.fileExists(atPath: CloudPlaceholder.placeholderURL(for: url).path(percentEncoded: false)) else { return .none }
        try? fileManager.startDownloadingUbiquitousItem(at: url)
        return .downloading
    }

    /// Writes the text only when neither the text file nor its iCloud placeholder is there, so a text another
    /// device wrote is never replaced. Returns whether it wrote.
    @discardableResult
    public func addText(_ text: String, for id: DocumentID) throws -> Bool {
        try addOnce(Data(text.utf8), at: folder.textURL(for: id))
    }

    /// A letter's second reading, as far as this device has it.
    public enum SavedSecondReading: Equatable, Sendable {
        case reading(SecondReading)
        /// Only iCloud's placeholder is here; the download has started.
        case downloading
        /// None, or one this version can't read.
        case none
    }

    /// The second reading of a letter; for an iCloud placeholder, starts the download.
    public func savedSecondText(for id: DocumentID) -> SavedSecondReading {
        let url = folder.secondTextURL(for: id)
        let fileManager = FileManager.default
        if fileManager.fileExists(atPath: url.path(percentEncoded: false)) {
            return (try? JSONDecoder().decode(SecondReading.self, from: Coordinated.read(url))).map { .reading($0) } ?? .none
        }
        guard fileManager.fileExists(atPath: CloudPlaceholder.placeholderURL(for: url).path(percentEncoded: false)) else { return .none }
        try? fileManager.startDownloadingUbiquitousItem(at: url)
        return .downloading
    }

    /// Writes the second reading only when neither its file nor its iCloud placeholder is there, never replacing one.
    /// Only the device that just wrote the letter's text calls it, from the same read. Returns whether it wrote.
    @discardableResult
    public func addSecondText(_ reading: SecondReading, for id: DocumentID) throws -> Bool {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try addOnce(try encoder.encode(reading), at: folder.secondTextURL(for: id))
    }

    private func addOnce(_ data: Data, at url: URL) throws -> Bool {
        let fileManager = FileManager.default
        guard !fileManager.fileExists(atPath: url.path(percentEncoded: false)),
              !fileManager.fileExists(atPath: CloudPlaceholder.placeholderURL(for: url).path(percentEncoded: false))
        else { return false }
        try fileManager.createDirectory(at: folder.textFolder, withIntermediateDirectories: true)
        do {
            try Coordinated.create(url, with: data)
        } catch CocoaError.fileWriteFileExists {
            return false
        }
        return true
    }

    /// Field by field: where versions differ, the one modified last wins; a field only one version has is kept.
    public static func merge(_ versions: [(fields: Fields, modified: Date)]) -> Fields {
        versions.sorted { $0.modified < $1.modified }
            .reduce(into: Fields()) { merged, version in merged.merge(version.fields) { _, newer in newer } }
    }

    /// Known keys in the file that read as not set because their value couldn't be decoded.
    static func unreadKeys(_ fields: Fields) throws -> Set<String> {
        guard !fields.isEmpty, let details = try? decode(fields) else { return [] }
        let read = try Self.fields(of: details)
        return Set(fields.keys.filter { DocumentDetails.knownKeys.contains($0) && read[$0] == nil })
    }

    static func fields(of details: DocumentDetails) throws -> Fields {
        try JSONDecoder().decode(Fields.self, from: try encoder.encode(details))
    }

    static func decode(_ fields: Fields) throws -> DocumentDetails {
        try checkSchema(fields)
        return try decoder.decode(DocumentDetails.self, from: try JSONEncoder().encode(fields))
    }

    /// A details file from a newer schema is left alone: never read as schema 1, never rewritten.
    static func checkSchema(_ fields: Fields) throws {
        if case .integer(let schema)? = fields["schema"], schema > DocumentDetails.currentSchema {
            throw DecodingError.dataCorrupted(.init(codingPath: [DocumentDetails.CodingKeys.schema], debugDescription: "Newer details schema"))
        }
    }

    static func encode(_ fields: Fields) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(fields)
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    private func readFields(at url: URL) throws -> Fields {
        try JSONDecoder().decode(Fields.self, from: try Coordinated.read(url))
    }

    /// Conflict versions are merged field by field (newest wins); see `ConflictVersions.mergeAndResolve`.
    private func resolveConflicts(at url: URL) throws -> Bool {
        try conflicts.mergeAndResolve(url, merge: Self.merge)
    }
}

/// iCloud's unresolved versions of a file, behind a seam so tests can stand in for `NSFileVersion`.
struct ConflictVersions: Sendable {
    struct Version: Sendable {
        let url: URL
        let modified: Date?
        let isLocal: Bool
    }

    var unresolved: @Sendable (URL) -> [Version]
    var currentModified: @Sendable (URL) -> Date?
    /// Marks the version at the second URL resolved for the file at the first.
    var resolve: @Sendable (URL, URL) -> Void

    static let iCloud = ConflictVersions(
        unresolved: { url in
            (NSFileVersion.unresolvedConflictVersionsOfItem(at: url) ?? []).map {
                Version(url: $0.url, modified: $0.modificationDate, isLocal: $0.hasLocalContents)
            }
        },
        currentModified: { NSFileVersion.currentVersionOfItem(at: $0)?.modificationDate },
        resolve: { url, versionURL in
            NSFileVersion.unresolvedConflictVersionsOfItem(at: url)?.first { $0.url == versionURL }?.isResolved = true
        }
    )
}

extension ConflictVersions {
    /// JSON files merged as fields; see the generic version.
    func mergeAndResolve(
        _ url: URL, merge: ([(fields: DetailsStore.Fields, modified: Date)]) -> DetailsStore.Fields
    ) throws -> Bool {
        try mergeAndResolve(
            url,
            decode: { try JSONDecoder().decode(DetailsStore.Fields.self, from: $0) },
            encode: DetailsStore.encode,
            merge: { versions in merge(versions.map { (fields: $0.value, modified: $0.modified) }) }
        )
    }

    /// Conflict versions on this device that decode are merged (by `merge`, with the current version) and
    /// resolved; any other stays unresolved and the current version is read as it is, so a conflict never makes the
    /// file unreadable. While one not on this device yet is newer than the current version, nothing is written (a
    /// write would make the current version win over it) and iCloud is asked for it. The file is written only when the
    /// merge differs from it. Returns whether writing is safe.
    func mergeAndResolve<Value>(
        _ url: URL, decode: (Data) throws -> Value, encode: (Value) throws -> Data,
        merge: ([(value: Value, modified: Date)]) -> Value
    ) throws -> Bool {
        let versions = unresolved(url)
        guard !versions.isEmpty else { return true }
        let currentModified = currentModified(url) ?? .distantPast
        let notHere = versions.filter { !$0.isLocal }
        if !notHere.isEmpty {
            try? FileManager.default.startDownloadingUbiquitousItem(at: url)
        }
        if notHere.contains(where: { ($0.modified ?? .distantPast) > currentModified }) { return false }
        let readable = versions.compactMap { version -> (version: Version, value: Value)? in
            guard version.isLocal, let data = try? Data(contentsOf: version.url), let value = try? decode(data) else { return nil }
            return (version, value)
        }
        guard !readable.isEmpty else { return true }
        let currentData = try Coordinated.read(url)
        let current = (value: try decode(currentData), modified: currentModified)
        let merged = try encode(merge([current] + readable.map { (value: $0.value, modified: $0.version.modified ?? .distantPast) }))
        if merged != currentData {
            try Coordinated.replace(url, with: merged)
        }
        for (version, _) in readable {
            resolve(url, version.url)
        }
        return true
    }
}
