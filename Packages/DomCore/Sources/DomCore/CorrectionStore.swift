import Foundation

public enum CorrectionStoreError: Error, Equatable {
    /// The file or a newer version of it is still coming from iCloud: writing now would replace it.
    case waitingForICloud
    /// The file doesn't read or is from a newer Dom: never rewritten.
    case unreadable
}

/// Reads and writes `.dom/corrections/<id>.json`. Only the apps write it: read, set one field, write whole and
/// atomically. iCloud conflict versions and `<id> 2.json` copies merge per field, the newest correction winning. A file
/// that doesn't read, or is from a newer schema, is never rewritten; nothing is ever deleted.
public struct CorrectionStore: Sendable {
    public enum Found: Equatable, Sendable {
        case none
        case corrections(Corrections)
        /// Only iCloud's placeholder, or a version not on this device yet, is here; the download has started.
        case downloading
        /// A file this build can't read: the letter is read without it, and it is never rewritten.
        case unreadable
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

    /// The corrections, or none when there are none, they are still downloading or the file can't be read.
    public func read(_ id: DocumentID) -> Corrections {
        if case .corrections(let corrections) = find(id) { return corrections }
        return Corrections()
    }

    public func find(_ id: DocumentID) -> Found {
        let url = folder.correctionsURL(for: id)
        let fileManager = FileManager.default
        var versions: [Corrections] = []
        var unreadable = false
        if fileManager.fileExists(atPath: url.path(percentEncoded: false)) {
            guard let data = try? Coordinated.read(url) else { return .downloading }
            // Checked before resolving conflicts: a file that doesn't read is left exactly as it is.
            guard Corrections.decode(data) != nil else { return .unreadable }
            do {
                let merged = try conflicts.mergeAndResolve(
                    url, decode: { try Self.decodeOrThrow($0) }, encode: { try $0.encoded(for: id) },
                    merge: { Corrections.merged($0.sorted { $0.modified < $1.modified }.map(\.value)) }
                )
                if !merged { return .downloading }
            } catch {
                return .downloading
            }
            guard let current = (try? Coordinated.read(url)).flatMap(Corrections.decode) else { return .downloading }
            versions.append(current)
        } else if fileManager.fileExists(atPath: CloudPlaceholder.placeholderURL(for: url).path(percentEncoded: false)) {
            try? fileManager.startDownloadingUbiquitousItem(at: url)
            return .downloading
        }
        for copy in siblings(of: id) {
            guard let data = try? Coordinated.read(copy) else { continue }
            if let corrections = Corrections.decode(data) { versions.append(corrections) } else { unreadable = true }
        }
        if versions.isEmpty { return unreadable ? .unreadable : .none }
        return .corrections(Corrections.merged(versions))
    }

    /// Corrects one field: `value` is the corrected JSON, `.null` for removed. The newest correction of a field wins.
    public func set(_ name: Corrections.Name, to value: JSONValue, for id: DocumentID, at now: Date = .now) throws {
        var corrections: Corrections
        switch find(id) {
        case .none: corrections = Corrections()
        case .corrections(let found): corrections = found
        case .downloading: throw CorrectionStoreError.waitingForICloud
        case .unreadable: throw CorrectionStoreError.unreadable
        }
        corrections.set(name, to: value, at: now)
        try FileManager.default.createDirectory(at: folder.correctionsFolder, withIntermediateDirectories: true)
        try Coordinated.replace(folder.correctionsURL(for: id), with: try corrections.encoded(for: id))
    }

    private struct Unreadable: Error {}

    private static func decodeOrThrow(_ data: Data) throws -> Corrections {
        guard let corrections = Corrections.decode(data) else { throw Unreadable() }
        return corrections
    }

    /// `<id> 2.json`, `<id> 3.json`: copies iCloud may keep when two devices made the file before syncing.
    private func siblings(of id: DocumentID) -> [URL] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.correctionsFolder.path(percentEncoded: false))) ?? []
        let prefix = "\(id.hex) "
        return names
            .filter { name in
                guard name.hasPrefix(prefix), name.hasSuffix(".json") else { return false }
                let number = name.dropFirst(prefix.count).dropLast(".json".count)
                return !number.isEmpty && number.allSatisfy(\.isNumber)
            }
            .sorted()
            .map { folder.correctionsFolder.appending(path: $0, directoryHint: .notDirectory) }
    }
}
