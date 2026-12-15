import Foundation
import OSLog

public enum FolderEditorError: Error, Equatable {
    case emptyName
    case nameTaken
    /// Inbox is where everything arrives; it can't be renamed or added again.
    case inbox
    case notFound
    /// A folder Dom makes has a name longer than 40 characters.
    case nameTooLong
    /// A subfolder would be more than 3 levels deep.
    case tooDeep
    /// A topic's folder couldn't be renamed; the ones already renamed went back and the list is as before.
    case renameUndone
    /// A topic's folder couldn't be renamed, and not every folder already renamed could go back.
    case renamePartlyUndone
}

/// A folder path changed by a rename: `Car/Insurance` → `Car/Car insurance`.
public struct FolderRename: Equatable, Sendable {
    public let from: FolderPath
    public let to: FolderPath

    public init(from: FolderPath, to: FolderPath) {
        self.from = from
        self.to = to
    }

    /// `path` at or below `from` (ignoring case) moved under `to`; `nil` when it isn't there. Parts below stay as stored.
    public func apply(to path: String) -> String? {
        let parts = path.components(separatedBy: FolderPath.separator)
        guard parts.count >= from.depth, zip(parts, from.components).allSatisfy({ $0.caseInsensitiveCompare($1) == .orderedSame })
        else { return nil }
        return (to.components + parts.dropFirst(from.depth)).joined(separator: FolderPath.separator)
    }
}

/// Adds and renames folders in the Dom folder. Never deletes one.
public struct FolderEditor {
    public let folder: DomFolder
    private let store: DetailsStore
    private let topics: TopicStore
    private let rules: RuleStore
    private let readingChoice: ReadingChoiceStore

