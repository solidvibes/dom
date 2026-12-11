@testable import DomCore
import Foundation

// A frozen copy of 1.1.0's RuleStore (dom-oss main 9ff21e0), with its rule type, as the App Store build and the
// installed Dom Sorter read and write `.dom/rules.json`. Never change it to follow the new store: it stands for the
// older builds the new file must stay readable and safe for.

/// 1.1.0's rule: From or To, a name and a folder.
struct Rule110: Equatable, Sendable {
    enum Kind: String, Sendable {
        case from, to
    }

    var id: String
    var kind: Kind
    var name: String
    var folder: FolderPath

    init(id: String = UUID().uuidString, kind: Kind, name: String, folder: FolderPath) {
        self.id = id
        self.kind = kind
        self.name = SortingRule.cleanName(name)
        self.folder = folder
    }
}

/// Reads and writes `.dom/rules.json`: the owner's rules, in order. Written whole and atomically, keeping keys Dom
/// doesn't know. Each rule carries the date of its last change and a removed rule leaves a dated tombstone, so iCloud
/// conflict versions and `rules 2.json` copies merge by rule id: the newest version of each rule, in the newest file's
/// order, then rules only older files have; a rule whose tombstone is newer than its last change is dropped (a tie
/// keeps it). Copies are read, never deleted.
struct RuleStore110: Sendable {
    static let currentSchema = 1

    let folder: DomFolder
    let conflicts: ConflictVersions
    let now: @Sendable () -> Date

    init(folder: DomFolder, conflicts: ConflictVersions, now: @escaping @Sendable () -> Date = { Date() }) {
        self.folder = folder
        self.conflicts = conflicts
        self.now = now
    }

    /// The rules; none when the file is missing, broken, newer or not downloaded yet.
    func read() -> [Rule110] {
        load().entries.map(\.rule)
    }

    /// Adds the rule at the bottom.
    func add(_ rule: Rule110) throws {
        var loaded = load()
        loaded.entries.append(Entry(rule: rule, updated: now()))
        try save(loaded)
    }

    /// Adds the rule at the top, so it outranks every other rule: one write.
    func addAtTop(_ rule: Rule110) throws {
        var loaded = load()
        loaded.entries.insert(Entry(rule: rule, updated: now()), at: 0)
        try save(loaded)
    }

    /// Replaces the rule with the same id; nothing when there is none.
    func update(_ rule: Rule110) throws {
        var loaded = load()
        guard let index = loaded.entries.firstIndex(where: { $0.rule.id == rule.id }) else { return }
        loaded.entries[index].rule = rule
        loaded.entries[index].updated = now()
        try save(loaded)
    }

    /// Removes the rule and leaves a tombstone, so a copy that still has it can't bring it back.
    func remove(id: String) throws {
        var loaded = load()
        let count = loaded.entries.count
        loaded.entries.removeAll { $0.rule.id == id }
        guard loaded.entries.count != count else { return }
        loaded.removed[id] = now()
        try save(loaded)
    }

    /// Moves the rules at `offsets` to before `toOffset`, like a list's drag.
    func move(fromOffsets offsets: IndexSet, toOffset: Int) throws {
        var loaded = load()
        let date = now()
        let moving = offsets.filter { loaded.entries.indices.contains($0) }.map { index in
            var entry = loaded.entries[index]
            entry.updated = date
            return entry
        }
        guard !moving.isEmpty else { return }
        var rest = loaded.entries.enumerated().filter { !offsets.contains($0.offset) }.map(\.element)
        let at = min(max(0, toOffset - offsets.filter { $0 < toOffset }.count), rest.count)
        rest.insert(contentsOf: moving, at: at)
        guard rest.map(\.rule) != loaded.entries.map(\.rule) else { return }
        loaded.entries = rest
        try save(loaded)
    }

    /// A folder was renamed: rules into it or below it point at the new path. Writes only when something changed.
    func renameFolder(from old: FolderPath, to new: FolderPath) throws {
        var loaded = load()
        var changed = false
        let date = now()
        for index in loaded.entries.indices {
            let folder = loaded.entries[index].rule.folder
            guard folder.depth >= old.depth,
                  zip(folder.components, old.components).allSatisfy({ $0.caseInsensitiveCompare($1) == .orderedSame }),
                  let moved = FolderPath(new.components + folder.components.dropFirst(old.depth))
            else { continue }
            loaded.entries[index].rule.folder = moved
            loaded.entries[index].updated = date
            changed = true
        }
        guard changed else { return }
        try save(loaded)
    }

