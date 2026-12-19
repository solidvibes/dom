import DomCore
import Foundation

/// Keeps every document's `folder` and `fileName` true after the owner moves or renames it in Finder or Files.
/// Inbox is left to the sorter's own pass, which keeps an owner's rename there and never renames again.
/// A document is found by name first; a renamed one by its content ID, hashing only downloaded PDFs nobody
/// claims whose size equals the missing document's. A document found outside Inbox while still `ready`
/// becomes `filed` and loses Dom's folder tag. Each downloaded, read document's labels are mirrored as Finder
/// tags (`LabelTags`), so a label removed on the iPhone loses its tag here. Writes only `folder`, `fileName`,
/// `state` and `labelTags`, and Finder tags; never moves, renames or deletes a file.
struct PathUpkeep {
    let folder: DomFolder
    let store: DetailsStore

    /// Returns how many details files it changed.
    @discardableResult
    func run(idCache: inout IDCache) throws -> Int {
        var library = Library(folder: folder)
        try library.refresh()
        var changed = 0

        for item in library.items where item.folder != DomFolder.inboxName {
            guard let details = item.details else { continue }
            if try fix(details, foundAt: item) { changed += 1 }
        }

        var unclaimed = library.items.filter {
            $0.folder != DomFolder.inboxName && $0.details == nil && !$0.isPlaceholder && $0.url.pathExtension.lowercased() == "pdf"
        }
        for details in library.missing {
            guard let index = unclaimed.firstIndex(where: { isDocument(details, $0, idCache: &idCache) }) else { continue }
            if try fix(details, foundAt: unclaimed.remove(at: index)) { changed += 1 }
        }

        #if os(macOS)
        try library.refresh()
        for item in library.items where item.status == .filed && item.folder != DomFolder.inboxName && !item.isPlaceholder {
            if let suggested = item.details?.suggestedFolder, SuggestionTag.has(suggested, item.url) {
                try? SuggestionTag.remove(suggested, from: item.url)
            }
        }
        for item in library.items where !item.isPlaceholder {
            if try mirrorLabels(of: item) { changed += 1 }
        }
        #endif
        return changed
    }

    /// A file that vanished or can't be read since the listing is simply not it.
    private func isDocument(_ details: DocumentDetails, _ file: LibraryItem, idCache: inout IDCache) -> Bool {
        var url = file.url
        url.removeAllCachedResourceValues()
        guard let values = try? url.resourceValues(forKeys: [.fileSizeKey, .ubiquitousItemDownloadingStatusKey]) else { return false }
        if let status = values.ubiquitousItemDownloadingStatus, status != .current { return false }
        guard Int64(values.fileSize ?? -1) == details.fileSize else { return false }
        return (try? idCache.id(for: url)) == details.id
    }

    #if os(macOS)
    /// Letters still being tagged by the sorter are left to it. Details are written only when `labelTags` changes.
    private func mirrorLabels(of item: LibraryItem) throws -> Bool {
        guard let details = item.details, details.state == .filed || details.done.tagged,
              !(details.labels ?? []).isEmpty || !(details.labelTags ?? []).isEmpty,
              let written = try? LabelTags.mirror(details, at: item.url)
        else { return false }
        let labelTags = written.isEmpty ? nil : written
        guard labelTags != details.labelTags, var current = try store.read(details.id) else { return false }
        current.labelTags = labelTags
        try store.write(current)
        return true
    }
    #endif

    /// Re-reads the details just before writing, so fields other writers changed meanwhile are kept.
    private func fix(_ details: DocumentDetails, foundAt item: LibraryItem) throws -> Bool {
        let outsideInbox = item.folder != DomFolder.inboxName
        guard details.folder != item.folder || details.fileName != item.fileName || (details.state == .ready && outsideInbox),
              var current = try store.read(details.id)
        else { return false }
        current.folder = item.folder
        current.fileName = item.fileName
        if current.state == .ready, outsideInbox {
            current.state = .filed
        }
        try store.write(current)
        return true
    }
}
