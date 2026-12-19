@testable import DomCore
import Foundation
import Testing

/// A temp Dom folder with made-up letters and their details.
final class DomFixture {
    static let billName = "2026-10-28 · Lichtwerke · Electricity bill · October.pdf"

    let temp: TempFolder
    let folder: DomFolder
    let store: DetailsStore

    init() throws {
        temp = try TempFolder()
        folder = DomFolder(root: temp.url.appending(path: "Dom", directoryHint: .isDirectory))
        try folder.setUp()
        store = DetailsStore(folder: folder)
    }

    func url(_ folderName: String, _ name: String) -> URL {
        folder.root.appending(path: folderName, directoryHint: .isDirectory).appending(path: name, directoryHint: .notDirectory)
    }

    func makeFolder(_ path: String) throws {
        try FileManager.default.createDirectory(at: folder.root.appending(path: path, directoryHint: .isDirectory), withIntermediateDirectories: true)
    }

    @discardableResult
    func file(_ folderName: String, _ name: String, _ text: String = "Made-up letter") throws -> URL {
        let url = url(folderName, name)
        try Data(text.utf8).write(to: url)
        return url
    }

    /// A document in `folderName`, with details written for it.
    @discardableResult
    func document(
        _ folderName: String, _ name: String, state: DocumentState = .ready, text: String = "Made-up electricity bill",
        suggested: String? = "Apartment"
    ) throws -> DocumentDetails {
        let url = try file(folderName, name, text)
        var details = DocumentDetails(
            id: try DocumentID.of(fileAt: url), state: state, folder: folderName, fileName: name,
            fileSize: Int64(text.utf8.count), originalFileName: "Scan.pdf", addedAt: Date(timeIntervalSince1970: 1_793_481_243)
        )
        details.sender = "Lichtwerke"
        details.type = "Electricity bill"
        details.subject = "October"
        details.documentDate = Day(year: 2026, month: 10, day: 28)
        details.suggestedFolder = suggested
        try store.write(details)
        return details
    }

    func names(in folderName: String) throws -> [String] {
        try temp.names(in: folder.root.appending(path: folderName, directoryHint: .isDirectory)).filter { !$0.hasPrefix(".") }
    }

    func library() throws -> Library {
        var library = Library(folder: folder)
        try library.refresh()
        return library
    }
}

