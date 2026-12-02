import Foundation

/// The last folders filed or moved into on this device, newest first, as stored paths; each folder once.
public struct RecentFolders: Equatable, Sendable {
    public static let count = 5

    public private(set) var paths: [String]

    public init(_ paths: [String] = []) {
        self.paths = paths
    }

    /// `stored` goes first; the same folder in another case drops out, and only the newest 5 stay.
    public mutating func remember(_ stored: String) {
        paths = Array(([stored] + paths.filter { $0.caseInsensitiveCompare(stored) != .orderedSame }).prefix(Self.count))
    }

    /// A folder was renamed (a top folder, or a topic in each folder it is made in): recent folders in it follow.
    public mutating func rename(_ renames: [FolderRename]) {
        paths = paths.map { path in renames.lazy.compactMap { $0.apply(to: path) }.first ?? path }
    }
}
