import DomCore
import Foundation
import Testing

struct DomFolderTests {
    @Test func firstRunCreatesAll() throws {
        let temp = try TempFolder()
        let dom = DomFolder(root: temp.url.appending(path: "Dom"))
        try dom.setUp()
        #expect(try temp.names(in: dom.root) == [".dom", "Apartment", "Bank & Tax", "Car", "Health", "Inbox", "Other", "Work"])
        #expect(try dom.folderNames() == ["Apartment", "Bank & Tax", "Car", "Health", "Other", "Work"])
    }

    @Test func aChosenFolderWithOnlyFilesGetsTheStarterFolders() throws {
        let temp = try TempFolder()
        let dom = DomFolder(root: temp.url)
        try temp.file("Scan 29 Nov 2026.pdf")
        try dom.setUp()
        #expect(try temp.names(in: dom.root) == [".dom", "Apartment", "Bank & Tax", "Car", "Health", "Inbox", "Other", "Scan 29 Nov 2026.pdf", "Work"])
    }

    @Test func aChosenFolderWithItsOwnFoldersGetsOnlyInbox() throws {
        let temp = try TempFolder()
        let dom = DomFolder(root: temp.url)
        try FileManager.default.createDirectory(at: dom.root.appending(path: "Insurance"), withIntermediateDirectories: true)
        try dom.setUp()
        #expect(try temp.names(in: dom.root) == [".dom", "Inbox", "Insurance"])
    }

    @Test func aPickedDomFolderIsUsedAsItIs() throws {
        let temp = try TempFolder()
        let dom = temp.url.appending(path: "Dom", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: dom, withIntermediateDirectories: true)
        #expect(try DomFolder.root(forPick: dom, name: "Dom", otherName: "Dom Test", inboxMeansOurs: true) == dom)
        #expect(try temp.names(in: dom).isEmpty)
    }

    @Test func aPickedFolderWithAnInboxIsUsedAsItIs() throws {
        let temp = try TempFolder()
        try FileManager.default.createDirectory(at: temp.url.appending(path: "Inbox"), withIntermediateDirectories: true)
        #expect(try DomFolder.root(forPick: temp.url, name: "Dom", otherName: "Dom Test", inboxMeansOurs: true) == temp.url)
    }

    @Test func anyOtherFolderGetsADomFolderInside() throws {
        let temp = try TempFolder()
        try temp.file("Tax 2025.pdf")
        let root = try DomFolder.root(forPick: temp.url, name: "Dom", otherName: "Dom Test", inboxMeansOurs: true)
        #expect(root.lastPathComponent == "Dom")
        #expect(try temp.names(in: temp.url) == ["Dom", "Tax 2025.pdf"])
        #expect(try DomFolder.root(forPick: temp.url, name: "Dom", otherName: "Dom Test", inboxMeansOurs: true) == root)
    }

