import DomCore
import DomSorting
import Foundation
import Testing

struct FileReadinessTests {
    let readiness = FileReadiness(stabilityInterval: .milliseconds(300))

    @Test func localFileIsReady() async throws {
        let temp = try TempFolder()
        let file = try temp.file("Scan.pdf")
        #expect(await readiness.check([file]) == [.ready])
    }

    @Test func changingFileWaits() async throws {
        let temp = try TempFolder()
        let file = try temp.file("Scan.pdf")
        // Keeps writing until the check ends, so a late start on either side still lands inside its look.
        let writer = Task {
            while !Task.isCancelled {
                let handle = try FileHandle(forWritingTo: file)
                try handle.seekToEnd()
                try handle.write(contentsOf: Data(" more pages".utf8))
                try handle.close()
                try await Task.sleep(for: .milliseconds(50))
            }
        }
        let result = await readiness.check([file])
        writer.cancel()
        #expect(result == [.changing])
    }

    @Test func placeholderNames() {
        let stub = URL(filePath: "/Dom/Inbox/.Scan 31 Oct.pdf.icloud")
        #expect(CloudPlaceholder.isPlaceholder(stub))
        #expect(CloudPlaceholder.realURL(for: stub).lastPathComponent == "Scan 31 Oct.pdf")
        #expect(!CloudPlaceholder.isPlaceholder(URL(filePath: "/Dom/Inbox/Scan.pdf")))
        #expect(!CloudPlaceholder.isPlaceholder(URL(filePath: "/Dom/Inbox/.DS_Store")))
    }
}

struct IDCacheTests {
    @Test func hashesAgainOnlyWhenTheFileChanges() throws {
        let temp = try TempFolder()
        let file = try temp.file("Scan.pdf", "first")
        var cache = IDCache()
        let first = try cache.id(for: file)
        #expect(try cache.id(for: file) == first)
        try Data("second, longer".utf8).write(to: file)
        #expect(try cache.id(for: file) == DocumentID.of(fileAt: file))
        #expect(try cache.id(for: file) != first)
    }
}
