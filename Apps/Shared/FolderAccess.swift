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
        /// The other app's folder: Dom Test's for Dom, the real Dom folder for Dom Test.
        case wrongFolder
        /// The Dom folder couldn't be made inside the pick.
        case cantUse
        /// iPhone: the pick is only on this iPhone, so the Mac can't read it.
        case notInICloud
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

    /// Keeps the Dom folder for the pick (`DomFolder.root(forPick:)`): the pick itself when it is this flavor's folder,
    /// else this flavor's folder inside it, made when missing. Test can never be pointed at, or into, the real Dom folder.
    static func choose(_ url: URL) throws -> URL {
        let accessing = url.startAccessingSecurityScopedResource()
        do {
            #if os(iOS)
            guard (try? url.resourceValues(forKeys: [.isUbiquitousItemKey]))?.isUbiquitousItem == true else { throw PickError.notInICloud }
            #endif
            let flavor = Flavor.current
            let other: Flavor = flavor == .prod ? .test : .prod
            let root = try DomFolder.root(forPick: url, name: flavor.folderName, otherName: other.folderName, inboxMeansOurs: flavor == .prod)
            try save(root)
            if root != url {
                _ = root.startAccessingSecurityScopedResource()
            }
            return root
        } catch {
            if accessing { url.stopAccessingSecurityScopedResource() }
            switch error {
            case let error as PickError: throw error
            case DomFolder.PickError.otherAppsFolder: throw PickError.wrongFolder
            default: throw PickError.cantUse
            }
        }
    }

    private static func save(_ url: URL) throws {
        let data = try url.bookmarkData(options: creationOptions, includingResourceValuesForKeys: nil, relativeTo: nil)
        defaults.set(data, forKey: bookmarkKey)
    }
}
