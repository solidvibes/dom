import Foundation

public enum RuleStoreError: Error, Equatable {
    /// The rules aren't on this device yet (only iCloud's placeholder), or a newer version is still coming:
    /// writing now would replace it. Nothing was written.
    case waitingForICloud
    /// `rules.json` is from a newer Dom: read as no rules, never rewritten.
    case newerSchema
    /// `rules.json` doesn't read: read as no rules, never rewritten.
    case broken
}

/// Reads and writes `.dom/rules.json`, schema 1, with the owner's doors in two lists. `rules` holds simple doors (one
/// sender or addressee condition, no actions) in the shape 1.1.0 reads and applies; `doors` holds every other door, a
/// top-level key 1.1.0 keeps on its writes and never reads. A door is written in `rules` only when it is created or
/// edited simple while no folder above it has a door; it leaves `rules` at most once, with a new id and a tombstone
/// for the old one. A `doors` entry this build can't read is skipped and kept verbatim.
///
/// Written whole and atomically, keeping keys Dom doesn't know. Each door carries when it was made (`created`, back-
/// filled once for rules from before) and last changed (`updated`), and a removed door leaves a dated tombstone, so
/// iCloud conflict versions and `rules 2.json` copies merge both lists by id: the newest version of each door, in the
/// newest file's order, then doors only older files have; a door whose tombstone is newer than its last change is
/// dropped (a tie keeps it). Copies are read, never deleted.
public struct RuleStore: Sendable {
    public static let currentSchema = 1

    public let folder: DomFolder
    let conflicts: ConflictVersions
    let now: @Sendable () -> Date

    public init(folder: DomFolder) {
        self.init(folder: folder, conflicts: .iCloud)
    }

    init(folder: DomFolder, conflicts: ConflictVersions, now: @escaping @Sendable () -> Date = { Date() }) {
        self.folder = folder
        self.conflicts = conflicts
        self.now = now
    }

    /// The doors this build reads, in the order they were read; none when the file is missing, broken, newer or not downloaded yet.
    public func read() -> SortingRules {
        SortingRules(rules: load().entries.compactMap(\.door))
    }

    /// Adds the door, made now; `rules` when it is simple and no folder above it has a door, else `doors`.
    public func add(_ rule: SortingRule) throws {
        try add([rule])
    }

    /// Adds the doors in one write, made now, each placed as `add(_:)` places it, in order.
    public func add(_ rules: [SortingRule]) throws {
        var loaded = load()
        let date = now()
        for rule in rules {
            var door = rule
            door.created = date
            door.source = .owner
            let list: List = door.isSimple && !Self.doors(loaded).hasParentDoor(door) ? .rules : .doors
            loaded.entries.append(Entry(id: door.id, list: list, door: door, updated: date))
        }
        try save(loaded)
    }

    /// Replaces the door with the same id, keeping when it was made; nothing when there is none. A door in `rules` that
    /// is no longer simple, or now has a door above it, moves to `doors` under a new id, and the old id gets a
    /// tombstone. Returns the door's id after the change.
    @discardableResult
    public func update(_ rule: SortingRule) throws -> String? {
        var loaded = load()
        guard let index = loaded.entries.firstIndex(where: { $0.id == rule.id && $0.door != nil }) else { return nil }
        let date = now()
        var door = rule
        door.created = loaded.entries[index].door?.created ?? rule.created
        door.source = .owner
        let others = SortingRules(rules: Self.doors(loaded).rules.filter { $0.id != rule.id })
        if loaded.entries[index].list == .rules, !door.isSimple || others.hasParentDoor(door) {
            loaded.entries.remove(at: index)
            loaded.removed[rule.id] = date
            door.id = UUID().uuidString
            loaded.entries.append(Entry(id: door.id, list: .doors, door: door, updated: date))
        } else {
            loaded.entries[index].door = door
            loaded.entries[index].updated = date
        }
        try save(loaded)
        return door.id
    }

