import Foundation

/// One file in a Dom folder, with its details when Dom brought it in.
public struct LibraryItem: Identifiable, Equatable, Sendable {
    public enum Status: Equatable, Sendable {
        /// In Inbox and not read yet (or being read now).
        case beingRead
        case ready
        case needsLook
        case filed
        /// Not brought in by Dom: shown by name, never moved or renamed.
        case ownFile
    }

    /// Where the file is, by its real name even while it is only an iCloud placeholder.
    public let url: URL
    public let folder: String
    public let fileName: String
    /// Not downloaded on this device yet: listed from iCloud's placeholder.
    public let isPlaceholder: Bool
    public let details: DocumentDetails?

    public init(url: URL, folder: String, fileName: String, isPlaceholder: Bool, details: DocumentDetails?) {
        self.url = url
        self.folder = folder
        self.fileName = fileName
        self.isPlaceholder = isPlaceholder
        self.details = details
    }

    public var id: String { "\(folder)/\(fileName)" }

    public var status: Status {
        switch details?.state {
        case .reading: .beingRead
        case .ready: .ready
        case .needsLook: .needsLook
        case .filed: .filed
        case nil: folder == DomFolder.inboxName ? .beingRead : .ownFile
        }
    }
}

extension LibraryItem {
    /// The day the document is about: its date, else the day Dom brought it in. `nil` for the owner's own files.
    public var day: Day? { details.map { $0.documentDate ?? Day(date: $0.addedAt) } }
}

/// How many letters carry a label.
public struct LabelUse: Hashable, Identifiable, Sendable {
    public let name: String
    public let count: Int

    public var id: String { name }
}

/// Every document in the Dom folder, found by name without downloading anything: details are matched to files
/// by folder and name, then by name in any folder (a move in Finder or Files keeps the name). Dom Sorter fixes
/// the rest (`PathUpkeep`). Folders are read down to 3 levels; files deeper aren't listed. Card files aren't letters
/// and are left out.
/// A refresh re-reads only details files whose modification date changed. The owner's corrections
/// (`.dom/corrections/`) are laid over every letter's details, so a correction shows at once, before the reader has it.
public struct Library: Sendable {
    public let folder: DomFolder
    public private(set) var items: [LibraryItem] = []
    /// Details whose file wasn't found under its name anywhere; Dom Sorter looks for it by content.
    public private(set) var missing: [DocumentDetails] = []
    /// Top folders a document can be filed into (every visible folder except Inbox).
    public private(set) var folderNames: [String] = []
    /// Every folder a document can be filed into, down to 3 levels, as a tree (`Work`, `Work/Norvik GmbH`).
    public private(set) var folderPaths: [String] = []

    private struct Cached: Sendable {
        let modified: Date
        let details: DocumentDetails?
    }

    private var cache: [String: Cached] = [:]
    private var correctionsCache: [String: CachedCorrections] = [:]

    /// What the owner corrected, by letter, for the letters that have corrections.
    public private(set) var corrections: [DocumentID: Corrections] = [:]

    private struct CachedCorrections: Sendable {
        let signature: [String]
        let corrections: Corrections
    }

    public init(folder: DomFolder) {
        self.folder = folder
    }

    public mutating func refresh() throws {
        let today = Day(date: .now)
        loadCorrections()
        let details = try loadDetails().map { corrections[$0.id]?.applied(to: $0, today: today) ?? $0 }
        folderNames = try folder.folderNames()
        folderPaths = try folder.folderPaths()
        let cards = CardStore.cardFiles(in: folder)
        var files: [LibraryItem] = []
        for path in [DomFolder.inboxName] + folderPaths {
            files += try self.files(in: path).filter { !cards.contains($0.id) }
        }
        (items, missing) = Self.match(details, to: files)
    }

    public var inbox: [LibraryItem] { items(in: DomFolder.inboxName) }

    public func items(in folderName: String) -> [LibraryItem] {
        items.filter { $0.folder == folderName }
    }

    /// The folder's own items and those of every folder below it.
    public func items(under path: String) -> [LibraryItem] {
        items.filter { $0.folder == path || $0.folder.hasPrefix(path + FolderPath.separator) }
    }

    /// The folders one level below `path`.
    public func subfolders(of path: String) -> [String] {
        folderPaths.filter {
            $0.hasPrefix(path + FolderPath.separator) && !$0.dropFirst(path.count + 1).contains(FolderPath.separator)
        }
    }

    /// Labels on letters, most used first; the same label in another case counts as one.
    public var labelsInUse: [LabelUse] {
        Self.labelUses(in: items.compactMap(\.details))
    }

    /// The labels on these details, most used first; the same label in another case counts as one.
    public static func labelUses(in details: [DocumentDetails]) -> [LabelUse] {
        var uses: [LabelUse] = []
        for label in details.flatMap({ $0.labels ?? [] }) {
            if let index = uses.firstIndex(where: { $0.name.caseInsensitiveCompare(label) == .orderedSame }) {
                uses[index] = LabelUse(name: uses[index].name, count: uses[index].count + 1)
            } else {
                uses.append(LabelUse(name: label, count: 1))
            }
        }
        return uses.sorted { ($0.count, $1.name.lowercased()) > ($1.count, $0.name.lowercased()) }
    }

