import Foundation

/// Finds, reads and writes cards: `.md` files with `dom-card` in their front matter, anywhere inside a top folder
/// (down to 3 levels), each with its companion `.dom/cards/<id>.json`. The companion is written first, then the
/// card, so an interrupted write leaves the card's value in `wrote` (still Dom's). A new card never replaces a
/// file; a write changes only what the caller changed and fails when either file changed since it was read.
public struct CardStore: Sendable {
    /// A newer version of the card or its companion is still on its way; nothing is written.
    public struct WaitingForICloud: Error {
        public let id: CardID
    }

    /// The card or its companion changed since it was read (an edit, an iCloud merge): read it again, redo the change.
    public struct ChangedSinceRead: Error {
        public let id: CardID
    }

    /// The companion is from a newer Dom, or another file with this card's ID is the card; nothing is written.
    public struct NotWritable: Error {
        public let id: CardID
    }

    public let folder: DomFolder
    let conflicts: ConflictVersions

    public init(folder: DomFolder) {
        self.init(folder: folder, conflicts: .iCloud)
    }

    init(folder: DomFolder, conflicts: ConflictVersions) {
        self.folder = folder
        self.conflicts = conflicts
    }

    // MARK: Finding

    /// Every card in every top folder; a file that doesn't read is left out.
    public func cards() -> [Card] {
        Self.winners(in: folder).values.sorted().compactMap { try? read($0) }
    }

    /// The cards anywhere inside one top folder.
    public func cards(inTopFolder name: String) -> [Card] {
        Self.winners(in: folder).values.filter { $0.hasPrefix(name + FolderPath.separator) }.sorted().compactMap { try? read($0) }
    }

    /// Whether a card inside this top folder is still an iCloud placeholder (its companion names it); those start
    /// downloading. Until it is here the folder's card list is incomplete.
    public func waitsForCard(inTopFolder name: String) -> Bool {
        let named = Set(Self.companionFiles(in: folder).values)
        let waiting = Self.scan(folder).filter {
            $0.isPlaceholder && $0.path.hasPrefix(name + FolderPath.separator) && named.contains($0.path)
        }
        for found in waiting {
            try? FileManager.default.startDownloadingUbiquitousItem(at: found.url)
        }
        return !waiting.isEmpty
    }

    /// A top folder's kind for a new card: from its cards, else from its built-in name, else company when a To rule
    /// points into it and the letter's addressee carries a legal form and fits that rule; `nil` gets no new cards.
    public static func kind(ofTopFolder name: String, cards: [Card], rules: SortingRules, addressee: String?) -> CardKind? {
        let kinds = cards.filter { $0.topFolder == name }.compactMap(\.kind)
        let counts = Dictionary(kinds.map { ($0, 1) }, uniquingKeysWith: +)
        return kinds.first { counts[$0] == counts.values.max() } ?? CardKind.builtIn(topFolder: name)
            ?? (companyRule(ofTopFolder: name, rules: rules, addressee: addressee) == nil ? nil : .company)
    }

    /// The first To rule into the top folder that fits an addressee with a legal form: a company folder's rule.
    public static func companyRule(ofTopFolder name: String, rules: SortingRules, addressee: String?) -> SortingRule? {
        guard let addressee, LegalForm.has(addressee) else { return nil }
        return rules.rules.first { $0.kind == .to && $0.folder.top.caseInsensitiveCompare(name) == .orderedSame && $0.fits(addressee) }
    }

    /// The paths of every card file, for `Library` to leave out: downloaded cards, and iCloud placeholders a
    /// companion names (those start downloading). Of two files with one ID only the card counts.
    public static func cardFiles(in folder: DomFolder) -> Set<String> {
        var paths = Set(winners(in: folder).values)
        let named = Set(companionFiles(in: folder).values)
        for found in scan(folder) where found.isPlaceholder && named.contains(found.path) {
            try? FileManager.default.startDownloadingUbiquitousItem(at: found.url)
            paths.insert(found.path)
        }
        return paths
    }

    // MARK: Reading