    // MARK: The file

    /// A rule, when it last changed (`nil`: before rules had dates, the oldest time) and the keys Dom doesn't know in
    /// its entry, kept on a write.
    private struct Entry {
        var rule: Rule110
        var updated: Date?
        var unknown: DetailsStore.Fields = [:]

        var changed: Date { updated ?? .distantPast }
    }

    /// One file's rules and tombstones (rule id → when it was removed).
    private struct Rules {
        var entries: [Entry] = []
        var removed: [String: Date] = [:]
    }

    private struct Loaded {
        var entries: [Entry] = []
        var removed: [String: Date] = [:]
        var unknown: DetailsStore.Fields = [:]
        var blocked: RuleStoreError?
    }

    static let knownKeys: Set<String> = ["schema", "rules", "removed"]
    static let knownEntryKeys: Set<String> = ["id", "kind", "name", "folder", "updated"]

    private func load() -> Loaded {
        let url = folder.rulesURL
        var loaded = Loaded()
        if exists(url) {
            // Read before resolving conflicts: a broken or newer file is left exactly as it is.
            guard let data = try? Coordinated.read(url) else { return Loaded(blocked: .waitingForICloud) }
            guard let fields = try? JSONDecoder().decode(DetailsStore.Fields.self, from: data) else { return Loaded(blocked: .broken) }
            if Self.isNewer(fields) { return Loaded(blocked: .newerSchema) }
            guard Self.rules(fields) != nil else { return Loaded(blocked: .broken) }
            do {
                if try !conflicts.mergeAndResolve(url, merge: Self.merge) { loaded.blocked = .waitingForICloud }
            } catch {
                return Loaded(blocked: .waitingForICloud)
            }
            guard let data = try? Coordinated.read(url),
                  let fields = try? JSONDecoder().decode(DetailsStore.Fields.self, from: data)
            else { return Loaded(blocked: .waitingForICloud) }
            if Self.isNewer(fields) { return Loaded(blocked: .newerSchema) }
            guard let rules = Self.rules(fields) else { return Loaded(blocked: .broken) }
            loaded.entries = rules.entries
            loaded.removed = rules.removed
            loaded.unknown = fields.filter { !Self.knownKeys.contains($0.key) }
        } else if exists(CloudPlaceholder.placeholderURL(for: url)) {
            try? FileManager.default.startDownloadingUbiquitousItem(at: url)
            return Loaded(blocked: .waitingForICloud)
        }
        let copies = siblings().compactMap { sibling -> (rules: Rules, modified: Date)? in
            guard let data = try? Coordinated.read(sibling),
                  let fields = try? JSONDecoder().decode(DetailsStore.Fields.self, from: data),
                  !Self.isNewer(fields), let rules = Self.rules(fields)
            else { return nil }
            return (rules, Self.modified(sibling))
        }
        let current = exists(url) ? [(rules: Rules(entries: loaded.entries, removed: loaded.removed), modified: Self.modified(url))] : []
        let merged = Self.mergeByID(current + copies)
        loaded.entries = merged.entries
        loaded.removed = merged.removed
        return loaded
    }

    private func save(_ loaded: Loaded) throws {
        if let blocked = loaded.blocked { throw blocked }
        try FileManager.default.createDirectory(at: folder.dataFolder, withIntermediateDirectories: true)
        try Coordinated.replace(folder.rulesURL, with: try DetailsStore.encode(Self.fields(Rules(entries: loaded.entries, removed: loaded.removed), unknown: loaded.unknown)))
    }

    /// `removed` only when it holds a tombstone, so a file without removals reads as before.
    private static func fields(_ rules: Rules, unknown: DetailsStore.Fields) -> DetailsStore.Fields {
        let entries = rules.entries.map { entry -> JSONValue in
            var known: DetailsStore.Fields = [
                "id": .string(entry.rule.id),
                "kind": .string(entry.rule.kind.rawValue),
                "name": .string(entry.rule.name),
                "folder": .string(entry.rule.folder.path),
            ]
            if let updated = entry.updated { known["updated"] = .string(updated.formatted(dateStyle)) }
            return .object(entry.unknown.merging(known) { _, known in known })
        }
        var known: DetailsStore.Fields = ["schema": .integer(Int64(currentSchema)), "rules": .array(entries)]
        if !rules.removed.isEmpty { known["removed"] = .object(rules.removed.mapValues { .string($0.formatted(dateStyle)) }) }
        return unknown.merging(known) { _, known in known }
    }

