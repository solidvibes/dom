import CryptoKit
import Foundation

/// Open PDF and the previews never hand an original to another app: they get a read-only copy (mode 0444) in Dom's own
/// temporary folder, `<temp>/Dom Open/<short id>/<file name>`. Dom deletes only inside that folder, never in the Dom folder.
public struct ReadOnlyCopy: Sendable {
    public static let folderName = "Dom Open"

    /// `<temp>/Dom Open`
    public let folder: URL

    public init(temporaryDirectory: URL = FileManager.default.temporaryDirectory) {
        folder = temporaryDirectory.appending(path: Self.folderName, directoryHint: .isDirectory)
    }

    /// A letter Dom read, kept apart by its ID.
    public func make(of original: URL, id: DocumentID) throws -> URL {
        try make(of: original, key: id.short)
    }

    /// A file Dom didn't read (no ID yet), kept apart by its place in the Dom folder.
    public func make(of original: URL) throws -> URL {
        let digest = SHA256.hash(data: Data(original.standardizedFileURL.path(percentEncoded: false).utf8))
        return try make(of: original, key: digest.prefix(4).map { String(format: "%02x", $0) }.joined())
    }

    /// Empties `Dom Open`, at launch: nothing else.
    public func clear() {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: folder.path(percentEncoded: false)) else { return }
        Self.makeWritable(folder)
        try? fileManager.removeItem(at: folder)
    }

    /// Removes this letter's earlier copy, then copies the original through the file coordinator (iCloud downloads it
    /// first if needed; never read into memory) and makes the copy read-only. Blocks: call it off the main thread.
    private func make(of original: URL, key: String) throws -> URL {
        let fileManager = FileManager.default
        let place = folder.appending(path: key, directoryHint: .isDirectory)
        if fileManager.fileExists(atPath: place.path(percentEncoded: false)) {
            Self.makeWritable(place)
            try fileManager.removeItem(at: place)
        }
        try fileManager.createDirectory(at: place, withIntermediateDirectories: true)
        let copy = place.appending(path: original.lastPathComponent, directoryHint: .notDirectory)
        try Coordinated.copy(original, to: copy)
        try fileManager.setAttributes([.posixPermissions: 0o444], ofItemAtPath: copy.path(percentEncoded: false))
        return copy
    }

    private static func makeWritable(_ url: URL) {
        let fileManager = FileManager.default
        let items = fileManager.enumerator(at: url, includingPropertiesForKeys: [.isDirectoryKey])?.compactMap { $0 as? URL } ?? []
        for file in items where (try? file.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) != true {
            try? fileManager.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path(percentEncoded: false))
        }
    }
}
