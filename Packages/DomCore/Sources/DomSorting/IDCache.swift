import DomCore
import Foundation

/// Remembers each file's ID by path, size and modification date, so a rescan hashes only new or changed files.
public struct IDCache: Sendable {
    private struct Entry: Sendable {
        let size: Int
        let modified: Date
        let id: DocumentID
    }

    private var entries: [String: Entry] = [:]

    public init() {}

    public mutating func id(for url: URL) throws -> DocumentID {
        var url = url
        url.removeAllCachedResourceValues()
        let values = try url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        let size = values.fileSize ?? 0
        let modified = values.contentModificationDate ?? .distantPast
        let path = url.standardizedFileURL.path(percentEncoded: false)
        if let entry = entries[path], entry.size == size, entry.modified == modified {
            return entry.id
        }
        let id = try DocumentID.of(fileAt: url)
        entries[path] = Entry(size: size, modified: modified, id: id)
        return id
    }
}
