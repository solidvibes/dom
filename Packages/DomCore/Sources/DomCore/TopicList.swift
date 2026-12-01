import Foundation

/// The topics per area (`Car` → Insurance, Repairs & Service, …) and, for the employer area (`Work`), one topic list
/// shared by every employer folder under it. Places are worked out from this list plus the folders on disk.
/// A removed topic stays in `topics` with a dated tombstone, so merging an older copy can't bring it back;
/// listed = topics minus the ones whose latest removal is newer than their latest restore, ignoring case.
public struct TopicList: Equatable, Sendable {
    public static let currentSchema = 1

    /// Area (top folder) → its topics, removed ones included.
    public var topics: [String: [String]]
    /// The area whose folders are employers: `Work › <employer> › <topic>`.
    public var employerArea: String
    /// The topics inside each employer folder, removed ones included.
    public var workTopics: [String]
    /// Area → when its topics were removed and listed again.
    public var tombstones: [String: TopicTombstones]
    public var workTombstones: TopicTombstones

    public init(
        topics: [String: [String]], employerArea: String, workTopics: [String],
        tombstones: [String: TopicTombstones] = [:], workTombstones: TopicTombstones = TopicTombstones()
    ) {
        self.topics = topics
        self.employerArea = employerArea
        self.workTopics = workTopics
        self.tombstones = tombstones
        self.workTombstones = workTombstones
    }

    public static let starter = TopicList(
        topics: [
            "Car": ["Insurance", "Repairs & Service", "Tax & Fees", "Purchase & Leasing", "Fines"],
            "Apartment": ["Rent", "Energy", "Internet & Phone", "Insurance", "Building"],
            "Health": ["Insurance", "Bills", "Results & Prescriptions"],
            "Bank & Tax": ["Bank", "Tax", "Pension", "Insurance"],
        ],
        employerArea: "Work",
        workTopics: ["Payroll", "Contract", "Expenses", "Certificates"]
    )

    public func isEmployerArea(_ name: String) -> Bool {
        name.caseInsensitiveCompare(employerArea) == .orderedSame
    }

    /// The topics a folder directly inside `parent` is chosen from: an area's topics (none yet for an area not on
    /// the list), or the work topics inside `Work/<employer>`. `nil` where a folder isn't a topic: directly inside
    /// the employer area (an employer) or deeper down.
    public func topics(in parent: FolderPath) -> [String]? {
        switch parent.depth {
        case 1 where !isEmployerArea(parent.top): listed(ofArea: parent.top)
        case 2 where isEmployerArea(parent.top): listedWorkTopics
        default: nil
        }
    }

    /// The work topics minus the removed ones.
    public var listedWorkTopics: [String] {
        workTopics.filter { !workTombstones.isRemoved($0) }
    }

    private func listed(ofArea area: String) -> [String] {
        let gone = tombstonesKey(area).flatMap { tombstones[$0] } ?? TopicTombstones()
        return (areaKey(area).flatMap { topics[$0] } ?? []).filter { !gone.isRemoved($0) }
    }

    /// Every place a letter can go: each top folder on disk, its topics, and in the employer area each employer
    /// folder on disk with the work topics. A place need not exist yet; one that does is spelled as on disk.
    /// `folders` come from `DomFolder.folderPaths()`.
    public func places(in folders: [String]) -> [FolderPath] {
        var places: [FolderPath] = []
        func insert(_ path: FolderPath?) {
            guard let path = path?.matched(in: folders),
                  !places.contains(where: { $0.path.caseInsensitiveCompare(path.path) == .orderedSame })
            else { return }
            places.append(path)
        }
        for area in folders.compactMap(FolderPath.init(path:)) where area.depth == 1 {
            insert(area)
            if isEmployerArea(area.top) {
                for employer in folders.compactMap(FolderPath.init(path:)) where employer.depth == 2 && employer.top == area.top {
                    insert(employer)
                    listedWorkTopics.forEach { insert(employer.appending($0)) }
                }
            } else {
                (topics(in: area) ?? []).forEach { insert(area.appending($0)) }
            }
        }
        return places
    }

    public func isOnList(_ path: FolderPath, folders: [String]) -> Bool {
        let path = path.matched(in: folders)
        return places(in: folders).contains { $0.path.caseInsensitiveCompare(path.path) == .orderedSame }
    }