    public func count(_ status: LibraryItem.Status, in folderName: String = DomFolder.inboxName) -> Int {
        items.count { $0.folder == folderName && $0.status == status }
    }

    public func item(for id: DocumentID) -> LibraryItem? {
        items.first { $0.details?.id == id }
    }

    /// Exact folder and name first, then the same name in any folder. Each file and each details file is used once;
    /// where two details claim one file, a read one wins over one still being read, then the newest.
    static func match(_ details: [DocumentDetails], to files: [LibraryItem]) -> (items: [LibraryItem], missing: [DocumentDetails]) {
        let ordered = details.sorted {
            let rank = { (d: DocumentDetails) in d.state == .ready || d.state == .filed ? 0 : 1 }
            return (rank($0), $1.addedAt) < (rank($1), $0.addedAt)
        }
        var matched: [String: DocumentDetails] = [:]
        var unmatched: [DocumentDetails] = []
        let fileIDs = Set(files.map(\.id))
        for candidate in ordered {
            let key = "\(candidate.folder)/\(candidate.fileName)"
            if fileIDs.contains(key), matched[key] == nil {
                matched[key] = candidate
            } else {
                unmatched.append(candidate)
            }
        }
        var missing: [DocumentDetails] = []
        for candidate in unmatched {
            if let file = files.first(where: { $0.fileName == candidate.fileName && matched[$0.id] == nil }) {
                matched[file.id] = candidate
            } else {
                missing.append(candidate)
            }
        }
        let items = files.map { file in
            LibraryItem(
                url: file.url, folder: file.folder, fileName: file.fileName,
                isPlaceholder: file.isPlaceholder, details: matched[file.id]
            )
        }
        return (items, missing)
    }

    /// Visible files and iCloud placeholders (mapped to their real names), not inside subfolders.
    private func files(in folderName: String) throws -> [LibraryItem] {
        let url = folderName.components(separatedBy: FolderPath.separator)
            .reduce(folder.root) { $0.appending(path: $1, directoryHint: .isDirectory) }
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return [] }
        return try FileManager.default
            .contentsOfDirectory(at: url, includingPropertiesForKeys: [.isDirectoryKey], options: [])
            .compactMap { file in
                let placeholder = CloudPlaceholder.isPlaceholder(file)
                guard placeholder || !file.lastPathComponent.hasPrefix("."),
                      (try? file.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) != true
                else { return nil }
                let real = placeholder ? CloudPlaceholder.realURL(for: file) : file
                return LibraryItem(
                    url: real, folder: folderName, fileName: real.lastPathComponent, isPlaceholder: placeholder, details: nil
                )
            }
            .sorted { $0.fileName.localizedStandardCompare($1.fileName) == .orderedAscending }
    }

    /// Placeholders of details files start downloading and are read on a later refresh.
    private mutating func loadDetails() throws -> [DocumentDetails] {
        let dataFolder = folder.dataFolder
        guard FileManager.default.fileExists(atPath: dataFolder.path(percentEncoded: false)) else {
            cache = [:]
            return []
        }
        let store = DetailsStore(folder: folder)
        var fresh: [String: Cached] = [:]
        for url in try FileManager.default.contentsOfDirectory(
            at: dataFolder, includingPropertiesForKeys: [.contentModificationDateKey], options: []
        ) {
            if CloudPlaceholder.isPlaceholder(url) {
                let real = CloudPlaceholder.realURL(for: url)
                if real.pathExtension == "json", DocumentID(hex: real.deletingPathExtension().lastPathComponent) != nil {
                    try? FileManager.default.startDownloadingUbiquitousItem(at: real)
                }
                continue
            }
            guard url.pathExtension == "json",
                  let id = DocumentID(hex: url.deletingPathExtension().lastPathComponent)
            else { continue }
            let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            if let cached = cache[id.hex], cached.modified == modified {
                fresh[id.hex] = cached
            } else {
                // A details file from a newer schema or a broken one is skipped, as in `DetailsStore.all()`.
                fresh[id.hex] = Cached(modified: modified, details: try? store.read(id))
            }
        }
        cache = fresh
        return fresh.values.compactMap(\.details)
    }

    /// Reads the corrections files that changed since the last refresh, a letter's copies and conflict versions
    /// included. One still coming from iCloud is left out until a later refresh.
    private mutating func loadCorrections() {
        let directory = folder.correctionsFolder
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path(percentEncoded: false))) ?? []
        var signatures: [DocumentID: [String]] = [:]
        for name in names where name.hasSuffix(".json") {
            guard let id = DocumentID(hex: String(name.prefix(while: { $0 != " " && $0 != "." }))) else { continue }
            let modified = (try? directory.appending(path: name).resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
            signatures[id, default: []].append("\(name) \(modified?.timeIntervalSince1970 ?? 0)")
        }
        let store = CorrectionStore(folder: folder)
        var freshCache: [String: CachedCorrections] = [:]
        var fresh: [DocumentID: Corrections] = [:]
        for (id, signature) in signatures {
            let sorted = signature.sorted()
            if let cached = correctionsCache[id.hex], cached.signature == sorted {
                freshCache[id.hex] = cached
                fresh[id] = cached.corrections
            } else if case .corrections(let found) = store.find(id) {
                freshCache[id.hex] = CachedCorrections(signature: sorted, corrections: found)
                fresh[id] = found
            }
        }
        correctionsCache = freshCache
        corrections = fresh
    }
}
