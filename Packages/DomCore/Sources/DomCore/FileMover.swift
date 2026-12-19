import Foundation

/// Coordinated moves and renames that never replace an existing file.
public enum FileMover {
    /// Moves `source` to `destination`, or to " (2)", " (3)"… when that name is taken. Returns where it ended up.
    @discardableResult
    public static func move(_ source: URL, to destination: URL) throws -> URL {
        let target = uniqueURL(for: destination, movingFrom: source)
        guard !isSameItem(source, target) || source.lastPathComponent != target.lastPathComponent else { return source }
        try Coordinated.move(source, to: target)
        return target
    }

    /// The first free name for `destination`. A name taken only by `source` itself counts as free,
    /// so a file is never renamed to a " (2)" of itself; one held by an iCloud placeholder counts as taken.
    public static func uniqueURL(for destination: URL, movingFrom source: URL) -> URL {
        let folder = destination.deletingLastPathComponent()
        let base = destination.deletingPathExtension().lastPathComponent
        let ext = destination.pathExtension
        var candidate = destination
        var number = 2
        while isTaken(candidate) && !isSameItem(source, candidate) {
            let name = "\(base) (\(number))"
            candidate = folder.appending(path: ext.isEmpty ? name : "\(name).\(ext)", directoryHint: .notDirectory)
            number += 1
        }
        return candidate
    }

    /// A file, or iCloud's placeholder for one not yet downloaded, has this name.
    static func isTaken(_ url: URL) -> Bool {
        let fileManager = FileManager.default
        return fileManager.fileExists(atPath: url.path(percentEncoded: false))
            || fileManager.fileExists(atPath: CloudPlaceholder.placeholderURL(for: url).path(percentEncoded: false))
    }

    /// A file or iCloud placeholder in `folderURL` with this name, ignoring case, so a case-sensitive disk can't end
    /// up with two names iCloud would see as one.
    static func isTakenIgnoringCase(_ name: String, in folderURL: URL) -> Bool {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folderURL.path(percentEncoded: false))) ?? []
        let placeholder = ".\(name).icloud"
        return names.contains {
            $0.caseInsensitiveCompare(name) == .orderedSame || $0.caseInsensitiveCompare(placeholder) == .orderedSame
        }
    }

    /// Read fresh: a URL caches its resource values, and the file at a path changes with every move.
    private static func isSameItem(_ a: URL, _ b: URL) -> Bool {
        let a = URL(filePath: a.path(percentEncoded: false))
        let b = URL(filePath: b.path(percentEncoded: false))
        guard let first = try? a.resourceValues(forKeys: [.fileResourceIdentifierKey]).fileResourceIdentifier,
              let second = try? b.resourceValues(forKeys: [.fileResourceIdentifierKey]).fileResourceIdentifier
        else { return false }
        return first.isEqual(second)
    }
}