    /// A folder below a top folder that isn't a place: `Car/Kestrel`, `Car/Insurance/Kestrel`,
    /// `Work/Norvik GmbH/Misc`. A top folder, an employer folder and a removed topic's folder are never old.
    public func isOldFolder(_ path: FolderPath, folders: [String]) -> Bool {
        guard path.depth > 1, !(path.depth == 2 && isEmployerArea(path.top)), !isRemoved(path) else { return false }
        return !isOnList(path, folders: folders)
    }

    /// A folder at topic level whose name was removed from the list.
    func isRemoved(_ path: FolderPath) -> Bool {
        switch path.depth {
        case 2 where !isEmployerArea(path.top): tombstonesKey(path.top).flatMap { tombstones[$0] }?.isRemoved(path.name) ?? false
        case 3 where isEmployerArea(path.top): workTombstones.isRemoved(path.name)
        default: false
        }
    }

    /// Adds the folder's name to its area's topics (or the work topics) when it sits at topic level and isn't
    /// listed, lifting a removal. Returns whether anything changed.
    mutating func add(_ path: FolderPath, at date: Date) -> Bool {
        guard path.depth > 1 else { return false }
        let parent = path.prefix(path.depth - 1)
        guard topics(in: parent) != nil else { return false }
        return addTopic(path.name, to: parent.top, at: date)
    }

    /// Adds a topic by name to an area's topics, or to the work topics for the employer area, unless it is listed
    /// already, ignoring case; a removed one is listed again, dated `date`. Returns whether anything changed.
    mutating func addTopic(_ name: String, to area: String, at date: Date) -> Bool {
        if isEmployerArea(area) {
            let lifted = workTombstones.restore(name, at: date)
            guard !Self.has(workTopics, name) else { return lifted }
            workTopics.append(name)
            return true
        }
        let lifted = tombstonesKey(area).map { tombstones[$0, default: TopicTombstones()].restore(name, at: date) } ?? false
        let key = areaKey(area) ?? area
        guard !Self.has(topics[key] ?? [], name) else { return lifted }
        topics[key, default: []].append(name)
        return true
    }

    /// Stops listing a topic: a tombstone dated `date`, so a merge with an older copy keeps it removed. Its folder, if
    /// made, stays. Returns whether anything changed.
    mutating func removeTopic(_ name: String, from area: String, at date: Date) -> Bool {
        if isEmployerArea(area) {
            guard Self.has(listedWorkTopics, name) else { return false }
            workTombstones.remove(name, at: date)
            return true
        }
        guard Self.has(listed(ofArea: area), name) else { return false }
        tombstones[tombstonesKey(area) ?? areaKey(area) ?? area, default: TopicTombstones()].remove(name, at: date)
        return true
    }

    /// Lists `newName` and removes `oldName`: an add plus a tombstone, so a merge with an older copy can't bring the
    /// old name back. Returns whether anything changed.
    mutating func renameTopic(_ oldName: String, to newName: String, in area: String, at date: Date) -> Bool {
        let added = addTopic(newName, to: area, at: date)
        return removeTopic(oldName, from: area, at: date) || added
    }

    /// Moves an area's topics to its new name (and the employer area with it). Returns whether anything changed.
    mutating func renameArea(_ oldName: String, to newName: String) -> Bool {
        var changed = false
        if let key = areaKey(oldName), key != newName {
            let moved = topics.removeValue(forKey: key) ?? []
            topics[newName] = Self.union(topics[newName] ?? [], moved)
            changed = true
        }
        if let key = tombstonesKey(oldName), key != newName {
            let moved = tombstones.removeValue(forKey: key) ?? TopicTombstones()
            tombstones[newName, default: TopicTombstones()].formUnion(moved)
            changed = true
        }
        if isEmployerArea(oldName), employerArea != newName {
            employerArea = newName
            changed = true
        }
        return changed
    }

    /// Every topic either list has; per name the newest removal and the newest restore. The employer area stays this list's.
    mutating func formUnion(_ other: TopicList) {
        for (area, more) in other.topics {
            let key = areaKey(area) ?? area
            topics[key] = Self.union(topics[key] ?? [], more)
        }
        workTopics = Self.union(workTopics, other.workTopics)
        for (area, more) in other.tombstones {
            tombstones[tombstonesKey(area) ?? area, default: TopicTombstones()].formUnion(more)
        }
        workTombstones.formUnion(other.workTombstones)
    }

