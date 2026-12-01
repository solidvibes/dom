import DomCore
import ImageIO
import SwiftUI

/// Dom Sorter's first-page pictures (`.dom/thumbs/<id>.jpg`), read off the main thread and kept in memory while there is room.
/// Only ever reads `DomFolder.thumbnailURL(for:)`; when iCloud has only its placeholder there, it asks for that small file
/// and the picture shows after a later refresh. A letter's PDF is never downloaded to show a list.
@MainActor
final class ThumbnailStore {
    static let shared = ThumbnailStore()

    private final class Entry {
        let image: CGImage
        init(_ image: CGImage) { self.image = image }
    }

    private let cache: NSCache<NSString, Entry> = {
        let cache = NSCache<NSString, Entry>()
        cache.totalCostLimit = 40 * 1024 * 1024
        return cache
    }()

    func cached(_ id: DocumentID) -> CGImage? {
        cache.object(forKey: id.hex as NSString)?.image
    }

    /// The picture, or nil while there is none (yet).
    func image(for id: DocumentID, in folder: DomFolder) async -> CGImage? {
        if let cached = cached(id) { return cached }
        let url = folder.thumbnailURL(for: id)
        let loaded = await Task.detached(priority: .utility) { Self.load(url) }.value
        guard let loaded else { return nil }
        let image = loaded.image
        cache.setObject(Entry(image), forKey: id.hex as NSString, cost: image.bytesPerRow * image.height)
        return image
    }

    private struct Loaded: @unchecked Sendable {
        let image: CGImage
    }

    private nonisolated static func load(_ url: URL) -> Loaded? {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: url.path(percentEncoded: false)) else {
            let placeholder = url.deletingLastPathComponent().appending(path: ".\(url.lastPathComponent).icloud")
            if fileManager.fileExists(atPath: placeholder.path(percentEncoded: false)) {
                try? fileManager.startDownloadingUbiquitousItem(at: url)
            }
            return nil
        }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
        else { return nil }
        return Loaded(image: image)
    }
}