    /// Removes the door and leaves a tombstone, so a copy that still has it can't bring it back.
    public func remove(id: String) throws {
        var loaded = load()
        let count = loaded.entries.count
        loaded.entries.removeAll { $0.id == id && $0.door != nil }
        guard loaded.entries.count != count else { return }
        loaded.removed[id] = now()
        try save(loaded)
    }

    /// A folder was renamed: doors into it or below it point at the new path, each in its own list. Writes only when
    /// something changed.
    public func renameFolder(from old: FolderPath, to new: FolderPath) throws {
        var loaded = load()
        var changed = false
        let date = now()
        for index in loaded.entries.indices {
            guard let folder = loaded.entries[index].door?.folder,
                  folder.depth >= old.depth,
                  zip(folder.components, old.components).allSatisfy({ $0.caseInsensitiveCompare($1) == .orderedSame }),
                  let moved = FolderPath(new.components + folder.components.dropFirst(old.depth))
            else { continue }
            loaded.entries[index].door?.folder = moved
            loaded.entries[index].updated = date
            changed = true
        }
        guard changed else { return }
        try save(loaded)
    }

    // MARK: The file

    private enum List {
        case rules, doors
    }

    /// A door, the list it is in, when it last changed (`nil`: before rules had dates, the oldest time) and the keys Dom
    /// doesn't know in a `rules` entry, kept on a write. A `doors` entry this build can't read has no door and is kept
    /// as it was in `verbatim`.
    private struct Entry {
        var id: String
        var list: List
        var door: SortingRule?
        var updated: Date?
        var unknown: DetailsStore.Fields = [:]
        var verbatim: JSONValue?
        /// A `rules` entry without `created`, and its file's modification date, for the back-fill.
        var createdMissing = false
        var modified = Date.distantPast

        var changed: Date { updated ?? .distantPast }
    }

    /// One file's doors and tombstones (id → when it was removed), and whether this build wrote it.
    private struct Rules {
        var entries: [Entry] = []
        var removed: [String: Date] = [:]
        var written = false
    }

    private struct Loaded {
        var entries: [Entry] = []
        var removed: [String: Date] = [:]
        var unknown: DetailsStore.Fields = [:]
        var written = false
        var blocked: RuleStoreError?
    }

    private static func doors(_ loaded: Loaded) -> SortingRules {
        SortingRules(rules: loaded.entries.compactMap(\.door))
    }

    static let knownKeys: Set<String> = ["schema", "rules", "doors", "removed"]
    static let knownEntryKeys: Set<String> = ["id", "kind", "name", "folder", "updated", "created"]
    static let doorKeys: Set<String> = ["id", "created", "updated", "folder", "when", "then"]
    static let whenKeys: Set<String> = ["words", "number", "sender", "addressee", "type", "amount", "payment"]
    static let thenKeys: Set<String> = ["labels", "paid", "reminderOff", "asIs"]

