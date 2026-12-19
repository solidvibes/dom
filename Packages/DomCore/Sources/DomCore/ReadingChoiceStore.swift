import Foundation

public enum ReadingChoiceStoreError: Error, Equatable {
    /// Only iCloud's placeholder is here, or a newer version is still coming: writing now would replace it.
    case waitingForICloud
    /// `reading.json` is from a newer Dom: read as no choice, never rewritten.
    case newerSchema
    /// `reading.json` doesn't read: read as no choice, never rewritten.
    case broken
}

/// Reads and writes `.dom/reading.json`. Written whole and atomically, keeping keys Dom doesn't know and the value of
/// a known key this build reads as not set (a reader it doesn't know). iCloud conflict versions: the one changed last
/// wins, keeping every exclusion. A broken or newer file is never rewritten.
public struct ReadingChoiceStore: Sendable {
    public let folder: DomFolder
    let conflicts: ConflictVersions

    public init(folder: DomFolder) {
        self.init(folder: folder, conflicts: .iCloud)
    }

    init(folder: DomFolder, conflicts: ConflictVersions) {
        self.folder = folder
        self.conflicts = conflicts
    }

    /// `nil` when the file is missing, not downloaded yet, broken or newer.
    public func read() -> ReadingChoice? {
        guard case .success(let fields?) = load() else { return nil }
        return try? Self.choice(fields)
    }

    public func write(_ choice: ReadingChoice) throws {
        let existing = try load().get() ?? [:]
        try save(existing.merging(try Self.fields(choice)) { _, new in new })
    }

    /// Writes the choice only when no `reading.json` (nor its iCloud placeholder) is there, so another device's file is
    /// never replaced. Returns whether it was written.
    public func create(_ choice: ReadingChoice) throws -> Bool {
        let url = folder.readingChoiceURL
        let fileManager = FileManager.default
        guard !fileManager.fileExists(atPath: CloudPlaceholder.placeholderURL(for: url).path(percentEncoded: false)) else { return false }
        try fileManager.createDirectory(at: folder.dataFolder, withIntermediateDirectories: true)
        do {
            try Coordinated.create(url, with: try DetailsStore.encode(Self.fields(choice)))
        } catch CocoaError.fileWriteFileExists {
            return false
        }
        return true
    }

    /// Before a top folder is renamed: when it is on the list of folders online AIs may not read, the new name joins
    /// it, so the folder is never off the list. Throws only while the file is still coming from iCloud; a missing,
    /// broken or newer file means no online reading, so there is nothing to keep.
    public func addRenamed(from oldName: String, to newName: String) throws {
        guard var choice = try listed(oldName), !Self.lists(newName, choice) else { return }
        let index = choice.excludedFolders.firstIndex { $0.caseInsensitiveCompare(oldName) == .orderedSame } ?? choice.excludedFolders.endIndex
        choice.excludedFolders.insert(newName, at: index)
        try write(choice)
    }

    /// After the rename: the old name leaves the list. Health stays, so the health words keep applying until the person
    /// takes it off.
    public func removeRenamed(from oldName: String, to newName: String) throws {
        guard var choice = try listed(oldName), Self.lists(newName, choice),
              oldName.caseInsensitiveCompare(newName) != .orderedSame,
              oldName.caseInsensitiveCompare(OnlineGate.healthFolder) != .orderedSame
        else { return }
        choice.excludedFolders.removeAll { $0.caseInsensitiveCompare(oldName) == .orderedSame }
        try write(choice)
    }

    private func listed(_ name: String) throws -> ReadingChoice? {
        let fields: DetailsStore.Fields?
        switch load() {
        case .success(let read): fields = read
        case .failure(.waitingForICloud): throw ReadingChoiceStoreError.waitingForICloud
        case .failure: return nil
        }
        guard let fields, let choice = try? Self.choice(fields), Self.lists(name, choice) else { return nil }
        return choice
    }

    private static func fields(_ choice: ReadingChoice) throws -> DetailsStore.Fields {
        try JSONDecoder().decode(DetailsStore.Fields.self, from: JSONEncoder().encode(choice))
    }

    private static func lists(_ name: String, _ choice: ReadingChoice) -> Bool {
        choice.excludedFolders.contains { $0.caseInsensitiveCompare(name) == .orderedSame }
    }

    private static func choice(_ fields: DetailsStore.Fields) throws -> ReadingChoice {
        try JSONDecoder().decode(ReadingChoice.self, from: DetailsStore.encode(fields))
    }

    private func load() -> Result<DetailsStore.Fields?, ReadingChoiceStoreError> {
        let url = folder.readingChoiceURL
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: url.path(percentEncoded: false)) else {
            guard fileManager.fileExists(atPath: CloudPlaceholder.placeholderURL(for: url).path(percentEncoded: false)) else { return .success(nil) }
            try? fileManager.startDownloadingUbiquitousItem(at: url)
            return .failure(.waitingForICloud)
        }
        // Checked before resolving conflicts: a broken or newer file is left exactly as it is.
        if case .failure(let error) = Self.fields(at: url) { return .failure(error) }
        do {
            if try !conflicts.mergeAndResolve(url, merge: Self.newest) { return .failure(.waitingForICloud) }
        } catch {
            return .failure(.waitingForICloud)
        }
        return Self.fields(at: url).map(Optional.some)
    }

    private static func fields(at url: URL) -> Result<DetailsStore.Fields, ReadingChoiceStoreError> {
        guard let data = try? Coordinated.read(url) else { return .failure(.waitingForICloud) }
        guard let fields = try? JSONDecoder().decode(DetailsStore.Fields.self, from: data), (try? choice(fields)) != nil
        else { return .failure(.broken) }
        if case .integer(let schema)? = fields["schema"], schema > ReadingChoice.currentSchema { return .failure(.newerSchema) }
        return .success(fields)
    }

    /// The version changed last wins, but a folder excluded or Me papers kept offline in any version stays so, so a
    /// conflict never lets more go online.
    private static func newest(_ versions: [(fields: DetailsStore.Fields, modified: Date)]) -> DetailsStore.Fields {
        let byNewest = versions.sorted { $0.modified > $1.modified }
        guard var fields = byNewest.first?.fields else { return [:] }
        if case .integer(let schema)? = fields["schema"], schema > ReadingChoice.currentSchema { return fields }
        let choices = byNewest.compactMap { try? choice($0.fields) }
        guard !choices.isEmpty else { return fields }
        var excluded: [String] = []
        for name in choices.flatMap(\.excludedFolders) where !excluded.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) {
            excluded.append(name)
        }
        fields["excludedFolders"] = .array(excluded.map(JSONValue.string))
        fields["mePapersExcluded"] = .bool(choices.contains(where: \.mePapersExcluded))
        return fields
    }

    private func save(_ fields: DetailsStore.Fields) throws {
        try FileManager.default.createDirectory(at: folder.dataFolder, withIntermediateDirectories: true)
        try Coordinated.replace(folder.readingChoiceURL, with: try DetailsStore.encode(fields))
    }
}
