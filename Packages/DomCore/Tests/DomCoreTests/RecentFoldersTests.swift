@testable import DomCore
import Foundation
import Testing

struct RecentFoldersTests {
    @Test func newestFirstAtMostFive() {
        var recent = RecentFolders()
        for path in ["A", "B", "C", "D", "E", "F"] {
            recent.remember(path)
        }
        #expect(recent.paths == ["F", "E", "D", "C", "B"])
    }

    @Test func eachFolderOnceIgnoringCase() {
        var recent = RecentFolders(["Car/Insurance", "Apartment"])
        recent.remember("car/insurance")
        #expect(recent.paths == ["car/insurance", "Apartment"])
        recent.remember("Apartment")
        #expect(recent.paths == ["Apartment", "car/insurance"])
    }

    @Test func followsRenames() {
        var recent = RecentFolders(["Car/Insurance/2026", "Car", "Apartment/Rent"])
        recent.rename([
            FolderRename(from: FolderPath(path: "car")!, to: FolderPath(path: "Vehicle")!),
            FolderRename(from: FolderPath(path: "Apartment/Rent")!, to: FolderPath(path: "Apartment/Rent & Fees")!),
        ])
        #expect(recent.paths == ["Vehicle/Insurance/2026", "Vehicle", "Apartment/Rent & Fees"])
    }
}
