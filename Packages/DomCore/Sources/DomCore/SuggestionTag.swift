import Foundation

/// The suggested folder as a Finder tag: file metadata, so the PDF's bytes (and its ID) stay the same.
/// Its name is the folder's display name (`Work`, `Work › Norvik GmbH`). The tag syncs with iCloud and shows
/// in Files on the iPhone, which can't change it; only the Mac adds or removes it.
public enum SuggestionTag {
    #if os(macOS)
    /// `suggestedFolder` is the stored path, e.g. `Work/Norvik GmbH`.
    public static func add(_ suggestedFolder: String, to url: URL) throws {
        let name = FolderPath.display(of: suggestedFolder)
        let tags = try tags(of: url)
        guard !tags.contains(name) else { return }
        try (url as NSURL).setResourceValue(tags + [name], forKey: .tagNamesKey)
    }

    public static func remove(_ suggestedFolder: String, from url: URL) throws {
        let name = FolderPath.display(of: suggestedFolder)
        let tags = try tags(of: url)
        guard tags.contains(name) else { return }
        try (url as NSURL).setResourceValue(tags.filter { $0 != name }, forKey: .tagNamesKey)
    }

    public static func has(_ suggestedFolder: String, _ url: URL) -> Bool {
        (try? tags(of: url).contains(FolderPath.display(of: suggestedFolder))) == true
    }

    static func tags(of url: URL) throws -> [String] {
        var url = url
        url.removeAllCachedResourceValues()
        return try url.resourceValues(forKeys: [.tagNamesKey]).tagNames ?? []
    }
    #endif
}
