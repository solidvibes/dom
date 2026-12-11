@testable import DomCore
import Testing

struct FolderTreeTests {
    private static let folders = [
        "Apartment", "Apartment/Insurance", "Car", "Car/Claims", "Car/Insurance", "Car/Insurance/Policies",
        "Example Ventures", "Example Ventures/Registry & Legal", "Other",
    ]

    private static func tree(unmade: Set<String> = ["Example Ventures/Tax"], itemFolders: [String] = []) -> FolderTree {
        FolderTree(folders: folders, unmade: unmade, itemFolders: itemFolders)
    }

    private func titles(_ rows: [FolderTree.Row]) -> [String] {
        rows.map {
            switch $0 {
            case .folder(let node, _, _): node.path.display
            case .newFolder(let parent): "+ \(parent.display)"
            }
        }
    }

    @Test func foldedShowsOnlyTheTopFolders() {
        let rows = Self.tree().rows(open: [], allowsNew: false)
        #expect(titles(rows) == ["Apartment", "Car", "Example Ventures", "Other"])
    }

    @Test func openingShowsChildrenInPlaceThenNewFolder() {
        let rows = Self.tree().rows(open: ["Example Ventures"], allowsNew: true)
        #expect(titles(rows) == [
            "Apartment", "Car", "Example Ventures", "Example Ventures › Registry & Legal", "Example Ventures › Tax",
            "+ Example Ventures", "Other",
        ])
    }

    @Test func childrenAreOneLevelInsideOnDiskAndOnTheList() {
        #expect(Self.tree().children(of: nil).map(\.path.path) == ["Apartment", "Car", "Example Ventures", "Other"])
        #expect(Self.tree().children(of: FolderPath(path: "example ventures")).map(\.path.path) == [
            "Example Ventures/Registry & Legal", "Example Ventures/Tax",
        ])
        #expect(Self.tree().children(of: FolderPath(path: "Other")).isEmpty)
    }

    @Test func aFolderOpenedUnderAClosedParentStaysHidden() {
        let rows = Self.tree().rows(open: ["Car/Insurance"], allowsNew: false)
        #expect(titles(rows) == ["Apartment", "Car", "Example Ventures", "Other"])
    }

    @Test func aThirdLevelFolderHasNoNewFolderRowAndAnUnmadeOneNone() {
        let rows = Self.tree().rows(open: ["Car", "Car/Insurance", "Example Ventures"], allowsNew: true)
        let list = titles(rows)
        #expect(list.contains("Car › Insurance › Policies"))
        #expect(list.contains("+ Car › Insurance"), "A level 2 folder holds one more level")
        #expect(list.contains("+ Car"))
        #expect(!list.contains("+ Car › Insurance › Policies"))
        #expect(!list.contains("+ Example Ventures › Tax"))
    }

    @Test func forARuleThereAreNoNewFolderRowsAndEmptyFoldersDontOpen() {
        let rows = Self.tree().rows(open: ["Other", "Car"], allowsNew: false)
        #expect(!titles(rows).contains { $0.hasPrefix("+") })
        let other = rows.first { if case .folder(let node, _, _) = $0 { node.path.path == "Other" } else { false } }
        guard case .folder(_, let isOpen, let isExpandable)? = other else {
            Issue.record("Other is a folder row")
            return
        }
        #expect(!isOpen && !isExpandable)
    }

    @Test func anEmptyFolderOnDiskOpensToItsNewFolderRowWhenFiling() {
        let rows = Self.tree().rows(open: ["Other"], allowsNew: true)
        #expect(titles(rows).suffix(2) == ["Other", "+ Other"])
    }

    @Test func countsIncludeTheFoldersBelow() {
        let tree = Self.tree(itemFolders: ["Car", "Car/Insurance", "Car/Insurance", "Car/Insurance/Policies", "Other"])
        let counts = Dictionary(uniqueKeysWithValues: tree.nodes.map { ($0.path.path, $0.count) })
        #expect(counts["Car"] == 4)
        #expect(counts["Car/Insurance"] == 3)
        #expect(counts["Car/Insurance/Policies"] == 1)
        #expect(counts["Car/Claims"] == 0)
        #expect(counts["Other"] == 1)
    }

    @Test func aTopicNotMadeYetIsInTheTreeButNotMade() throws {
        let tax = try #require(Self.tree().nodes.first { $0.path.path == "Example Ventures/Tax" })
        #expect(!tax.isMade && !tax.canHoldNew)
    }

    @Test func ancestorsOfTheSuggestionStartOpen() throws {
        let path = try #require(FolderPath(path: "Example Ventures/Tax"))
        let deep = try #require(FolderPath(path: "Car/Insurance/Policies"))
        let top = try #require(FolderPath(path: "Other"))
        #expect(FolderTree.ancestors(of: [path, deep, top]) == ["Example Ventures", "Car", "Car/Insurance"])
    }

    @Test func typingFindsFullPathsInTreeOrder() {
        let found = Self.tree().found("insur").map(\.path.display)
        #expect(found == ["Apartment › Insurance", "Car › Insurance", "Car › Insurance › Policies"])
        #expect(Self.tree().found("car pol").map(\.path.display) == ["Car › Insurance › Policies"])
        #expect(Self.tree().found("registry legal").map(\.path.display) == ["Example Ventures › Registry & Legal"])
    }

    @Test func nothingFoundAndNothingTyped() {
        #expect(Self.tree().found("Garden").isEmpty)
        #expect(Self.tree().found("  ").isEmpty)
    }

    @Test func foldsCaseAndAccents() {
        #expect(FolderTree.words("Straße-Übersicht") == ["strasse", "ubersicht"])
    }
}