    private func areaKey(_ name: String) -> String? {
        topics.keys.first { $0.caseInsensitiveCompare(name) == .orderedSame }
    }

    private func tombstonesKey(_ name: String) -> String? {
        tombstones.keys.first { $0.caseInsensitiveCompare(name) == .orderedSame }
    }

    private static func has(_ list: [String], _ name: String) -> Bool {
        list.contains { $0.caseInsensitiveCompare(name) == .orderedSame }
    }

    private static func union(_ list: [String], _ more: [String]) -> [String] {
        more.reduce(into: list) { list, topic in
            if !list.contains(where: { $0.caseInsensitiveCompare(topic) == .orderedSame }) { list.append(topic) }
        }
    }
}

// MARK: - Tombstones

/// When each topic name was last removed and last listed again. A name is removed while its latest removal is newer
/// than its latest restore, so merging copies keeps the newest change per name. Names are matched ignoring case.
public struct TopicTombstones: Equatable, Sendable {
    public var removed: [String: Date]
    public var restored: [String: Date]

    public init(removed: [String: Date] = [:], restored: [String: Date] = [:]) {
        self.removed = removed
        self.restored = restored
    }

    public func isRemoved(_ name: String) -> Bool {
        guard let gone = Self.date(of: name, in: removed) else { return false }
        guard let back = Self.date(of: name, in: restored) else { return true }
        return gone > back
    }

    /// The names removed now, sorted.
    public var removedNames: [String] {
        removed.keys.filter(isRemoved).sorted()
    }

    mutating func remove(_ name: String, at date: Date) {
        Self.drop(name, from: &removed)
        Self.drop(name, from: &restored)
        removed[name] = date
    }

    /// Lifts a removal. Returns whether the name was removed.
    mutating func restore(_ name: String, at date: Date) -> Bool {
        guard isRemoved(name) else { return false }
        Self.drop(name, from: &removed)
        Self.drop(name, from: &restored)
        restored[name] = date
        return true
    }

    /// Per name, the newest removal and the newest restore of either.
    mutating func formUnion(_ other: TopicTombstones) {
        Self.keepNewest(other.removed, in: &removed)
        Self.keepNewest(other.restored, in: &restored)
    }

    private static func key(of name: String, in dates: [String: Date]) -> String? {
        dates.keys.first { $0.caseInsensitiveCompare(name) == .orderedSame }
    }

    private static func date(of name: String, in dates: [String: Date]) -> Date? {
        key(of: name, in: dates).flatMap { dates[$0] }
    }

    private static func drop(_ name: String, from dates: inout [String: Date]) {
        dates.keys.filter { $0.caseInsensitiveCompare(name) == .orderedSame }.forEach { dates[$0] = nil }
    }

    private static func keepNewest(_ more: [String: Date], in dates: inout [String: Date]) {
        for (name, date) in more {
            if let key = key(of: name, in: dates) {
                dates[key] = max(dates[key] ?? date, date)
            } else {
                dates[name] = date
            }
        }
    }
}

// MARK: - The file

extension TopicList {
    static let knownKeys: Set<String> = [
        "schema", "topics", "employerArea", "workTopics", "removed", "removedWorkTopics", "restored", "restoredWorkTopics",
    ]

    /// `nil` when the fields aren't a schema-1 list (broken, or a newer schema). A removal written as a plain list of
    /// names (the first shape) counts as made at an unknown, oldest time, so any restore beats it.
    init?(fields: DetailsStore.Fields) {
        guard case .integer(Int64(Self.currentSchema))? = fields["schema"], case .object(let areas)? = fields["topics"]
        else { return nil }
        var employerArea = "Work"
        if case .string(let name)? = fields["employerArea"], !name.isEmpty { employerArea = name }
        var tombstones: [String: TopicTombstones] = [:]
        if case .object(let removed)? = fields["removed"] {
            for (area, names) in removed { tombstones[area, default: TopicTombstones()].removed = Self.dates(names) }
        }
        if case .object(let restored)? = fields["restored"] {
            for (area, names) in restored { tombstones[area, default: TopicTombstones()].restored = Self.dates(names) }
        }
        self.init(
            topics: areas.mapValues(Self.strings), employerArea: employerArea, workTopics: fields["workTopics"].map(Self.strings) ?? [],
            tombstones: tombstones,
            workTombstones: TopicTombstones(
                removed: fields["removedWorkTopics"].map(Self.dates) ?? [:], restored: fields["restoredWorkTopics"].map(Self.dates) ?? [:]
            )
        )
    }

