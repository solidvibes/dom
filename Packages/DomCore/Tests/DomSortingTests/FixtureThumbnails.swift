import DomCore
import DomSorting
import Foundation
import Testing

/// Writes the UI-test fixture's thumbnails (`DomUITests/Fixture/Dom/.dom/thumbs/`) with `ThumbnailMaker`.
/// Run by hand after changing the fixture, with `thumbs/` emptied first so every picture is made again: `DOM_MAKE_FIXTURE_THUMBS=1 swift test --package-path Packages/DomCore --filter FixtureThumbnails`.
/// The needs-a-look scan is left without one, so the apps show the placeholder page.
struct FixtureThumbnails {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["DOM_MAKE_FIXTURE_THUMBS"] == "1"))
    func write() throws {
        let root = URL(filePath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "DomUITests/Fixture/Dom", directoryHint: .isDirectory)
        let folder = DomFolder(root: root)
        let letters = try DetailsStore(folder: folder).all().filter { $0.state != .needsLook }
        #expect(!letters.isEmpty)
        for details in letters {
            let pdf = root.appending(path: details.folder, directoryHint: .isDirectory)
                .appending(path: details.fileName, directoryHint: .notDirectory)
            #expect(try ThumbnailMaker.makeIfMissing(for: details.id, fromPDFAt: pdf, in: folder))
        }
    }
}
