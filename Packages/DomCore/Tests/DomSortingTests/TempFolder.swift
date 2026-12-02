import Foundation

final class TempFolder: Sendable {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory.appending(path: "DomTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }

    @discardableResult
    func file(_ name: String, _ text: String = "Made-up letter") throws -> URL {
        let file = url.appending(path: name, directoryHint: .notDirectory)
        try Data(text.utf8).write(to: file)
        return file
    }
}