    /// Tombstone keys only when they hold a name, so a list never changed that way reads as before.
    var fields: DetailsStore.Fields {
        var fields: DetailsStore.Fields = [
            "schema": .integer(Int64(Self.currentSchema)),
            "topics": .object(topics.mapValues { .array($0.map(JSONValue.string)) }),
            "employerArea": .string(employerArea),
            "workTopics": .array(workTopics.map(JSONValue.string)),
        ]
        let removed = tombstones.filter { !$0.value.removed.isEmpty }
        if !removed.isEmpty { fields["removed"] = .object(removed.mapValues { Self.json($0.removed) }) }
        let restored = tombstones.filter { !$0.value.restored.isEmpty }
        if !restored.isEmpty { fields["restored"] = .object(restored.mapValues { Self.json($0.restored) }) }
        if !workTombstones.removed.isEmpty { fields["removedWorkTopics"] = Self.json(workTombstones.removed) }
        if !workTombstones.restored.isEmpty { fields["restoredWorkTopics"] = Self.json(workTombstones.restored) }
        return fields
    }

    static func isNewer(_ fields: DetailsStore.Fields) -> Bool {
        if case .integer(let schema)? = fields["schema"] { schema > currentSchema } else { false }
    }

    private static let dateStyle = Date.ISO8601FormatStyle(includingFractionalSeconds: true)

    private static func strings(_ value: JSONValue) -> [String] {
        guard case .array(let items) = value else { return [] }
        return items.compactMap { if case .string(let name) = $0 { name } else { nil } }
    }

    /// Name → date; a plain list of names, or a date that doesn't read, is the oldest time.
    private static func dates(_ value: JSONValue) -> [String: Date] {
        switch value {
        case .array: Dictionary(strings(value).map { ($0, Date.distantPast) }) { first, _ in first }
        case .object(let names):
            names.mapValues { value in
                guard case .string(let text) = value else { return .distantPast }
                return (try? Date(text, strategy: dateStyle)) ?? (try? Date(text, strategy: .iso8601)) ?? .distantPast
            }
        default: [:]
        }
    }

    private static func json(_ dates: [String: Date]) -> JSONValue {
        .object(dates.mapValues { .string($0.formatted(dateStyle)) })
    }
}

public enum TopicStoreError: Error, Equatable {
    /// The list isn't on this device yet (only iCloud's placeholder), or a newer version of it is still coming:
    /// writing now would replace it. Nothing was written.
    case waitingForICloud
    /// `topics.json` is from a newer Dom: read as the starter list, never rewritten.
    case newerSchema
}

/// Reads and writes `.dom/topics.json`: written whole and atomically, keeping keys Dom doesn't know. iCloud conflict
/// versions and `topics 2.json` siblings are merged: topics by union, and per name the newest removal and restore.
public struct TopicStore: Sendable {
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

    /// The list; the starter list when the file is missing, broken, newer or not downloaded yet.
    public func read() -> TopicList {
        load().list
    }

    /// Joins a folder Dom made to the list when it sits at topic level (`Car/<x>`, `Work/<employer>/<x>`) and isn't
    /// on it yet. Writes only when something changed.
    public func add(_ topic: FolderPath) throws {
        var loaded = load()
        guard loaded.list.add(topic, at: now()) else { return }
        try save(loaded)
    }

    /// Adds a topic to a top folder's list (the work topics for the employer area), from Settings. List only: its
    /// folder is made when a letter is filed into it. Returns the cleaned name; `nil` when the name can't be a folder.
    /// Writes only when it isn't on the list yet.
    @discardableResult
    public func addTopic(_ name: String, to area: String) throws -> String? {
        guard let cleaned = FolderPath.cleanName(name), let path = FolderPath([area, cleaned]) else { return nil }
        var loaded = load()
        guard loaded.list.addTopic(path.name, to: path.top, at: now()) else { return path.name }
        try save(loaded)
        return path.name
    }

