import CryptoKit
import Foundation

public enum ModelDownloadError: Error, Equatable {
    /// An address other than Hugging Face; nothing is fetched from it.
    case notAllowed
    case unreachable
    case badResponse(status: Int)
    /// A file came down with the wrong size or contents.
    case wrongFile
}

/// The built-in model's files in the app's own container: downloaded into a `.partial` folder, which becomes the model's
/// folder only once every file is there and checked. Only model files come down; nothing is sent.
public struct ModelFiles: Sendable {
    public let model: BuiltInModel
    public let root: URL

    public init(model: BuiltInModel, root: URL) {
        self.model = model
        self.root = root
    }

    /// `<root>/<repo>/<revision>`, the folder the runtime loads.
    public var folder: URL { repoFolder.appending(path: model.revision, directoryHint: .isDirectory) }
    var partial: URL { repoFolder.appending(path: "\(model.revision).partial", directoryHint: .isDirectory) }
    private var repoFolder: URL {
        root.appending(path: model.repo.replacingOccurrences(of: "/", with: "--"), directoryHint: .isDirectory)
    }

    /// Every file there with its size.
    public var isComplete: Bool {
        model.files.allSatisfy { Self.size(of: folder.appending(path: $0.name)) == $0.bytes }
    }

    /// Removes the model and any unfinished download; frees the space.
    public func remove() throws {
        let fileManager = FileManager.default
        if fileManager.fileExists(atPath: repoFolder.path(percentEncoded: false)) {
            try fileManager.removeItem(at: repoFolder)
        }
    }

    /// Fetches each file not yet in the `.partial` folder, checks it, then makes the folder the model's.
    /// Files finished before a cancel stay, so trying again fetches only the rest. Reports how much is done (0...1).
    public func download(progress: @escaping @Sendable (Double) async -> Void) async throws {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: partial, withIntermediateDirectories: true)
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let total = Double(model.bytes)
        var done: Int64 = 0
        for file in model.files {
            let target = partial.appending(path: file.name)
            if Self.size(of: target) != file.bytes {
                try? fileManager.removeItem(at: target)
                let doneBefore = done
                let fetched = try await fetch(model.url(of: file), session: session) { received in
                    await progress(Double(doneBefore + received) / total)
                }
                try Self.check(fetched, against: file)
                try fileManager.moveItem(at: fetched, to: target)
            }
            done += file.bytes
            await progress(Double(done) / total)
        }
        if fileManager.fileExists(atPath: folder.path(percentEncoded: false)) {
            try fileManager.removeItem(at: folder)
        }
        try fileManager.moveItem(at: partial, to: folder)
    }

    private func fetch(
        _ url: URL, session: URLSession, received: @escaping @Sendable (Int64) async -> Void
    ) async throws -> URL {
        guard BuiltInModel.isAllowedDownload(url) else { throw ModelDownloadError.notAllowed }
        let delegate = DownloadDelegate()
        let watcher = Task {
            while !Task.isCancelled {
                if let bytes = delegate.received { await received(bytes) }
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
        defer { watcher.cancel() }
        let location: URL
        let response: URLResponse
        do {
            (location, response) = try await session.download(for: URLRequest(url: url, timeoutInterval: 60), delegate: delegate)
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch is URLError {
            throw ModelDownloadError.unreachable
        }
        guard !delegate.refused else { throw ModelDownloadError.notAllowed }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw ModelDownloadError.badResponse(status: status) }
        // The system removes `location` when this returns; keep it next to the target.
        let kept = partial.appending(path: ".\(UUID().uuidString).download")
        try FileManager.default.moveItem(at: location, to: kept)
        return kept
    }

    static func check(_ url: URL, against file: BuiltInModel.File) throws {
        do {
            guard size(of: url) == file.bytes else { throw ModelDownloadError.wrongFile }
            if let expected = file.sha256, try sha256(of: url) != expected { throw ModelDownloadError.wrongFile }
        } catch {
            try? FileManager.default.removeItem(at: url)
            throw error
        }
    }

    static func sha256(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hash = SHA256()
        while let chunk = try handle.read(upToCount: 16 << 20), !chunk.isEmpty {
            hash.update(data: chunk)
        }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static func size(of url: URL) -> Int64? {
        (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init)
    }
}

/// Follows a redirect only to Hugging Face, and tells how much of the current file came down.
private final class DownloadDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var task: URLSessionTask?
    private var didRefuse = false

    var received: Int64? { lock.withLock { task.map(\.countOfBytesReceived) } }
    var refused: Bool { lock.withLock { didRefuse } }

    func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
        lock.withLock { self.task = task }
    }

    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest
    ) async -> URLRequest? {
        if let url = request.url, BuiltInModel.isAllowedDownload(url) { return request }
        lock.withLock { didRefuse = true }
        return nil
    }
}