    /// The card at `path`, with iCloud conflict versions of both files merged; `nil` for a file that isn't a card.
    public func read(_ path: String) throws -> Card? {
        let url = folder.url(of: path)
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)),
              let id = CardFile(text: try Self.text(at: url)).id
        else { return nil }
        let sources = try readSources(id)
        _ = try conflicts.mergeAndResolve(
            url, decode: Self.cardFile, encode: { Data($0.text.utf8) },
            merge: { Self.merge($0, id: id, path: path, sources: sources) }
        )
        let file = CardFile(text: try Self.text(at: url))
        guard file.id == id else { return nil }
        return Card(id: id, path: path, file: file, sources: sources)
    }

    private func readSources(_ id: CardID) throws -> CardSources? {
        let url = folder.cardSourcesURL(for: id)
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return nil }
        _ = try? conflicts.mergeAndResolve(url, decode: CardSources.decode, encode: CardSources.encode, merge: CardSources.merge)
        // A broken or newer companion reads as none: every value then counts as the owner's.
        return try? CardSources.decode(try Coordinated.read(url))
    }

    // MARK: Writing

    /// Writes the companion, then the card. Fails, writing nothing, while a newer version of either is on its way
    /// or when either changed since `card` was read. Returns the card as it now is on disk.
    @discardableResult
    public func write(_ card: Card) throws -> Card {
        try write(card, stopAfterCompanion: false)
    }

    func write(_ card: Card, stopAfterCompanion: Bool) throws -> Card {
        let url = folder.url(of: card.path)
        let sourcesURL = folder.cardSourcesURL(for: card.id)
        let sourcesExist = FileManager.default.fileExists(atPath: sourcesURL.path(percentEncoded: false))
        if let winner = Self.winners(in: folder)[card.id], winner != card.path { throw NotWritable(id: card.id) }
        if sourcesExist {
            guard try conflicts.mergeAndResolve(sourcesURL, decode: CardSources.decode, encode: CardSources.encode, merge: CardSources.merge)
            else { throw WaitingForICloud(id: card.id) }
        }
        guard try conflicts.mergeAndResolve(
            url, decode: Self.cardFile, encode: { Data($0.text.utf8) },
            merge: { Self.merge($0, id: card.id, path: card.path, sources: card.readSources) }
        ) else { throw WaitingForICloud(id: card.id) }

        let onDisk = sourcesExist ? try Coordinated.read(sourcesURL) : nil
        if let onDisk, CardSources.isNewer(onDisk) { throw NotWritable(id: card.id) }
        guard try Self.text(at: url) == card.readText, onDisk.flatMap({ try? CardSources.decode($0) }) == card.readSources
        else { throw ChangedSinceRead(id: card.id) }

        var sources = card.sources
        sources.file = card.path
        if sources != card.readSources {
            try FileManager.default.createDirectory(at: folder.cardsFolder, withIntermediateDirectories: true)
            try Coordinated.replace(sourcesURL, with: try CardSources.encode(sources)) { onDisk in
                guard onDisk.flatMap({ try? CardSources.decode($0) }) == card.readSources else { throw ChangedSinceRead(id: card.id) }
            }
        }
        if stopAfterCompanion { return card }
        if card.file.text != card.readText {
            try Coordinated.replace(url, with: Data(card.file.text.utf8)) { onDisk in
                guard let onDisk, try Self.cardFile(onDisk).text == card.readText else { throw ChangedSinceRead(id: card.id) }
            }
        }
        return Card(id: card.id, path: card.path, file: card.file, sources: sources)
    }

    /// Reads the card with this ID right before the write, changes it and writes it; when it changed in between
    /// (`ChangedSinceRead`), reads it again and redoes the change, up to 3 times. `nil` when the card is gone.
    @discardableResult
    public func update(_ id: CardID, _ change: (Card) -> Card) throws -> Card? {
        var attempt = 1
        while true {
            guard let path = Self.winners(in: folder)[id], let card = try read(path) else { return nil }
            do {
                return try write(change(card))
            } catch is ChangedSinceRead where attempt < 3 {
                attempt += 1
            }
        }
    }

    /// A new card in the top folder with the kind's starter sections, named by its title; a taken name gets
    /// " (2)", " (3)"…, never replacing a file (an iCloud placeholder counts as taken).
    public func create(kind: CardKind, title: String, inTopFolder topFolder: String) throws -> Card {
        let top = folder.url(of: topFolder)
        guard FolderPath(path: topFolder)?.depth == 1, FileManager.default.fileExists(atPath: top.path(percentEncoded: false))
        else { throw CocoaError(.fileNoSuchFile) }
        let id = CardID.random()
        let sections = kind.starterSections(topFolder: topFolder).compactMap { CardSections.section($0) }
        let file = CardFile.make(id: id, kind: kind, title: title, sections: sections)
        let base = CardFile.fileName(for: title)
        try FileManager.default.createDirectory(at: folder.cardsFolder, withIntermediateDirectories: true)
        for number in 1...999 {
            let name = number == 1 ? "\(base).md" : "\(base) (\(number)).md"
            let url = top.appending(path: name, directoryHint: .notDirectory)
            guard !FileMover.isTaken(url) else { continue }
            let path = topFolder + FolderPath.separator + name
            let sources = CardSources(id: id, file: path)
            try Coordinated.replace(folder.cardSourcesURL(for: id), with: try CardSources.encode(sources))
            do {
                try Coordinated.create(url, with: Data(file.text.utf8))
            } catch let error as CocoaError where error.code == .fileWriteFileExists {
                continue
            }
            return Card(id: id, path: path, file: file, sources: sources)
        }
        throw CocoaError(.fileWriteFileExists)
    }

    /// Renames the card's file in its folder (never replacing; a taken name gets " (2)") and points the companion
    /// at it. The `# ` heading is the caller's to change.
    public func rename(_ card: Card, to title: String) throws -> Card {
        let url = folder.url(of: card.path)
        let moved = try FileMover.move(url, to: url.deletingLastPathComponent().appending(path: "\(CardFile.fileName(for: title)).md", directoryHint: .notDirectory))
        let path = (card.path.components(separatedBy: FolderPath.separator).dropLast() + [moved.lastPathComponent]).joined(separator: FolderPath.separator)
        guard let renamed = try read(path) else { throw CocoaError(.fileReadNoSuchFile) }
        if renamed.sources.file == path { return renamed }
        return try write(renamed)
    }

    // MARK: Files

    struct Found {
        let path: String
        let url: URL
        let isPlaceholder: Bool
    }

    /// Every `.md` inside the top folders, down to 3 levels, by its real name; placeholders aren't read.
    static func scan(_ folder: DomFolder) -> [Found] {
        guard let tops = try? folder.folderNames() else { return [] }
        return tops.flatMap { scan(folder.url(of: $0), prefix: [$0]) }
    }

    private static func scan(_ url: URL, prefix: [String]) -> [Found] {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isPackageKey]
        guard let children = try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: Array(keys)) else { return [] }
        return children.flatMap { child -> [Found] in
            let values = try? child.resourceValues(forKeys: keys)
            if values?.isDirectory == true {
                guard values?.isPackage != true, !child.lastPathComponent.hasPrefix("."), prefix.count < FolderPath.maxDepth else { return [] }
                return scan(child, prefix: prefix + [child.lastPathComponent])
            }
            let placeholder = CloudPlaceholder.isPlaceholder(child)
            let real = placeholder ? CloudPlaceholder.realURL(for: child) : child
            guard real.pathExtension.lowercased() == "md", placeholder || !child.lastPathComponent.hasPrefix(".") else { return [] }
            let path = (prefix + [real.lastPathComponent]).joined(separator: FolderPath.separator)
            return [Found(path: path, url: real, isPlaceholder: placeholder)]
        }
    }

    /// What a card or companion file looked like on disk; `cards()` reads the same while these are the same.
    struct Stamp: Equatable, Sendable {
        let path: String
        let isPlaceholder: Bool
        let modified: Date?
        let hasConflicts: Bool
    }

    /// Every card file (as `scan` finds it) and companion, sorted.
    static func stamps(in folder: DomFolder) -> [Stamp] {
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .ubiquitousItemHasUnresolvedConflictsKey]
        func stamp(_ path: String, _ url: URL, isPlaceholder: Bool) -> Stamp {
            let values = try? url.resourceValues(forKeys: keys)
            return Stamp(
                path: path, isPlaceholder: isPlaceholder, modified: values?.contentModificationDate,
                hasConflicts: values?.ubiquitousItemHasUnresolvedConflicts == true
            )
        }
        let cards = scan(folder).map { found in
            stamp(found.path, found.isPlaceholder ? CloudPlaceholder.placeholderURL(for: found.url) : found.url, isPlaceholder: found.isPlaceholder)
        }
        let companionURLs = (try? FileManager.default.contentsOfDirectory(at: folder.cardsFolder, includingPropertiesForKeys: Array(keys))) ?? []
        let companions = companionURLs.map { stamp(".dom/cards/" + $0.lastPathComponent, $0, isPlaceholder: false) }
        return (cards + companions).sorted { $0.path < $1.path }
    }

    /// The card file for each ID. Of two files with one ID (a Finder duplicate, an iCloud " 2" copy) the one the
    /// companion names wins, else the oldest; the others are the owner's own files and are never written.
    static func winners(in folder: DomFolder) -> [CardID: String] {
        var byID: [CardID: [Found]] = [:]
        for found in scan(folder) where !found.isPlaceholder {
            guard let head = try? head(of: found.url), let id = CardFile(text: head).id else { continue }
            byID[id, default: []].append(found)
        }
        let named = byID.values.contains { $0.count > 1 } ? companionFiles(in: folder) : [:]
        var winners: [CardID: String] = [:]
        for (id, files) in byID {
            if files.count == 1 {
                winners[id] = files[0].path
            } else if let path = named[id], files.contains(where: { $0.path == path }) {
                winners[id] = path
            } else {
                winners[id] = files.min { (created($0.url), $0.path) < (created($1.url), $1.path) }!.path
            }
        }
        return winners
    }

    /// Each companion's `file`, by card ID; placeholders start downloading.
    static func companionFiles(in folder: DomFolder) -> [CardID: String] {
        guard let urls = try? FileManager.default.contentsOfDirectory(at: folder.cardsFolder, includingPropertiesForKeys: nil) else { return [:] }
        var files: [CardID: String] = [:]
        for url in urls {
            if CloudPlaceholder.isPlaceholder(url) {
                try? FileManager.default.startDownloadingUbiquitousItem(at: CloudPlaceholder.realURL(for: url))
                continue
            }
            guard url.pathExtension == "json", let data = try? Data(contentsOf: url),
                  let sources = try? CardSources.decode(data), let file = sources.file
            else { continue }
            files[sources.id] = file
        }
        return files
    }

    private static func created(_ url: URL) -> Date {
        (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantFuture
    }

    /// The first few KB, enough for the front matter.
    private static func head(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        return String(decoding: try handle.read(upToCount: 4096) ?? Data(), as: UTF8.self)
    }

    /// A card that isn't UTF-8 is never read or written, so none of its bytes are lost.
    private static func text(at url: URL) throws -> String {
        try cardFile(try Coordinated.read(url)).text
    }

    private static func cardFile(_ data: Data) throws -> CardFile {
        guard let text = String(data: data, encoding: .utf8) else { throw CocoaError(.fileReadInapplicableStringEncoding) }
        return CardFile(text: text)
    }
}

