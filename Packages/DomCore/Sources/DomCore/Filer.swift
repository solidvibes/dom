import Foundation

public enum FilerError: Error, Equatable {
    /// The owner's own file or one still being read: Dom never moves or renames it.
    case notADomDocument
    case noSuchFolder
    /// A folder Dom would make has a name longer than 40 characters.
    case folderNameTooLong
    /// Sort this folder: a file with the new name is already in the new place; the letter stays where it is.
    case nameTaken
}

/// One document filed: enough to put it back.
public struct Filing: Equatable, Sendable {
    public let id: DocumentID
    public let from: URL
    public let to: URL
    /// The folder path it was filed into, as written in its details.
    public let folder: String
    public let stateBefore: DocumentState
    public let folderBefore: String
    public let fileNameBefore: String
}

/// Files and renames Dom's own documents: coordinated moves that never replace (a clash becomes " (2)"; for an applied
/// Sort list the letter stays where it is).
/// Changes only `state`, `folder` and `fileName` in the details; creates a folder only when filing into it;
/// never deletes anything.
public struct Filer {
    public let folder: DomFolder
    private let store: DetailsStore

    public init(folder: DomFolder) {
        self.folder = folder
        store = DetailsStore(folder: folder)
    }

    /// Moves the document into `path` under its current name and marks it filed. The top folder must exist;
    /// missing folders below it are created first (as spelled on disk where a folder differs only in case).
    public func file(_ item: LibraryItem, in path: FolderPath) throws -> Filing {
        let details = try domDocument(item)
        let path = try place(path)
        try makeFolders(path)
        let target = path.url(in: folder).appending(path: item.fileName, directoryHint: .notDirectory)
        let moved = try FileMover.move(item.url, to: target)
        try update(details.id, fallback: details) {
            $0.state = .filed
            $0.folder = path.path
            $0.fileName = moved.lastPathComponent
        }
        #if os(macOS)
        if let suggested = details.suggestedFolder {
            try? SuggestionTag.remove(suggested, from: moved)
        }
        #endif
        return Filing(
            id: details.id, from: item.url, to: moved, folder: path.path,
            stateBefore: details.state, folderBefore: item.folder, fileNameBefore: item.fileName
        )
    }

    /// Files every ready document in Inbox into its suggested folder, where that folder exists or is a topic already
    /// on the list (made when its letter is filed). Never makes a folder for a new topic or employer, never files a letter
    /// that asks "Not for you?". One that can't be filed stays in Inbox; the result holds only those that moved, for `undo`.
    public func fileAllAsSuggested(_ items: [LibraryItem]) -> [Filing] {
        let existing = (try? folder.folderPaths()) ?? []
        let topics = TopicStore(folder: folder).read()
        return items
            .filter { $0.folder == DomFolder.inboxName && $0.status == .ready && $0.details?.forYou != .asking }
            .compactMap { item in
                guard let suggested = item.details?.suggestedFolder.flatMap(FolderPath.init(path:)),
                      existing.contains(suggested.matched(in: existing).path) || topics.isOnList(suggested, folders: existing)
                else { return nil }
                return try? file(item, in: suggested)
            }
    }

    /// Puts each document back where it was (never replacing) and restores its state. A folder made by the filing stays.
    public func undo(_ filings: [Filing]) throws {
        for filing in filings {
            // Changed since filing (renamed, moved, refiled): another file may now have that name, so leave it.
            guard let details = try store.read(filing.id), details.state == .filed,
                  details.folder == filing.folder,
                  details.fileName == filing.to.lastPathComponent
            else { continue }
            let back = try FileMover.move(filing.to, to: filing.from)
            try update(filing.id, fallback: details) {
                $0.state = filing.stateBefore
                $0.folder = filing.folderBefore
                $0.fileName = back.lastPathComponent
            }
            #if os(macOS)
            if filing.stateBefore == .ready, filing.folderBefore == DomFolder.inboxName, let suggested = details.suggestedFolder {
                try? SuggestionTag.add(suggested, to: back)
            }
            #endif
        }
    }

    /// Sort this folder: one coordinated move of a filed document to `path` under `name`, on the owner's Apply. Never
    /// replaces: when the name is taken there (a file or iCloud placeholder, ignoring case) it throws `nameTaken` and
    /// nothing moves, no folder is made. Changes only `folder` and `fileName`; the document stays filed. `undo` puts it back.
    public func renameAndMove(_ item: LibraryItem, to path: FolderPath, name: String) throws -> Filing {
        let details = try domDocument(item)
        guard details.state == .filed else { throw FilerError.notADomDocument }
        let path = try place(path)
        let targetFolder = path.url(in: folder)
        let samePlace = targetFolder.standardizedFileURL.path == item.url.deletingLastPathComponent().standardizedFileURL.path
        let ownName = samePlace && name.caseInsensitiveCompare(item.fileName) == .orderedSame
        if !ownName, FileMover.isTakenIgnoringCase(name, in: targetFolder) { throw FilerError.nameTaken }
        try makeFolders(path)
        let target = targetFolder.appending(path: name, directoryHint: .notDirectory)
        try Coordinated.move(item.url, to: target)
        try update(details.id, fallback: details) {
            $0.folder = path.path
            $0.fileName = name
        }
        return Filing(
            id: details.id, from: item.url, to: target, folder: path.path,
            stateBefore: details.state, folderBefore: item.folder, fileNameBefore: item.fileName
        )
    }

    /// The path as spelled on disk where a folder differs only in case; its top folder must exist.
    private func place(_ path: FolderPath) throws -> FolderPath {
        let existing = try folder.folderPaths()
        let path = path.matched(in: existing)
        guard existing.contains(path.top) else { throw FilerError.noSuchFolder }
        return path
    }

    /// Makes the folders below the top one that are missing.
    private func makeFolders(_ path: FolderPath) throws {
        let existing = try folder.folderPaths()
        let editor = FolderEditor(folder: folder)
        for depth in path.components.indices.dropFirst() {
            guard !existing.contains(path.prefix(depth + 1).path) else { continue }
            do {
                try editor.addSubfolder(path.components[depth], in: path.prefix(depth))
            } catch FolderEditorError.nameTooLong {
                throw FilerError.folderNameTooLong
            }
        }
    }

    /// Renames the document in its folder. Returns the name it got (" (2)" when taken).
    @discardableResult
    func rename(_ item: LibraryItem, to fileName: String) throws -> String {
        let details = try domDocument(item)
        let target = item.url.deletingLastPathComponent().appending(path: fileName, directoryHint: .notDirectory)
        let moved = try FileMover.move(item.url, to: target)
        try update(details.id, fallback: details) {
            $0.folder = item.folder
            $0.fileName = moved.lastPathComponent
        }
        return moved.lastPathComponent
    }

    private func domDocument(_ item: LibraryItem) throws -> DocumentDetails {
        guard let details = item.details, details.state != .reading else { throw FilerError.notADomDocument }
        return details
    }

    /// Re-reads the details just before writing, so fields other writers changed meanwhile are kept.
    private func update(_ id: DocumentID, fallback: DocumentDetails?, _ change: (inout DocumentDetails) -> Void) throws {
        guard var details = try store.read(id) ?? fallback else { return }
        change(&details)
        try store.write(details)
    }
}
