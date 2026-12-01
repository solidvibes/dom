import Foundation

/// A folder inside the Dom folder, 1 to 3 levels deep: `Work/Norvik GmbH/Payroll`. Never Inbox or below it,
/// never hidden, never outside the Dom folder. Stored as `path`, shown as `display`.
public struct FolderPath: Hashable, Sendable {
    public static let maxDepth = 3
    public static let maxNameLength = 40
    static let separator = "/"
    static let displaySeparator = " › "

    public let components: [String]

    /// Each part is cleaned like a file name, with `›` also removed. `nil` when a part starts with a dot
    /// or is empty after cleaning, when there are more than 3 parts, or the first is Inbox. Length is checked
    /// only for a folder Dom makes (`cleanName`), so a long name made in Finder can still be filed into.
    public init?(_ components: [String]) {
        guard (1...Self.maxDepth).contains(components.count) else { return nil }
        var cleaned: [String] = []
        for component in components {
            let name = Self.clean(component)
            guard !component.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("."), !name.isEmpty
            else { return nil }
            cleaned.append(name)
        }
        guard cleaned[0].caseInsensitiveCompare(DomFolder.inboxName) != .orderedSame else { return nil }
        self.components = cleaned
    }

    /// A stored path such as `Work/Norvik GmbH`.
    public init?(path: String) {
        self.init(path.components(separatedBy: Self.separator))
    }

    /// A new folder's name, cleaned: `nil` when empty or longer than 40 characters.
    public static func cleanName(_ name: String) -> String? {
        let cleaned = clean(name)
        guard !cleaned.isEmpty, cleaned.count <= maxNameLength else { return nil }
        return cleaned
    }

    private static func clean(_ name: String) -> String {
        FileNamer.clean(name.replacingOccurrences(of: "›", with: "")).trimmingCharacters(in: .whitespaces)
    }

    /// The display name of a stored path: `Work › Norvik GmbH`.
    public static func display(of path: String) -> String {
        path.components(separatedBy: separator).joined(separator: displaySeparator)
    }

    public var path: String { components.joined(separator: Self.separator) }
    public var display: String { components.joined(separator: Self.displaySeparator) }
    public var name: String { components[components.count - 1] }
    public var top: String { components[0] }
    public var depth: Int { components.count }

    /// One level down; `nil` past 3 levels or when the name breaks the rules.
    public func appending(_ name: String) -> FolderPath? {
        FolderPath(components + [name])
    }

    private init(onDisk components: [String]) {
        self.components = components
    }

    /// The first `depth` levels: `Work` of `Work/Norvik GmbH`.
    public func prefix(_ depth: Int) -> FolderPath {
        FolderPath(onDisk: Array(components.prefix(depth)))
    }

    /// The same folder spelled as on disk (`paths` from `DomFolder.folderPaths()`), part by part, ignoring case
    /// and the characters cleaning removes, so "work/norvik gmbh" never makes a second folder.
    public func matched(in paths: [String]) -> FolderPath {
        let cleaned = paths.compactMap { path in FolderPath(path: path).map { (cleaned: $0.path, disk: path) } }
        var matchedDepth = 0
        var disk: [String] = []
        for depth in 1...components.count {
            let candidate = components.prefix(depth).joined(separator: Self.separator)
            guard let found = cleaned.first(where: { $0.cleaned.caseInsensitiveCompare(candidate) == .orderedSame }) else { break }
            disk = found.disk.components(separatedBy: Self.separator)
            matchedDepth = depth
        }
        return FolderPath(onDisk: disk + components.dropFirst(matchedDepth))
    }

    /// Whether `other` is this folder or inside it, ignoring case.
    public func contains(_ other: FolderPath) -> Bool {
        other.depth >= depth && zip(other.components, components).allSatisfy { $0.caseInsensitiveCompare($1) == .orderedSame }
    }

    public func url(in folder: DomFolder) -> URL {
        components.reduce(folder.root) { $0.appending(path: $1, directoryHint: .isDirectory) }
    }
}
