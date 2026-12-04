@testable import DomCore
import Foundation
import Testing

struct CoordinatedTests {
    struct Changed: Error {}

    @Test func aReplaceChecksWhatIsOnDiskInsideTheWrite() throws {
        let temp = try TempFolder()
        let url = try temp.file("card.md", "edited on the iPhone")

        #expect(throws: Changed.self) {
            try Coordinated.replace(url, with: Data("Dom's".utf8)) { onDisk in
                guard onDisk == Data("as read".utf8) else { throw Changed() }
            }
        }
        #expect(try String(contentsOf: url, encoding: .utf8) == "edited on the iPhone")

        try Coordinated.replace(url, with: Data("Dom's".utf8)) { onDisk in
            guard onDisk == Data("edited on the iPhone".utf8) else { throw Changed() }
        }
        #expect(try String(contentsOf: url, encoding: .utf8) == "Dom's")
    }

    @Test func aReplaceOfAMissingFileChecksNothingOnDisk() throws {
        let temp = try TempFolder()
        let url = temp.url.appending(path: "new.json")

        try Coordinated.replace(url, with: Data("{}".utf8)) { onDisk in
            guard onDisk == nil else { throw Changed() }
        }
        #expect(try String(contentsOf: url, encoding: .utf8) == "{}")
    }
}
