import DomCore
import Foundation

/// Fills in missing first-page pictures and drops ones whose letter is gone. A letter with details anywhere in the
/// Dom folder (Inbox and needs a look included) gets one when its PDF is downloaded on this Mac, at most `limit`
/// per pass, so an old backlog fills in over a few passes. A thumbnail whose details file is gone is removed,
/// but none while `.dom/` shows no details files at all (iCloud not ready), so nothing is mass-removed.
/// Only ever writes or removes files in `.dom/thumbs/`; PDFs are only read.
struct ThumbnailUpkeep {
    static let limit = 50

    let folder: DomFolder

    /// `unrenderable` holds letters whose PDF gave no picture, so they aren't tried again every pass.
    func run(unrenderable: inout Set<DocumentID>) throws -> (made: Int, removed: Int) {
        var library = Library(folder: folder)
        try library.refresh()
        var tried = 0
        var made = 0
        for item in library.items where tried < Self.limit {
            guard let id = item.details?.id, !unrenderable.contains(id), isDownloadedPDF(item), !hasThumbnail(id) else { continue }
            tried += 1
            if try ThumbnailMaker.makeIfMissing(for: id, fromPDFAt: item.url, in: folder) {
                made += 1
            } else {
                unrenderable.insert(id)
            }
        }

        let withDetails = try detailsIDs()
        guard !withDetails.isEmpty else { return (made, 0) }
        var removed = 0
        for id in try folder.thumbnailIDs() where !withDetails.contains(id) {
            try folder.removeThumbnail(for: id)
            removed += 1
        }
        return (made, removed)
    }

    private func isDownloadedPDF(_ item: LibraryItem) -> Bool {
        guard !item.isPlaceholder, item.url.pathExtension.lowercased() == Sorter.pdfExtension else { return false }
        var url = item.url
        url.removeAllCachedResourceValues()
        guard let values = try? url.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey]) else { return false }
        return values.ubiquitousItemDownloadingStatus.map { $0 == .current } ?? true
    }

    private func hasThumbnail(_ id: DocumentID) -> Bool {
        FileManager.default.fileExists(atPath: folder.thumbnailURL(for: id).path(percentEncoded: false))
    }

    /// IDs with a details file in `.dom/`, including ones that are only iCloud's placeholder.
    private func detailsIDs() throws -> Set<DocumentID> {
        let urls = try FileManager.default.contentsOfDirectory(at: folder.dataFolder, includingPropertiesForKeys: nil)
        return Set(urls.compactMap { url in
            let real = CloudPlaceholder.isPlaceholder(url) ? CloudPlaceholder.realURL(for: url) : url
            guard real.pathExtension == "json" else { return nil }
            return DocumentID(hex: real.deletingPathExtension().lastPathComponent)
        })
    }
}