// MARK: Merging iCloud versions of a card

extension CardStore {
    /// Line by line, on the newest version: per section and label a value the owner typed (not in `wrote`) wins
    /// over Dom's, else the newest version's; lines, labels and sections only older versions have are added back.
    static func merge(_ versions: [(value: CardFile, modified: Date)], id: CardID, path: String, sources: CardSources?) -> CardFile {
        let sorted = versions.sorted { $0.modified < $1.modified }
        let cards = sorted.map { Card(id: id, path: path, file: $0.value, sources: sources) }
        var merged = cards.last!
        for slot in merged.slots {
            for field in slot.fields {
                let owners = cards.compactMap { $0.slot(slot.id)?.field(field.id) }.filter { $0.origin == .owner }
                if let owner = owners.last?.text, owner != field.text {
                    merged.file.setValue(owner, atLine: field.line)
                }
            }
        }
        let mergedLines = Set(merged.file.lines.map(CardFile.content))
        for older in cards.dropLast().reversed() {
            for slot in older.slots {
                let lines = (slot.file.line + 1..<slot.file.end).map { CardFile.content(older.file.lines[$0]) }
                    .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty && !mergedLines.contains($0) }
                if let target = merged.slot(slot.id) {
                    for line in lines {
                        if let (label, _) = CardFile.field(line), target.fields.contains(where: { $0.label.caseInsensitiveCompare(label) == .orderedSame }) { continue }
                        merged.file.addLine(line, toSectionAt: merged.slot(slot.id)!.file.line)
                    }
                } else if !mergedLines.contains("## \(slot.heading)") {
                    merged.file.addSection(slot.heading, labels: [])
                    let line = merged.file.sections.last!.line
                    for index in slot.file.line + 1..<slot.file.end {
                        let content = CardFile.content(older.file.lines[index])
                        if !content.trimmingCharacters(in: .whitespaces).isEmpty { merged.file.addLine(content, toSectionAt: line) }
                    }
                }
            }
        }
        return merged.file
    }
}

extension CardSources {
    static func isNewer(_ data: Data) -> Bool {
        guard let fields = try? JSONDecoder().decode(DetailsStore.Fields.self, from: data), case .integer(let schema)? = fields["schema"] else { return false }
        return schema > currentSchema
    }
}

extension DomFolder {
    /// A path inside the Dom folder (`Car/VW Golf.md`) as a URL.
    func url(of path: String) -> URL {
        path.components(separatedBy: FolderPath.separator).reduce(root) { $0.appending(path: $1) }
    }
}