struct LibraryTests {
    @Test func classifiesEveryFile() throws {
        let f = try DomFixture()
        try f.document("Inbox", DomFixture.billName)
        try f.document("Inbox", "Scan 1.pdf", state: .needsLook, text: "A made-up locked letter")
        try f.document("Inbox", "Scan 2.pdf", state: .reading, text: "A made-up letter being read")
        try f.file("Inbox", "Scan 3.pdf", "A made-up letter just scanned")
        try f.document("Car", "2026-09-01 · ADAC · Membership.pdf", state: .filed, text: "A made-up membership")
        try f.file("Car", "My own notes.pdf", "The owner's own made-up notes")

        let library = try f.library()
        let status = Dictionary(uniqueKeysWithValues: library.items.map { ($0.id, $0.status) })
        #expect(status == [
            "Inbox/\(DomFixture.billName)": .ready,
            "Inbox/Scan 1.pdf": .needsLook,
            "Inbox/Scan 2.pdf": .beingRead,
            "Inbox/Scan 3.pdf": .beingRead,
            "Car/2026-09-01 · ADAC · Membership.pdf": .filed,
            "Car/My own notes.pdf": .ownFile,
        ])
        #expect(library.count(.ready) == 1)
        #expect(library.count(.beingRead) == 2)
        #expect(library.count(.filed, in: "Car") == 1)
        #expect(library.inbox.count == 4)
        #expect(library.folderNames == ["Apartment", "Bank & Tax", "Car", "Health", "Other", "Work"])
        #expect(library.missing.isEmpty)
    }

    @Test func placeholdersAreListedByTheirRealName() throws {
        let f = try DomFixture()
        let details = try f.document("Inbox", DomFixture.billName)
        try FileManager.default.moveItem(at: f.url("Inbox", DomFixture.billName), to: f.url("Inbox", ".\(DomFixture.billName).icloud"))
        try f.file("Health", ".Lab results.pdf.icloud")
        try f.file("Health", ".DS_Store")

        let library = try f.library()
        let bill = try #require(library.inbox.first)
        #expect(library.inbox.count == 1)
        #expect(bill.fileName == DomFixture.billName)
        #expect(bill.url.path(percentEncoded: false).hasSuffix("/Dom/Inbox/\(DomFixture.billName)"))
        #expect(bill.isPlaceholder)
        #expect(bill.details?.id == details.id)
        #expect(library.items(in: "Health").map(\.fileName) == ["Lab results.pdf"])
        #expect(library.items(in: "Health").first?.status == .ownFile)
    }

    @Test func aDocumentMovedInFinderIsFoundByName() throws {
        let f = try DomFixture()
        let details = try f.document("Inbox", DomFixture.billName)
        try FileManager.default.moveItem(at: f.url("Inbox", DomFixture.billName), to: f.url("Apartment", DomFixture.billName))

        let library = try f.library()
        let item = try #require(library.items(in: "Apartment").first)
        #expect(item.details?.id == details.id)
        #expect(library.inbox.isEmpty)
        #expect(library.missing.isEmpty)
    }

    @Test func aDocumentRenamedElsewhereIsMissingAndItsFileIsNotClaimed() throws {
        let f = try DomFixture()
        let details = try f.document("Inbox", DomFixture.billName)
        try FileManager.default.moveItem(at: f.url("Inbox", DomFixture.billName), to: f.url("Apartment", "Power.pdf"))

        let library = try f.library()
        #expect(library.missing.map(\.id) == [details.id])
        #expect(library.items(in: "Apartment").first?.status == .ownFile)
    }

    @Test func oneFileIsClaimedByOneDetailsFile() throws {
        let f = try DomFixture()
        let read = try f.document("Inbox", "Scan.pdf")
        var stale = read
        stale.id = DocumentID(hex: String(repeating: "0e", count: 32))!
        stale.state = .reading
        stale.addedAt = read.addedAt.addingTimeInterval(60)
        try f.store.write(stale)

        let library = try f.library()
        #expect(library.inbox.first?.details?.id == read.id)
        #expect(library.missing.map(\.id) == [stale.id])
    }

    @Test func correctionsAreLaidOverTheDetailsAndFollowChanges() throws {
        let f = try DomFixture()
        var details = try f.document("Inbox", DomFixture.billName)
        details.amount = Amount(minor: 4130, currency: "EUR")
        try f.store.write(details)
        var library = try f.library()
        #expect(library.items.first?.details?.amount == Amount(minor: 4130, currency: "EUR"))
        #expect(library.corrections.isEmpty)

        let store = CorrectionStore(folder: f.folder)
        try store.set(.amount, to: Corrections.json(Amount(minor: 4915, currency: "EUR")), for: details.id)
        try library.refresh()
        #expect(library.items.first?.details?.amount == Amount(minor: 4915, currency: "EUR"))
        #expect(library.corrections[details.id]?.amount() == .value(Amount(minor: 4915, currency: "EUR")))
        #expect(try f.store.read(details.id)?.amount == Amount(minor: 4130, currency: "EUR"), "The details file is only changed by the apps' own write")

        try store.set(.amount, to: .null, for: details.id, at: Date.now.addingTimeInterval(5))
        try library.refresh()
        #expect(library.items.first?.details?.amount == nil)
    }

    @Test func refreshPicksUpChangedDetails() throws {
        let f = try DomFixture()
        var details = try f.document("Inbox", DomFixture.billName)
        var library = Library(folder: f.folder)
        try library.refresh()
        #expect(library.inbox.first?.status == .ready)

        details.state = .needsLook
        try f.store.write(details)
        try FileManager.default.setAttributes(
            [.modificationDate: Date().addingTimeInterval(5)], ofItemAtPath: f.folder.detailsURL(for: details.id).path(percentEncoded: false)
        )
        try library.refresh()
        #expect(library.inbox.first?.status == .needsLook)
    }

    @Test func listsSubfoldersDownToThreeLevels() throws {
        let f = try DomFixture()
        for path in ["Work/Norvik GmbH/Payroll/Old", "Inbox/Old", "Work/Tool.app"] { try f.makeFolder(path) }
        let payslip = try f.document("Work/Norvik GmbH/Payroll", "2026-10-31 · Norvik GmbH · Payslip.pdf", state: .filed, text: "A made-up payslip")
        try f.document("Work/Norvik GmbH", "2026-01-15 · Norvik GmbH · Contract.pdf", state: .filed, text: "A made-up contract")
        try f.file("Work", "My own CV.pdf", "The owner's own made-up CV")
        try f.file("Work/Norvik GmbH/Payroll/Old", "Too deep.pdf", "Made-up, too deep")
        try f.file("Inbox/Old", "Inside Inbox.pdf", "Made-up, in an Inbox subfolder")
        try f.file("Work/Tool.app", "Inside a package.pdf", "Made-up, in a package")

        let library = try f.library()
        #expect(library.folderPaths == [
            "Apartment", "Bank & Tax", "Car", "Health", "Other", "Work", "Work/Norvik GmbH", "Work/Norvik GmbH/Payroll",
        ])
        #expect(library.items.map(\.fileName).sorted() == [
            "2026-01-15 · Norvik GmbH · Contract.pdf", "2026-10-31 · Norvik GmbH · Payslip.pdf", "My own CV.pdf",
        ])
        #expect(library.items(in: "Work/Norvik GmbH/Payroll").first?.details?.id == payslip.id)
        #expect(library.items(in: "Work").map(\.fileName) == ["My own CV.pdf"])
        #expect(library.items(under: "Work").count == 3)
        #expect(library.items(under: "Work/Norvik GmbH").count == 2)
        #expect(library.items(under: "Work/Norvik").isEmpty)
        #expect(library.subfolders(of: "Work") == ["Work/Norvik GmbH"])
        #expect(library.subfolders(of: "Work/Norvik GmbH") == ["Work/Norvik GmbH/Payroll"])
        #expect(library.subfolders(of: "Car").isEmpty)
        #expect(library.missing.isEmpty)
    }

    @Test func aDocumentMovedBetweenSubfoldersIsFoundByName() throws {
        let f = try DomFixture()
        try f.makeFolder("Work/Norvik GmbH")
        let details = try f.document("Work", "2026-10-31 · Norvik GmbH · Payslip.pdf", state: .filed, text: "A made-up payslip")
        try FileManager.default.moveItem(
            at: f.url("Work", details.fileName), to: f.url("Work/Norvik GmbH", details.fileName)
        )
        let library = try f.library()
        #expect(library.items(in: "Work/Norvik GmbH").first?.details?.id == details.id)
        #expect(library.missing.isEmpty)
    }

    @Test func labelsInUseMostUsedFirst() throws {
        let f = try DomFixture()
        for (index, labels) in [["Payroll", "Norvik GmbH"], ["payroll"], ["Norvik GmbH", "Payroll"], ["Kestrel"]].enumerated() {
            var details = try f.document("Work", "Letter \(index).pdf", state: .filed, text: "Made-up letter \(index)")
            details.labels = labels
            try f.store.write(details)
        }
        #expect(try f.library().labelsInUse == [
            LabelUse(name: "Payroll", count: 3), LabelUse(name: "Norvik GmbH", count: 2), LabelUse(name: "Kestrel", count: 1),
        ])
    }

    @Test func readerStatusFile() throws {
        let f = try DomFixture()
        let now = Date(timeIntervalSince1970: 1_793_481_243)
        #expect(ReaderStatus(ReaderHeartbeat.read(in: f.folder), now: now) == .neverSeen)

        let heartbeat = ReaderHeartbeat(hostName: "Made-up MacBook", heartbeat: now, lastReadAt: now.addingTimeInterval(-60))
        try heartbeat.write(in: f.folder)
        let read = try #require(ReaderHeartbeat.read(in: f.folder))
        #expect(read == heartbeat)
        #expect(ReaderStatus(read, now: now.addingTimeInterval(29 * 60)) == .on(lastReadAt: now.addingTimeInterval(-60)))
        #expect(ReaderStatus(read, now: now.addingTimeInterval(31 * 60)) == .off(since: now))
        #expect(try f.library().items.allSatisfy { $0.details == nil })
    }

    @Test func cardFilesAreLeftOutAtEveryDepth() throws {
        let f = try DomFixture()
        let store = CardStore(folder: f.folder)
        let golf = try store.create(kind: .car, title: "VW Golf", inTopFolder: "Car")
        let bmw = try store.create(kind: .car, title: "BMW 320d", inTopFolder: "Car")
        let me = try store.create(kind: .person, title: "Me", inTopFolder: "Health")
        try f.makeFolder("Car/BMW/Papers")
        try FileManager.default.moveItem(at: f.folder.url(of: bmw.path), to: f.folder.url(of: "Car/BMW/Papers/BMW 320d.md"))
        var sources = try CardSources.decode(Data(contentsOf: f.folder.cardSourcesURL(for: me.id)))
        sources.file = "Health/Me.md"
        try CardSources.encode(sources).write(to: f.folder.cardSourcesURL(for: me.id))
        try FileManager.default.moveItem(at: f.folder.url(of: me.path), to: f.url("Health", ".Me.md.icloud"))
        try f.file("Car", "Notes.md", "# Notes\nInsurer: Kestrel\n")
        try f.file("Health", ".Plan.md.icloud")

        let library = try f.library()
        #expect(library.items(under: "Car").map(\.fileName) == ["Notes.md"])
        #expect(library.items(in: "Health").map(\.fileName) == ["Plan.md"])
        #expect(library.items(in: "Car").first?.status == .ownFile)
        #expect(!library.items.contains { $0.fileName == (golf.path as NSString).lastPathComponent })
    }
}
