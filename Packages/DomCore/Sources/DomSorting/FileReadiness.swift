import DomCore
import Foundation

public enum Readiness: Equatable, Sendable {
    case ready
    /// Still in iCloud; the download was started.
    case downloading
    /// Size or modification date changed during the check: still being written.
    case changing
}

/// Is a file in Inbox fully downloaded and no longer being written?
public struct FileReadiness: Sendable {
    public let stabilityInterval: Duration

    public init(stabilityInterval: Duration = .seconds(5)) {
        self.stabilityInterval = stabilityInterval
    }

    /// Checks many files with one wait. A file that vanished or can't be checked counts as `.changing`.
    public func check(_ urls: [URL]) async -> [Readiness] {
        var results = [Readiness?](repeating: nil, count: urls.count)
        var before: [Int: Snapshot] = [:]
        for (index, url) in urls.enumerated() {
            do {
                if CloudPlaceholder.isPlaceholder(url) {
                    try FileManager.default.startDownloadingUbiquitousItem(at: CloudPlaceholder.realURL(for: url))
                    results[index] = .downloading
                    continue
                }
                let status = try url.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey]).ubiquitousItemDownloadingStatus
                if let status, status != .current {
                    try FileManager.default.startDownloadingUbiquitousItem(at: url)
                    results[index] = .downloading
                    continue
                }
                before[index] = try snapshot(url)
            } catch {
                results[index] = .changing
            }
        }
        if !before.isEmpty {
            try? await Task.sleep(for: stabilityInterval)
        }
        for (index, snapshot) in before {
            results[index] = (try? self.snapshot(urls[index])) == snapshot ? .ready : .changing
        }
        return results.map { $0 ?? .changing }
    }

    private struct Snapshot: Equatable {
        let size: Int?
        let modified: Date?
    }

    private func snapshot(_ url: URL) throws -> Snapshot {
        var url = url
        url.removeAllCachedResourceValues()
        let values = try url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        return Snapshot(size: values.fileSize, modified: values.contentModificationDate)
    }
}