    /// `nil` when the fields aren't a schema-1 rules file. An entry that doesn't read is skipped; a date that doesn't
    /// read is the oldest time.
    private static func rules(_ fields: DetailsStore.Fields) -> Rules? {
        guard case .integer(Int64(currentSchema))? = fields["schema"], case .array(let items)? = fields["rules"] else { return nil }
        var removed: [String: Date] = [:]
        if case .object(let ids)? = fields["removed"] {
            for (id, value) in ids { removed[id] = date(value) ?? .distantPast }
        }
        let entries = items.compactMap { item -> Entry? in
            guard case .object(let entry) = item,
                  case .string(let id)? = entry["id"], !id.isEmpty,
                  case .string(let rawKind)? = entry["kind"], let kind = Rule110.Kind(rawValue: rawKind),
                  case .string(let name)? = entry["name"],
                  case .string(let path)? = entry["folder"], let folder = FolderPath(path: path)
            else { return nil }
            let rule = Rule110(id: id, kind: kind, name: name, folder: folder)
            guard !rule.name.isEmpty else { return nil }
            let updated = entry["updated"].map { date($0) ?? .distantPast }
            return Entry(rule: rule, updated: updated, unknown: entry.filter { !knownEntryKeys.contains($0.key) })
        }
        return Rules(entries: entries, removed: removed)
    }

    private static let dateStyle = Date.ISO8601FormatStyle(includingFractionalSeconds: true)

    private static func date(_ value: JSONValue) -> Date? {
        guard case .string(let text) = value else { return nil }
        return (try? Date(text, strategy: dateStyle)) ?? (try? Date(text, strategy: .iso8601))
    }

    private static func isNewer(_ fields: DetailsStore.Fields) -> Bool {
        if case .integer(let schema)? = fields["schema"] { schema > currentSchema } else { false }
    }

    /// Per id the newest tombstone and the newest version (by its last change; a tie goes to the newer file), in the
    /// order of the newest list, then ids only older lists have; a rule whose tombstone is newer than its last change
    /// is dropped.
    private static func mergeByID(_ lists: [(rules: Rules, modified: Date)]) -> Rules {
        let newestFirst = lists.sorted { $0.modified > $1.modified }
        var merged = Rules()
        for list in newestFirst {
            merged.removed.merge(list.rules.removed) { max($0, $1) }
            for entry in list.rules.entries {
                if let index = merged.entries.firstIndex(where: { $0.rule.id == entry.rule.id }) {
                    if entry.changed > merged.entries[index].changed { merged.entries[index] = entry }
                } else {
                    merged.entries.append(entry)
                }
            }
        }
        merged.entries.removeAll { entry in merged.removed[entry.rule.id].map { $0 > entry.changed } ?? false }
        return merged
    }

    /// Conflict versions: keys Dom doesn't know newest wins, rules merged by id with their tombstones.
    static func merge(_ versions: [(fields: DetailsStore.Fields, modified: Date)]) -> DetailsStore.Fields {
        let sorted = versions.sorted { $0.modified < $1.modified }
        let lists = sorted.compactMap { version in rules(version.fields).map { (rules: $0, modified: version.modified) } }
        guard !lists.isEmpty else { return DetailsStore.merge(sorted) }
        let unknown = DetailsStore.merge(sorted).filter { !knownKeys.contains($0.key) }
        return fields(mergeByID(lists), unknown: unknown)
    }

    /// `rules 2.json`, `rules 3.json`: copies iCloud may keep when two devices made the file before syncing.
    private func siblings() -> [URL] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.dataFolder.path(percentEncoded: false))) ?? []
        return names
            .filter { name in
                guard name.hasPrefix("rules "), name.hasSuffix(".json") else { return false }
                let number = name.dropFirst("rules ".count).dropLast(".json".count)
                return !number.isEmpty && number.allSatisfy(\.isNumber)
            }
            .sorted()
            .map { folder.dataFolder.appending(path: $0, directoryHint: .notDirectory) }
    }

    private static func modified(_ url: URL) -> Date {
        var url = url
        url.removeAllCachedResourceValues()
        return (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
    }

    private func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
    }
}
