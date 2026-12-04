import Foundation

/// NSFileCoordinator with Swift errors, so iCloud sees Dom's reads, writes and moves.
enum Coordinated {
    static func read(_ url: URL) throws -> Data {
        var result: Result<Data, Error> = .failure(CocoaError(.fileReadUnknown))
        var coordinationError: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { url in
            result = Result { try Data(contentsOf: url) }
        }
        if let coordinationError { throw coordinationError }
        return try result.get()
    }

    static func write(_ url: URL, _ body: (URL) throws -> Void) throws {
        var result: Result<Void, Error> = .success(())
        var coordinationError: NSError?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &coordinationError) { url in
            result = Result { try body(url) }
        }
        if let coordinationError { throw coordinationError }
        try result.get()
    }

    static func delete(_ url: URL) throws {
        var result: Result<Void, Error> = .success(())
        var coordinationError: NSError?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forDeleting, error: &coordinationError) { url in
            result = Result { try FileManager.default.removeItem(at: url) }
        }
        if let coordinationError { throw coordinationError }
        try result.get()
    }

    static func move(_ source: URL, to destination: URL) throws {
        var result: Result<Void, Error> = .success(())
        var coordinationError: NSError?
        let coordinator = NSFileCoordinator()
        coordinator.coordinate(
            writingItemAt: source, options: .forMoving,
            writingItemAt: destination, options: .forReplacing,
            error: &coordinationError
        ) { source, destination in
            result = Result {
                coordinator.item(at: source, willMoveTo: destination)
                try FileManager.default.moveItem(at: source, to: destination)
                coordinator.item(at: source, didMoveTo: destination)
            }
        }
        if let coordinationError { throw coordinationError }
        try result.get()
    }
}

extension Coordinated {
    /// One new folder; fails when anything already has that name.
    static func createFolder(_ url: URL) throws {
        var result: Result<Void, Error> = .success(())
        var coordinationError: NSError?
        NSFileCoordinator().coordinate(writingItemAt: url, options: [], error: &coordinationError) { url in
            result = Result { try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false) }
        }
        if let coordinationError { throw coordinationError }
        try result.get()
    }
}

extension Coordinated {
    /// Fails rather than replace when `destination` exists.
    static func copy(_ source: URL, to destination: URL) throws {
        var result: Result<Void, Error> = .success(())
        var coordinationError: NSError?
        NSFileCoordinator().coordinate(
            readingItemAt: source, options: .withoutChanges,
            writingItemAt: destination, options: .forReplacing,
            error: &coordinationError
        ) { source, destination in
            result = Result { try FileManager.default.copyItem(at: source, to: destination) }
        }
        if let coordinationError { throw coordinationError }
        try result.get()
    }
}

extension Coordinated {
    /// Writes to a scratch file first, then swaps it in, so a reader never sees half a file.
    static func replace(_ url: URL, with data: Data) throws {
        try replace(url, with: data, ifOnDisk: { _ in })
    }

    /// `replace`, after `check` passed on what is on disk (`nil` when nothing is), inside the same coordinated write,
    /// so no other coordinated write (an iCloud edit) lands between the check and the swap. `check` throws to stop.
    static func replace(_ url: URL, with data: Data, ifOnDisk check: (Data?) throws -> Void) throws {
        let fileManager = FileManager.default
        let scratch = try fileManager.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: url.deletingLastPathComponent(), create: true
        )
        defer { try? fileManager.removeItem(at: scratch) }
        let temp = scratch.appending(path: url.lastPathComponent)
        try data.write(to: temp)
        try write(url) { target in
            let exists = fileManager.fileExists(atPath: target.path(percentEncoded: false))
            try check(exists ? try Data(contentsOf: target) : nil)
            if exists {
                _ = try fileManager.replaceItemAt(target, withItemAt: temp)
            } else {
                try fileManager.moveItem(at: temp, to: target)
            }
        }
    }
}

extension Coordinated {
    /// A new file; fails when anything already has that name, so it never replaces.
    static func create(_ url: URL, with data: Data) throws {
        var result: Result<Void, Error> = .success(())
        var coordinationError: NSError?
        NSFileCoordinator().coordinate(writingItemAt: url, options: [], error: &coordinationError) { url in
            result = Result { try data.write(to: url, options: .withoutOverwriting) }
        }
        if let coordinationError { throw coordinationError }
        try result.get()
    }
}
