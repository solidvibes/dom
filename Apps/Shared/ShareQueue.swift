#if os(macOS)
import DomCore
import Foundation

/// Share → Dom on the Mac: the extension can't open the Dom folder (only Dom holds its bookmark), so it leaves each file
/// in the App Group, one folder per file, and Dom copies it into Inbox through `InboxWriter`.
enum ShareQueue {
    static var folder: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Flavor.current.appGroup)?
            .appending(path: "Shared to Dom", directoryHint: .isDirectory)
    }

    /// The extension: written under a hidden name first, so Dom never takes a half-written file.
    static func add(_ file: URL, named name: String) throws {
        guard let folder else { throw CocoaError(.fileNoSuchFile) }
        let id = UUID().uuidString
        let partial = folder.appending(path: ".\(id)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: partial, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: file, to: partial.appending(path: name, directoryHint: .notDirectory))
        try FileManager.default.moveItem(at: partial, to: folder.appending(path: id, directoryHint: .isDirectory))
    }

    /// Dom: copies every waiting file into Inbox, oldest first, then removes its own copy. One that fails waits for the next try.
    static func moveIntoInbox(_ dom: DomFolder) -> Int {
        guard let folder,
              let entries = try? FileManager.default.contentsOfDirectory(
                  at: folder, includingPropertiesForKeys: [.creationDateKey], options: [.skipsHiddenFiles]
              )
        else { return 0 }
        let oldestFirst = entries.sorted { creation($0) < creation($1) }
        var added = 0
        for entry in oldestFirst {
            guard let file = try? FileManager.default.contentsOfDirectory(at: entry, includingPropertiesForKeys: nil).first,
                  (try? InboxWriter.copy(file, named: file.lastPathComponent, into: dom)) != nil
            else { continue }
            try? FileManager.default.removeItem(at: entry)
            added += 1
        }
        return added
    }

    private static func creation(_ url: URL) -> Date {
        (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
    }
}
#endif