    /// Stops listing a topic (a tombstone); its folder, if made, stays and is never an old folder.
    public func removeTopic(_ name: String, from area: String) throws {
        var loaded = load()
        guard loaded.list.removeTopic(name, from: area, at: now()) else { return }
        try save(loaded)
    }

    /// Lists `newName` and tombstones `oldName`. List only; `FolderEditor.renameTopic` also renames the folders.
    public func renameTopic(_ oldName: String, to newName: String, in area: String) throws {
        var loaded = load()
        guard loaded.list.renameTopic(oldName, to: newName, in: area, at: now()) else { return }
        try save(loaded)
    }

    /// Throws when a write now would fail: only iCloud's placeholder here, a newer version still coming, or a newer schema.
    public func checkWritable() throws {
        if let blocked = load().blocked { throw blocked }
    }

    /// A top folder was renamed: its topics move to the new name.
    public func renameArea(_ oldName: String, to newName: String) throws {
        var loaded = load()
        guard loaded.list.renameArea(oldName, to: newName) else { return }
        try save(loaded)
    }

    private struct Loaded {
        var list: TopicList
        var unknown: DetailsStore.Fields = [:]
        var blocked: TopicStoreError?
    }

    private func load() -> Loaded {
        let url = folder.topicsURL
        var loaded = Loaded(list: .starter)
        if FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) {
            do {
                if try !conflicts.mergeAndResolve(url, merge: Self.merge) { loaded.blocked = .waitingForICloud }
            } catch {
                return Loaded(list: .starter, blocked: .waitingForICloud)
            }
            guard let data = try? Coordinated.read(url) else { return Loaded(list: .starter, blocked: .waitingForICloud) }
            // A broken file reads as the starter list; the next change writes a whole new one.
            if let fields = try? JSONDecoder().decode(DetailsStore.Fields.self, from: data) {
                if TopicList.isNewer(fields) { return Loaded(list: .starter, blocked: .newerSchema) }
                loaded.list = TopicList(fields: fields) ?? .starter
                loaded.unknown = fields.filter { !TopicList.knownKeys.contains($0.key) }
            }
        } else if FileManager.default.fileExists(atPath: CloudPlaceholder.placeholderURL(for: url).path(percentEncoded: false)) {
            try? FileManager.default.startDownloadingUbiquitousItem(at: url)
            return Loaded(list: .starter, blocked: .waitingForICloud)
        }
        for sibling in siblings() {
            guard let data = try? Coordinated.read(sibling),
                  let fields = try? JSONDecoder().decode(DetailsStore.Fields.self, from: data),
                  let other = TopicList(fields: fields)
            else { continue }
            loaded.list.formUnion(other)
        }
        return loaded
    }

    private func save(_ loaded: Loaded) throws {
        if let blocked = loaded.blocked { throw blocked }
        try FileManager.default.createDirectory(at: folder.dataFolder, withIntermediateDirectories: true)
        let fields = loaded.unknown.merging(loaded.list.fields) { _, list in list }
        try Coordinated.replace(folder.topicsURL, with: try DetailsStore.encode(fields))
    }

    /// `topics 2.json`, `topics 3.json`: copies iCloud may keep when two devices made the file before syncing.
    /// Read and unioned in, never deleted.
    private func siblings() -> [URL] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.dataFolder.path(percentEncoded: false))) ?? []
        return names
            .filter { name in
                guard name.hasPrefix("topics "), name.hasSuffix(".json") else { return false }
                let number = name.dropFirst("topics ".count).dropLast(".json".count)
                return !number.isEmpty && number.allSatisfy(\.isNumber)
            }
            .sorted()
            .map { folder.dataFolder.appending(path: $0, directoryHint: .notDirectory) }
    }

    /// Conflict versions: keys Dom doesn't know newest wins, topics by union, per name the newest removal and restore.
    static func merge(_ versions: [(fields: DetailsStore.Fields, modified: Date)]) -> DetailsStore.Fields {
        let sorted = versions.sorted { $0.modified < $1.modified }
        var merged = DetailsStore.merge(sorted)
        let lists = sorted.compactMap { TopicList(fields: $0.fields) }
        guard var list = lists.last else { return merged }
        lists.forEach { list.formUnion($0) }
        merged.merge(list.fields) { _, list in list }
        return merged
    }
}