    public init(folder: DomFolder) {
        self.folder = folder
        store = DetailsStore(folder: folder)
        topics = TopicStore(folder: folder)
        rules = RuleStore(folder: folder)
        readingChoice = ReadingChoiceStore(folder: folder)
    }

    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "DomCore", category: "topics")

    /// Returns the cleaned name the folder got.
    @discardableResult
    public func add(_ name: String) throws -> String {
        let name = try checked(name)
        guard !exists(name) else { throw FolderEditorError.nameTaken }
        try Coordinated.createFolder(url(of: name))
        return name
    }

    /// Makes one folder inside `parent`, at most 3 levels deep. Fails when anything there already has that name,
    /// in any case. Every subfolder Dom makes, also when filing into a new one, is made here. A folder at topic
    /// level joins the topic list; when that can't be written now the folder is still made (it stays an old folder).
    @discardableResult
    public func addSubfolder(_ name: String, in parent: FolderPath) throws -> FolderPath {
        guard parent.depth < FolderPath.maxDepth else { throw FolderEditorError.tooDeep }
        guard let cleaned = FolderPath.cleanName(name) else {
            throw FileNamer.clean(name).isEmpty ? FolderEditorError.emptyName : FolderEditorError.nameTooLong
        }
        guard let path = parent.appending(cleaned) else { throw FolderEditorError.emptyName }
        let parentURL = parent.url(in: folder)
        guard FileManager.default.fileExists(atPath: parentURL.path(percentEncoded: false)) else { throw FolderEditorError.notFound }
        let taken = try FileManager.default.contentsOfDirectory(atPath: parentURL.path(percentEncoded: false))
        guard !taken.contains(where: { $0.caseInsensitiveCompare(cleaned) == .orderedSame }) else { throw FolderEditorError.nameTaken }
        try Coordinated.createFolder(path.url(in: folder))
        do {
            try topics.add(path)
        } catch {
            Self.log.notice("topics: 1 join not written")
        }
        return path
    }

    /// Renames a top folder (a coordinated move that never replaces), moves its topics, rules and place on the list of
    /// folders online AIs may not read to the new name (that list first: the rename fails rather than leave the folder
    /// off it), and points the details of every document inside it or its subfolders at the new path. Ready letters in
    /// Inbox that suggested the old folder or one below it now suggest the new path (on the Mac their folder tag too).
    /// Returns the cleaned new name.
    @discardableResult
    public func rename(_ oldName: String, to newName: String) throws -> String {
        guard oldName != DomFolder.inboxName else { throw FolderEditorError.inbox }
        guard try folder.folderNames().contains(oldName) else { throw FolderEditorError.notFound }
        let newName = try checked(newName)
        guard newName != oldName else { return newName }
        // A change of case only ("car" → "Car") finds the same folder on a case-insensitive disk.
        guard !exists(newName) || newName.lowercased() == oldName.lowercased() else { throw FolderEditorError.nameTaken }
        try readingChoice.addRenamed(from: oldName, to: newName)
        try Coordinated.move(url(of: oldName), to: url(of: newName))
        do {
            try topics.renameArea(oldName, to: newName)
        } catch {
            Self.log.notice("topics: area rename not written")
        }
        if let old = FolderPath([oldName]), let new = FolderPath([newName]) {
            do {
                try rules.renameFolder(from: old, to: new)
            } catch {
                Self.log.notice("rules: 1 folder rename not written")
            }
        }
        do {
            try readingChoice.removeRenamed(from: oldName, to: newName)
        } catch {
            Self.log.notice("reading: 1 old folder name kept")
        }
        for var details in try store.all() {
            if let moved = Self.renamed(details.folder, from: oldName, to: newName) {
                details.folder = moved
            } else if details.folder == DomFolder.inboxName, details.state == .ready,
                      let oldSuggested = details.suggestedFolder,
                      let newSuggested = Self.renamed(oldSuggested, from: oldName, to: newName) {
                details.suggestedFolder = newSuggested
                #if os(macOS)
                let file = folder.inbox.appending(path: details.fileName, directoryHint: .notDirectory)
                if SuggestionTag.has(oldSuggested, file) {
                    try? SuggestionTag.remove(oldSuggested, from: file)
                    try? SuggestionTag.add(newSuggested, to: file)
                }
                #endif
            } else {
                continue
            }
            try store.write(details)
        }
        return newName
    }

    /// Renames a listed topic of `area` (for the employer area, the topic in every employer folder): the list gets the
    /// new name and a tombstone for the old one, then each made folder is moved (coordinated, never replacing).
    /// Checks first that the list can be written and that the new name is free in every folder that moves; then nothing
    /// has moved yet. If a move fails, the folders already moved go back (never replacing) and the list is renamed back.
    /// After the moves, details inside, ready Inbox suggestions (on the Mac their tags), and rules follow; those writes
    /// never undo the rename. Returns every path that changed, made or not, for the caller's own references.
    @discardableResult
    public func renameTopic(_ name: String, in area: String, to newName: String) throws -> [FolderRename] {
        guard let cleaned = FolderPath.cleanName(newName) else {
            throw FileNamer.clean(newName).isEmpty ? FolderEditorError.emptyName : FolderEditorError.nameTooLong
        }
        let list = topics.read()
        let isWork = list.isEmployerArea(area)
        let listed = isWork ? list.listedWorkTopics : FolderPath([area]).flatMap(list.topics(in:)) ?? []
        guard let old = listed.first(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) else { throw FolderEditorError.notFound }
        guard cleaned.caseInsensitiveCompare(old) != .orderedSame else { return [] }
        guard !listed.contains(where: { $0.caseInsensitiveCompare(cleaned) == .orderedSame }) else { throw FolderEditorError.nameTaken }
        try topics.checkWritable()

        let paths = try folder.folderPaths()
        let parents: [FolderPath] = isWork
            ? paths.compactMap(FolderPath.init(path:)).filter { $0.depth == 2 && $0.top.caseInsensitiveCompare(area) == .orderedSame }
            : FolderPath([area]).map { [$0.matched(in: paths)] } ?? []
        var renames: [FolderRename] = []
        var moves: [FolderRename] = []
        for parent in parents {
            guard let from = parent.appending(old)?.matched(in: paths), let to = parent.appending(cleaned) else { continue }
            renames.append(FolderRename(from: from, to: to))
            guard paths.contains(from.path) else { continue }
            // A file not downloaded yet shows only as iCloud's placeholder (`.Payslips.icloud`); it takes the name too.
            let placeholder = ".\(cleaned).icloud"
            let taken = try FileManager.default.contentsOfDirectory(atPath: parent.url(in: folder).path(percentEncoded: false))
            guard !taken.contains(where: { $0.caseInsensitiveCompare(cleaned) == .orderedSame || $0.caseInsensitiveCompare(placeholder) == .orderedSame })
            else { throw FolderEditorError.nameTaken }
            moves.append(FolderRename(from: from, to: to))
        }

        try topics.renameTopic(old, to: cleaned, in: area)
        var moved: [FolderRename] = []
        for move in moves {
            do {
                try Coordinated.move(move.from.url(in: folder), to: move.to.url(in: folder))
                moved.append(move)
            } catch {
                var stuck = 0
                for back in moved.reversed() {
                    do {
                        try Coordinated.move(back.to.url(in: folder), to: back.from.url(in: folder))
                    } catch {
                        stuck += 1
                    }
                }
                do {
                    try topics.renameTopic(cleaned, to: old, in: area)
                } catch {
                    Self.log.notice("topics: rename not undone in the list")
                }
                Self.log.notice("topics: rename undone, \(moved.count - stuck) moved back, \(stuck) stuck")
                throw stuck == 0 ? FolderEditorError.renameUndone : FolderEditorError.renamePartlyUndone
            }
        }

        var failed = 0
        for rename in renames {
            do {
                try rules.renameFolder(from: rename.from, to: rename.to)
            } catch {
                failed += 1
            }
        }
        if failed > 0 { Self.log.notice("rules: \(failed) folder renames not written") }
        failed = 0
        for var details in (try? store.all()) ?? [] {
            if let path = renames.lazy.compactMap({ $0.apply(to: details.folder) }).first {
                details.folder = path
            } else if details.folder == DomFolder.inboxName, details.state == .ready, let oldSuggested = details.suggestedFolder,
                      let newSuggested = renames.lazy.compactMap({ $0.apply(to: oldSuggested) }).first {
                details.suggestedFolder = newSuggested
                #if os(macOS)
                let file = folder.inbox.appending(path: details.fileName, directoryHint: .notDirectory)
                if SuggestionTag.has(oldSuggested, file) {
                    try? SuggestionTag.remove(oldSuggested, from: file)
                    try? SuggestionTag.add(newSuggested, to: file)
                }
                #endif
            } else {
                continue
            }
            do {
                try store.write(details)
            } catch {
                failed += 1
            }
        }
        if failed > 0 { Self.log.notice("details: \(failed) not pointed at a renamed topic") }
        return renames
    }

    /// `path` with its top folder `oldName` swapped for `newName`; `nil` when it isn't in that folder.
    private static func renamed(_ path: String, from oldName: String, to newName: String) -> String? {
        if path == oldName { return newName }
        guard path.hasPrefix(oldName + FolderPath.separator) else { return nil }
        return newName + path.dropFirst(oldName.count)
    }

    private func checked(_ name: String) throws -> String {
        let name = FileNamer.clean(name)
        guard !name.isEmpty else { throw FolderEditorError.emptyName }
        guard name.lowercased() != DomFolder.inboxName.lowercased() else { throw FolderEditorError.inbox }
        return name
    }

    private func url(of name: String) -> URL {
        folder.root.appending(path: name, directoryHint: .isDirectory)
    }

    private func exists(_ name: String) -> Bool {
        FileManager.default.fileExists(atPath: url(of: name).path(percentEncoded: false))
    }
}
