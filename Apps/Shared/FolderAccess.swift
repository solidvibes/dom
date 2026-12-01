import DomCore
import Foundation

/// The Dom folder the owner picked once, kept as a security-scoped bookmark: in App Group defaults on iPhone
/// (the share extension reads it too), in the app's own defaults on the Mac. Access stays on for the app's life.
enum FolderAccess {
    enum Resolved: Equatable {
        case neverChosen
        /// The bookmark no longer finds the folder.
        case lost
        case folder(URL)
    }

    enum PickError: Error {
        case wrongFolder
    }

    private static let bookmarkKey = "domFolderBookmark"

    private static var defaults: UserDefaults {
        #if os(iOS)
        UserDefaults(suiteName: Flavor.current.appGroup)!
        #else
        .standard
        #endif
    }

    #if os(macOS)
    private static let creationOptions: URL.BookmarkCreationOptions = .withSecurityScope
    private static let resolutionOptions: URL.BookmarkResolutionOptions = .withSecurityScope
    #else
    private static let creationOptions: URL.BookmarkCreationOptions = []
    private static let resolutionOptions: URL.BookmarkResolutionOptions = []
    #endif

    static func resolve() -> Resolved {
        #if DEBUG
        // UI tests and local runs point the app at a fixture folder: `-DomFolderPath <path>`.
        if let path = UserDefaults.standard.string(forKey: "DomFolderPath") {
            return .folder(URL(filePath: path, directoryHint: .isDirectory))
        }
        #endif
        guard let data = defaults.data(forKey: bookmarkKey) else { return .neverChosen }
        var isStale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: resolutionOptions, relativeTo: nil, bookmarkDataIsStale: &isStale)
        else { return .lost }
        _ = url.startAccessingSecurityScopedResource()
        if isStale {
            try? save(url)
        }
        return .folder(url)
    }

    /// Keeps the pick when it is this flavor's folder. Prod: named Dom, or holding an Inbox (never "Dom Test").
    /// Test: named "Dom Test" only, so the test app can never be pointed at the real Dom folder.
    static func choose(_ url: URL) throws -> URL {
        let accessing = url.startAccessingSecurityScopedResource()
        let inbox = url.appending(path: DomFolder.inboxName, directoryHint: .isDirectory)
        let name = url.lastPathComponent
        let isOwnFolder = switch Flavor.current {
        case .prod: name == Flavor.prod.folderName
            || (name != Flavor.test.folderName && FileManager.default.fileExists(atPath: inbox.path(percentEncoded: false)))
        case .test: name == Flavor.test.folderName
        }
        guard isOwnFolder else {
            if accessing { url.stopAccessingSecurityScopedResource() }
            throw PickError.wrongFolder
        }
        try save(url)
        return url
    }

    private static func save(_ url: URL) throws {
        let data = try url.bookmarkData(options: creationOptions, includingResourceValuesForKeys: nil, relativeTo: nil)
        defaults.set(data, forKey: bookmarkKey)
    }
}