    private func load() -> Loaded {
        let url = folder.rulesURL
        var loaded = Loaded()
        if exists(url) {
            // Read before resolving conflicts: a broken or newer file is left exactly as it is.
            guard let data = try? Coordinated.read(url) else { return Loaded(blocked: .waitingForICloud) }
            guard let fields = try? JSONDecoder().decode(DetailsStore.Fields.self, from: data) else { return Loaded(blocked: .broken) }
            if Self.isNewer(fields) { return Loaded(blocked: .newerSchema) }
            guard Self.rules(fields, modified: .distantPast) != nil else { return Loaded(blocked: .broken) }
            do {
                if try !conflicts.mergeAndResolve(url, merge: Self.merge) { loaded.blocked = .waitingForICloud }
            } catch {
                return Loaded(blocked: .waitingForICloud)
            }
            guard let data = try? Coordinated.read(url),
                  let fields = try? JSONDecoder().decode(DetailsStore.Fields.self, from: data)
            else { return Loaded(blocked: .waitingForICloud) }
            if Self.isNewer(fields) { return Loaded(blocked: .newerSchema) }
            guard let rules = Self.rules(fields, modified: Self.modified(url)) else { return Loaded(blocked: .broken) }
            loaded.entries = rules.entries
            loaded.removed = rules.removed
            loaded.written = rules.written
            loaded.unknown = fields.filter { !Self.knownKeys.contains($0.key) }
        } else if exists(CloudPlaceholder.placeholderURL(for: url)) {
            try? FileManager.default.startDownloadingUbiquitousItem(at: url)
            return Loaded(blocked: .waitingForICloud)
        }
        let copies = siblings().compactMap { sibling -> (rules: Rules, modified: Date)? in
            let modified = Self.modified(sibling)
            guard let data = try? Coordinated.read(sibling),
                  let fields = try? JSONDecoder().decode(DetailsStore.Fields.self, from: data),
                  !Self.isNewer(fields), let rules = Self.rules(fields, modified: modified)
            else { return nil }
            return (rules, modified)
        }
        let current = exists(url)
            ? [(rules: Rules(entries: loaded.entries, removed: loaded.removed, written: loaded.written), modified: Self.modified(url))] : []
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

    /// `rules` in rank order, so an older build's first match comes close; `doors` always, so a later read knows
    /// this build wrote the file; `removed` only when it holds a tombstone.
    private static func fields(_ rules: Rules, unknown: DetailsStore.Fields) -> DetailsStore.Fields {
        let readable = rules.entries.filter { $0.door != nil }.sorted { SortingRule.ranks($0.door!, before: $1.door!) }
        let simple = readable.filter { $0.list == .rules }.map(ruleEntry)
        let doors = readable.filter { $0.list == .doors }.map(doorEntry) + rules.entries.compactMap(\.verbatim)
        var known: DetailsStore.Fields = ["schema": .integer(Int64(currentSchema)), "rules": .array(simple), "doors": .array(doors)]
        if !rules.removed.isEmpty { known["removed"] = .object(rules.removed.mapValues { .string($0.formatted(dateStyle)) }) }
        return unknown.merging(known) { _, known in known }
    }

    private static func ruleEntry(_ entry: Entry) -> JSONValue {
        let door = entry.door!
        let (kind, name) = door.fromOrTo!
        var known: DetailsStore.Fields = [
            "id": .string(door.id), "kind": .string(kind.rawValue), "name": .string(name), "folder": .string(door.folder.path),
            "created": .string(door.created.formatted(dateStyle)),
        ]
        if let updated = entry.updated { known["updated"] = .string(updated.formatted(dateStyle)) }
        return .object(entry.unknown.merging(known) { _, known in known })
    }

    private static func doorEntry(_ entry: Entry) -> JSONValue {
        let door = entry.door!
        var when: DetailsStore.Fields = [:]
        when["words"] = door.when.words.map(JSONValue.string)
        when["number"] = door.when.number.map(JSONValue.string)
        when["sender"] = door.when.sender.map(JSONValue.string)
        when["addressee"] = door.when.addressee.map(JSONValue.string)
        when["type"] = door.when.type.map(JSONValue.string)
        when["amount"] = door.when.amount.map { bound in
            .object([bound.side.rawValue: .object(["minor": .integer(bound.amount.minor), "currency": .string(bound.amount.currency)])])
        }
        when["payment"] = door.when.payment.map { .string($0.rawValue) }
        var then: DetailsStore.Fields = [:]
        if !door.then.labels.isEmpty { then["labels"] = .array(door.then.labels.map(JSONValue.string)) }
        if door.then.paid { then["paid"] = .bool(true) }
        if door.then.reminderOff { then["reminderOff"] = .bool(true) }
        then["asIs"] = door.then.asIs.map { .object(["type": .string($0.type), "sender": .string($0.sender)]) }
        var fields: DetailsStore.Fields = [
            "id": .string(door.id), "created": .string(door.created.formatted(dateStyle)), "folder": .string(door.folder.path),
            "when": .object(when),
        ]
        if !then.isEmpty { fields["then"] = .object(then) }
        if let updated = entry.updated { fields["updated"] = .string(updated.formatted(dateStyle)) }
        return .object(fields)
    }

    /// `nil` when the fields aren't a schema-1 rules file. A `rules` entry that doesn't read is skipped; a `doors`
    /// entry that doesn't read is kept whole. A date that doesn't read is the oldest time. A `rules` entry without
    /// `created` is back-filled after the merge (`mergeByID`); a `doors` entry without it gets the file's date.
    private static func rules(_ fields: DetailsStore.Fields, modified: Date) -> Rules? {
        guard case .integer(Int64(currentSchema))? = fields["schema"], case .array(let items)? = fields["rules"] else { return nil }
        var doorItems: [JSONValue] = []
        if let doors = fields["doors"] {
            guard case .array(let list) = doors else { return nil }
            doorItems = list
        }
        var removed: [String: Date] = [:]
        if case .object(let ids)? = fields["removed"] {
            for (id, value) in ids { removed[id] = date(value) ?? .distantPast }
        }
        let written = fields["doors"] != nil || items.contains { if case .object(let entry) = $0 { entry["created"] != nil } else { false } }
        let simple = items.compactMap { item -> Entry? in
            guard case .object(let entry) = item,
                  case .string(let id)? = entry["id"], !id.isEmpty,
                  case .string(let rawKind)? = entry["kind"], let kind = SortingRule.Kind(rawValue: rawKind),
                  case .string(let name)? = entry["name"],
                  case .string(let path)? = entry["folder"], let folder = FolderPath(path: path)
            else { return nil }
            let created = entry["created"].flatMap(date)
            let rule = SortingRule(id: id, kind: kind, name: name, folder: folder, created: created ?? .distantPast)
            guard rule.fromOrTo?.name.isEmpty == false else { return nil }
            let updated = entry["updated"].map { date($0) ?? .distantPast }
            return Entry(
                id: id, list: .rules, door: rule, updated: updated, unknown: entry.filter { !knownEntryKeys.contains($0.key) },
                createdMissing: created == nil, modified: modified
            )
        }
        let doors = doorItems.map { item -> Entry in
            let entry: DetailsStore.Fields = if case .object(let entry) = item { entry } else { [:] }
            let id: String = if case .string(let id)? = entry["id"] { id } else { "" }
            let updated = entry["updated"].map { date($0) ?? .distantPast }
            guard let door = door(entry, modified: modified) else {
                return Entry(id: id, list: .doors, door: nil, updated: updated, verbatim: item)
            }
            return Entry(id: id, list: .doors, door: door, updated: updated)
        }
        return Rules(entries: simple + doors, removed: removed, written: written)
    }

    /// A `doors` entry, or `nil` when it has a key this build doesn't know or a value it can't read.
    private static func door(_ entry: DetailsStore.Fields, modified: Date) -> SortingRule? {
        guard Set(entry.keys).isSubset(of: doorKeys),
              case .string(let id)? = entry["id"], !id.isEmpty,
              case .string(let path)? = entry["folder"], let folder = FolderPath(path: path),
              case .object(let whenFields)? = entry["when"], Set(whenFields.keys).isSubset(of: whenKeys)
        else { return nil }
        var texts: [String: String] = [:]
        for key in ["words", "number", "sender", "addressee", "type"] {
            guard let value = whenFields[key] else { continue }
            guard case .string(let text) = value else { return nil }
            texts[key] = text
        }
        var amount: SortingRule.AmountBound?
        if let value = whenFields["amount"] {
            guard case .object(let sides) = value, sides.count == 1, let (key, bound) = sides.first,
                  let side = SortingRule.AmountBound.Side(rawValue: key),
                  case .object(let parts) = bound, Set(parts.keys) == ["minor", "currency"],
                  case .integer(let minor)? = parts["minor"], case .string(let currency)? = parts["currency"], !currency.isEmpty
            else { return nil }
            amount = SortingRule.AmountBound(side, Amount(minor: minor, currency: currency))
        }
        var payment: SortingRule.Payment?
        if let value = whenFields["payment"] {
            guard case .string(let raw) = value, let read = SortingRule.Payment(rawValue: raw) else { return nil }
            payment = read
        }
        let when = SortingRule.Conditions(
            words: texts["words"], number: texts["number"], sender: texts["sender"], addressee: texts["addressee"], type: texts["type"],
            amount: amount, payment: payment
        )
        guard when.isValid else { return nil }
        var then = SortingRule.Actions()
        if let value = entry["then"] {
            guard case .object(let thenFields) = value, Set(thenFields.keys).isSubset(of: thenKeys) else { return nil }
            if let labels = thenFields["labels"] {
                guard case .array(let items) = labels, items.count <= LabelRules.maxCount else { return nil }
                let names = items.compactMap { if case .string(let name) = $0 { name } else { nil } }
                guard names.count == items.count else { return nil }
                then.labels = names
            }
            for (key, path) in [("paid", \SortingRule.Actions.paid), ("reminderOff", \SortingRule.Actions.reminderOff)] {
                guard let value = thenFields[key] else { continue }
                guard case .bool(let flag) = value else { return nil }
                then[keyPath: path] = flag
            }
            if let value = thenFields["asIs"] {
                guard case .object(let parts) = value, Set(parts.keys) == ["type", "sender"],
                      case .string(let type)? = parts["type"], case .string(let sender)? = parts["sender"],
                      when.words != nil || when.number != nil
                else { return nil }
                then.asIs = SortingRule.Actions.AsIs(type: type, sender: sender)
            }
        }
        let created = entry["created"].flatMap(date) ?? modified
        return SortingRule(id: id, created: created, folder: folder, when: when, then: then)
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
    /// order of the newest list, then ids only older lists have; a door whose tombstone is newer than its last change
    /// is dropped. A `doors` entry without an id is kept only from the newest list.
    ///
    /// Then the back-fill of `created` for `rules` entries without it: the same id's `created` from another list (an
    /// older build's version may win without it); else, when no list was written by this build, the oldest time plus
    /// the entry's index in seconds, so today's order stays the last tie-break; otherwise its file's modification
    /// date, for an entry an older build added since.
    private static func mergeByID(_ lists: [(rules: Rules, modified: Date)]) -> Rules {
        let newestFirst = lists.sorted { $0.modified > $1.modified }
        var merged = Rules()
        var created: [String: Date] = [:]
        for (offset, list) in newestFirst.enumerated() {
            merged.written = merged.written || list.rules.written
            merged.removed.merge(list.rules.removed) { max($0, $1) }
            for entry in list.rules.entries {
                if entry.list == .rules, !entry.createdMissing, let door = entry.door, created[entry.id] == nil { created[entry.id] = door.created }
                if entry.id.isEmpty {
                    if offset == 0 { merged.entries.append(entry) }
                } else if let index = merged.entries.firstIndex(where: { $0.id == entry.id }) {
                    if entry.changed > merged.entries[index].changed { merged.entries[index] = entry }
                } else {
                    merged.entries.append(entry)
                }
            }
        }
        merged.entries.removeAll { entry in merged.removed[entry.id].map { $0 > entry.changed } ?? false }
        for (index, position) in merged.entries.indices.filter({ merged.entries[$0].list == .rules }).enumerated()
        where merged.entries[position].createdMissing {
            let entry = merged.entries[position]
            merged.entries[position].door?.created = created[entry.id] ?? (merged.written ? entry.modified : .distantPast + Double(index))
            merged.entries[position].createdMissing = false
        }
        return merged
    }

    /// Conflict versions: keys Dom doesn't know newest wins, both lists merged by id with their tombstones.
    static func merge(_ versions: [(fields: DetailsStore.Fields, modified: Date)]) -> DetailsStore.Fields {
        let sorted = versions.sorted { $0.modified < $1.modified }
        let lists = sorted.compactMap { version in rules(version.fields, modified: version.modified).map { (rules: $0, modified: version.modified) } }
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