    @Test func theOtherAppsFolderIsRefused() throws {
        let temp = try TempFolder()
        let test = temp.url.appending(path: "Dom Test", directoryHint: .isDirectory)
        let real = temp.url.appending(path: "Dom", directoryHint: .isDirectory)
        let renamed = temp.url.appending(path: "Papers", directoryHint: .isDirectory)
        for folder in [test, real, renamed.appending(path: "Inbox")] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        #expect(throws: DomFolder.PickError.otherAppsFolder) {
            try DomFolder.root(forPick: test, name: "Dom", otherName: "Dom Test", inboxMeansOurs: true)
        }
        #expect(throws: DomFolder.PickError.otherAppsFolder) {
            try DomFolder.root(forPick: real, name: "Dom Test", otherName: "Dom", inboxMeansOurs: false)
        }
        #expect(throws: DomFolder.PickError.otherAppsFolder) {
            try DomFolder.root(forPick: renamed, name: "Dom Test", otherName: "Dom", inboxMeansOurs: false)
        }
        #expect(try temp.names(in: real).isEmpty)
    }

    @Test func laterRunsOnlyBringBackInboxAndData() throws {
        let temp = try TempFolder()
        let dom = DomFolder(root: temp.url)
        try dom.setUp()
        try FileManager.default.removeItem(at: dom.inbox)
        try FileManager.default.removeItem(at: dom.dataFolder)
        try FileManager.default.removeItem(at: dom.root.appending(path: "Work"))
        try dom.setUp()
        #expect(try temp.names(in: dom.root) == [".dom", "Apartment", "Bank & Tax", "Car", "Health", "Inbox", "Other"])
    }

    @Test func renamedFolderIsNotRecreated() throws {
        let temp = try TempFolder()
        let dom = DomFolder(root: temp.url)
        try dom.setUp()
        try FileManager.default.moveItem(at: dom.root.appending(path: "Car"), to: dom.root.appending(path: "Vehicles"))
        try dom.setUp()
        #expect(try dom.folderNames() == ["Apartment", "Bank & Tax", "Health", "Other", "Vehicles", "Work"])
    }

    @Test func folderNamesIgnoreFilesAndHidden() throws {
        let temp = try TempFolder()
        let dom = DomFolder(root: temp.url)
        try dom.setUp()
        try temp.file("note.txt")
        try FileManager.default.createDirectory(at: dom.root.appending(path: ".hidden"), withIntermediateDirectories: true)
        #expect(try dom.folderNames() == ["Apartment", "Bank & Tax", "Car", "Health", "Other", "Work"])
    }

    @Test func folderPathsGoThreeLevelsDownAsATree() throws {
        let temp = try TempFolder()
        let dom = DomFolder(root: temp.url)
        try dom.setUp()
        for path in ["Work/Norvik GmbH/Payroll/Too deep", "Work/Acme", "Inbox/Old", "Work/.hidden", "Work/Tool.app", "Car/Leasing"] {
            try FileManager.default.createDirectory(at: dom.root.appending(path: path), withIntermediateDirectories: true)
        }
        try temp.file("note.txt", in: dom.root.appending(path: "Work"))
        #expect(try dom.folderPaths() == [
            "Apartment", "Bank & Tax", "Car", "Car/Leasing", "Health", "Other",
            "Work", "Work/Acme", "Work/Norvik GmbH", "Work/Norvik GmbH/Payroll",
        ])
        #expect(try dom.folderNames() == ["Apartment", "Bank & Tax", "Car", "Health", "Other", "Work"])
    }
}

struct DomFolderThumbnailTests {
    let id = DocumentID(hex: String(repeating: "3c", count: 32))!

    @Test func pathWriteReplaceAndRemove() throws {
        let temp = try TempFolder()
        let dom = DomFolder(root: temp.url)
        #expect(dom.thumbnailURL(for: id) == temp.url.appending(path: ".dom/thumbs/\(id.hex).jpg"))

        try dom.writeThumbnail(Data("first".utf8), for: id)
        try dom.writeThumbnail(Data("second".utf8), for: id)
        #expect(try Data(contentsOf: dom.thumbnailURL(for: id)) == Data("second".utf8))
        #expect(try dom.thumbnailIDs() == [id])

        try dom.removeThumbnail(for: id)
        #expect(!FileManager.default.fileExists(atPath: dom.thumbnailURL(for: id).path(percentEncoded: false)))
        try dom.removeThumbnail(for: id)
    }

    @Test func idsIgnoreOtherFiles() throws {
        let temp = try TempFolder()
        let dom = DomFolder(root: temp.url)
        try dom.writeThumbnail(Data("picture".utf8), for: id)
        try temp.file("notes.txt", in: dom.thumbnailsFolder)
        try temp.file("abc.jpg", in: dom.thumbnailsFolder)
        try temp.file("\(id.hex).png", in: dom.thumbnailsFolder)
        #expect(try dom.thumbnailIDs() == [id])
        #expect(try DomFolder(root: temp.url.appending(path: "Missing")).thumbnailIDs().isEmpty)
    }
}
