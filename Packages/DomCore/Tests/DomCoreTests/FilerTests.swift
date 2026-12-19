@testable import DomCore
import Foundation
import Testing

struct FilerTests {
    @Test func filingMovesTheFileAndUpdatesTheDetails() throws {
        let f = try DomFixture()
        let details = try f.document("Inbox", DomFixture.billName)
        try SuggestionTag.add("Apartment", to: f.url("Inbox", DomFixture.billName))
        let item = try #require(try f.library().inbox.first)

        let filing = try Filer(folder: f.folder).file(item, in: FolderPath(path: "Apartment")!)
        #expect(try f.names(in: "Inbox").isEmpty)
        #expect(try f.names(in: "Apartment") == [DomFixture.billName])
        let filed = try #require(try f.store.read(details.id))
        #expect(filed.state == .filed)
        #expect(filed.folder == "Apartment")
        #expect(filed.fileName == DomFixture.billName)
        #expect(filed.sender == details.sender)
        #expect(!SuggestionTag.has("Apartment", filing.to))
    }

    @Test func filingNeverReplaces() throws {
        let f = try DomFixture()
        try f.document("Inbox", DomFixture.billName)
        try f.file("Apartment", DomFixture.billName, "The owner's own made-up copy")
        let item = try #require(try f.library().inbox.first)

        let filing = try Filer(folder: f.folder).file(item, in: FolderPath(path: "Apartment")!)
        let copy = "2026-10-28 · Lichtwerke · Electricity bill · October (2).pdf"
        #expect(filing.to.lastPathComponent == copy)
        #expect(try f.names(in: "Apartment").sorted() == [DomFixture.billName, copy].sorted())
        #expect(try String(contentsOf: f.url("Apartment", DomFixture.billName), encoding: .utf8) == "The owner's own made-up copy")
        #expect(try f.store.read(filing.id)?.fileName == copy)
    }

    @Test func ownFilesAndFilesBeingReadAreNeverTouched() throws {
        let f = try DomFixture()
        try f.file("Inbox", "Scan.pdf")
        try f.document("Inbox", "Scan 2.pdf", state: .reading, text: "A made-up letter being read")
        try f.file("Car", "My own notes.pdf")
        let library = try f.library()
        let filer = Filer(folder: f.folder)

        for item in library.items {
            #expect(throws: FilerError.notADomDocument) { try filer.file(item, in: FolderPath(path: "Apartment")!) }
            #expect(throws: FilerError.notADomDocument) { try filer.rename(item, to: "Renamed.pdf") }
        }
        #expect(try f.names(in: "Inbox") == ["Scan 2.pdf", "Scan.pdf"])
        #expect(try f.names(in: "Car") == ["My own notes.pdf"])
        #expect(try f.names(in: "Apartment").isEmpty)
    }

    @Test func filingIntoAMissingFolderOrInboxFails() throws {
        let f = try DomFixture()
        try f.document("Inbox", DomFixture.billName)
        let item = try #require(try f.library().inbox.first)
        let filer = Filer(folder: f.folder)
        #expect(throws: FilerError.noSuchFolder) { try filer.file(item, in: FolderPath(path: "Garden")!) }
        #expect(FolderPath(path: "Inbox") == nil)
        #expect(try f.names(in: "Inbox") == [DomFixture.billName])
    }

    @Test func fileAllAsSuggestedThenUndo() throws {
        let f = try DomFixture()
        let bill = try f.document("Inbox", DomFixture.billName)
        let tax = try f.document(
            "Inbox", "2026-10-20 · Finanzamt · Notice · Tax 2025.pdf", text: "A made-up tax notice", suggested: "Bank & Tax"
        )
        try f.document("Inbox", "Scan.pdf", state: .needsLook, text: "A made-up locked letter")
        try f.document("Inbox", "Scan 2.pdf", text: "A made-up letter with no suggestion", suggested: nil)
        try f.document("Inbox", "Scan 3.pdf", text: "A made-up letter for a removed folder", suggested: "Garden")
        try SuggestionTag.add("Apartment", to: f.url("Inbox", DomFixture.billName))
        let before = try f.library()
        let filer = Filer(folder: f.folder)

        let filings = filer.fileAllAsSuggested(before.inbox)
        #expect(Set(filings.map(\.id)) == [bill.id, tax.id])
        #expect(try f.names(in: "Inbox") == ["Scan 2.pdf", "Scan 3.pdf", "Scan.pdf"])
        #expect(try f.names(in: "Apartment") == [DomFixture.billName])
        #expect(try f.names(in: "Bank & Tax") == ["2026-10-20 · Finanzamt · Notice · Tax 2025.pdf"])

        try filer.undo(filings)
        let after = try f.library()
        #expect(after.inbox.map(\.id) == before.inbox.map(\.id))
        #expect(after.inbox.map(\.status) == before.inbox.map(\.status))
        #expect(try f.store.read(bill.id)?.folder == "Inbox")
        #expect(try f.store.read(bill.id)?.state == .ready)
        #expect(SuggestionTag.has("Apartment", f.url("Inbox", DomFixture.billName)))
        #expect(try f.names(in: "Apartment").isEmpty)
    }

    @Test func fileAllSkipsALetterThatAsksNotForYou() throws {
        let f = try DomFixture()
        var asking = try f.document("Inbox", DomFixture.billName)
        asking.forYou = .asking
        try f.store.write(asking)
        var notMine = try f.document("Inbox", "Scan.pdf", text: "A made-up letter for Jamie Muster", suggested: "Apartment")
        notMine.forYou = .no
        try f.store.write(notMine)

        let filings = Filer(folder: f.folder).fileAllAsSuggested(try f.library().inbox)
        #expect(filings.map(\.id) == [notMine.id])
        #expect(try f.names(in: "Inbox") == [DomFixture.billName])
    }

    @Test func fileAllMakesTheFolderOfAListedTopicButNeverANewTopicOrEmployer() throws {
        let f = try DomFixture()
        try f.makeFolder("Work/Norvik GmbH")
        let listed = try f.document("Inbox", DomFixture.billName, text: "A made-up car letter", suggested: "Car/Insurance")
        let work = try f.document(
            "Inbox", Self.payslipName, text: "A made-up payslip", suggested: "Work/Norvik GmbH/Payroll"
        )
        let topic = try f.document("Inbox", "Scan.pdf", text: "A made-up parking letter", suggested: "Car/Parking")
        let employer = try f.document("Inbox", "Scan 2.pdf", text: "A made-up letter for a new employer", suggested: "Work/Acme")
        let newEmployerTopic = try f.document(
            "Inbox", "Scan 3.pdf", text: "A made-up payslip for a new employer", suggested: "Work/Acme/Payroll"
        )
        let before = try f.library()
        let filer = Filer(folder: f.folder)

        let filings = filer.fileAllAsSuggested(before.inbox)
        #expect(Set(filings.map(\.id)) == [listed.id, work.id])
        #expect(try f.names(in: "Car/Insurance") == [DomFixture.billName])
        #expect(try f.names(in: "Work/Norvik GmbH/Payroll") == [Self.payslipName])
        let paths = try f.folder.folderPaths()
        #expect(!paths.contains("Car/Parking") && !paths.contains("Work/Acme"))
        for id in [topic.id, employer.id, newEmployerTopic.id] {
            #expect(try f.store.read(id)?.state == .ready)
        }

        try filer.undo(filings)
        #expect(try f.library().inbox.count == before.inbox.count)
    }

    @Test func undoNeverReplacesEither() throws {
        let f = try DomFixture()
        try f.document("Inbox", DomFixture.billName)
        let filer = Filer(folder: f.folder)
        let filing = try filer.file(try #require(try f.library().inbox.first), in: FolderPath(path: "Apartment")!)
        try f.file("Inbox", DomFixture.billName, "A new made-up scan with the same name")

        try filer.undo([filing])
        let back = "2026-10-28 · Lichtwerke · Electricity bill · October (2).pdf"
        #expect(try f.names(in: "Inbox").sorted() == [DomFixture.billName, back].sorted())
        #expect(try String(contentsOf: f.url("Inbox", DomFixture.billName), encoding: .utf8) == "A new made-up scan with the same name")
        #expect(try f.store.read(filing.id)?.fileName == back)
    }

    @Test func undoLeavesADocumentChangedSinceFiling() throws {
        let f = try DomFixture()
        try f.document("Inbox", DomFixture.billName)
        let filer = Filer(folder: f.folder)
        let filing = try filer.file(try #require(try f.library().inbox.first), in: FolderPath(path: "Apartment")!)
        try filer.rename(try #require(try f.library().items(in: "Apartment").first), to: "Power October.pdf")
        try f.file("Apartment", DomFixture.billName, "The owner's own made-up file")

        try filer.undo([filing])
        #expect(try f.names(in: "Inbox").isEmpty)
        #expect(try f.names(in: "Apartment").sorted() == [DomFixture.billName, "Power October.pdf"].sorted())
        #expect(try f.store.read(filing.id)?.fileName == "Power October.pdf")
        #expect(try f.store.read(filing.id)?.state == .filed)
    }

    @Test func filingKeepsFieldsAnotherWriterChanged() throws {
        let f = try DomFixture()
        var details = try f.document("Inbox", DomFixture.billName)
        let item = try #require(try f.library().inbox.first)
        details.done.tagged = true
        details.paperCopy = PaperCopy(status: .toPutAway)
        try f.store.write(details)

        _ = try Filer(folder: f.folder).file(item, in: FolderPath(path: "Apartment")!)
        let filed = try #require(try f.store.read(details.id))
        #expect(filed.done.tagged)
        #expect(filed.paperCopy == PaperCopy(status: .toPutAway))
    }

    static let payslipName = "2026-10-31 · Norvik GmbH · Payslip · October.pdf"

    @Test func filingIntoANewSubfolderCreatesItAndUndoLeavesIt() throws {
        let f = try DomFixture()
        let details = try f.document("Inbox", Self.payslipName, text: "A made-up payslip", suggested: "Work/Norvik GmbH")
        try SuggestionTag.add("Work/Norvik GmbH", to: f.url("Inbox", Self.payslipName))
        #expect(SuggestionTag.has("Work/Norvik GmbH", f.url("Inbox", Self.payslipName)))
        let filer = Filer(folder: f.folder)

        let filing = try filer.file(try #require(try f.library().inbox.first), in: try #require(FolderPath(path: "Work/Norvik GmbH")))
        #expect(try f.names(in: "Work/Norvik GmbH") == [Self.payslipName])
        #expect(try f.store.read(details.id)?.folder == "Work/Norvik GmbH")
        #expect(try f.library().items(in: "Work/Norvik GmbH").first?.status == .filed)
        #expect(!SuggestionTag.has("Work/Norvik GmbH", filing.to))

        try filer.undo([filing])
        #expect(try f.names(in: "Inbox") == [Self.payslipName])
        #expect(try f.names(in: "Work/Norvik GmbH").isEmpty)
        #expect(try f.folder.folderPaths().contains("Work/Norvik GmbH"))
        let back = try #require(try f.store.read(details.id))
        #expect(back.folder == "Inbox")
        #expect(back.state == .ready)
        #expect(SuggestionTag.has("Work/Norvik GmbH", f.url("Inbox", Self.payslipName)))
    }

    @Test func filingCreatesEveryMissingLevelButNeverATopFolder() throws {
        let f = try DomFixture()
        try f.document("Inbox", Self.payslipName, text: "A made-up payslip")
        let filer = Filer(folder: f.folder)
        let item = try #require(try f.library().inbox.first)

        #expect(throws: FilerError.noSuchFolder) { try filer.file(item, in: FolderPath(path: "Garden/Tools")!) }
        #expect(!FileManager.default.fileExists(atPath: f.folder.root.appending(path: "Garden").path(percentEncoded: false)))
        #expect(try f.names(in: "Inbox") == [Self.payslipName])

        _ = try filer.file(item, in: FolderPath(path: "Work/Norvik GmbH/Payroll")!)
        #expect(try f.names(in: "Work/Norvik GmbH/Payroll") == [Self.payslipName])
    }

    @Test func filingUsesTheFolderAsSpelledOnDisk() throws {
        let f = try DomFixture()
        try f.makeFolder("Work/Norvik GmbH")
        let details = try f.document("Inbox", Self.payslipName, text: "A made-up payslip")

        _ = try Filer(folder: f.folder).file(try #require(try f.library().inbox.first), in: FolderPath(path: "work/norvik gmbh")!)
        #expect(try f.names(in: "Work") == ["Norvik GmbH"])
        #expect(try f.names(in: "Work/Norvik GmbH") == [Self.payslipName])
        #expect(try f.store.read(details.id)?.folder == "Work/Norvik GmbH")
    }

    @Test func aLongNameIsFiledIntoButNeverMade() throws {
        let f = try DomFixture()
        let long = String(repeating: "x", count: 41)
        try f.makeFolder("Work/\(long)")
        try f.document("Inbox", Self.payslipName, text: "A made-up payslip")
        try f.document("Inbox", DomFixture.billName)
        let filer = Filer(folder: f.folder)
        let inbox = try f.library().inbox

        _ = try filer.file(try #require(inbox.first { $0.fileName == Self.payslipName }), in: FolderPath(path: "Work/\(long)")!)
        #expect(try f.names(in: "Work/\(long)") == [Self.payslipName])

        let bill = try #require(inbox.first { $0.fileName == DomFixture.billName })
        #expect(throws: FilerError.folderNameTooLong) { try filer.file(bill, in: FolderPath(path: "Apartment/\(long)y")!) }
        #expect(try f.names(in: "Apartment").isEmpty)
        #expect(try f.names(in: "Inbox") == [DomFixture.billName])
    }

    @Test func aFileInTheWayOfANewFolderIsNeverReplaced() throws {
        let f = try DomFixture()
        try f.file("Work", "Norvik GmbH", "The owner's own made-up file without an extension")
        let details = try f.document("Inbox", Self.payslipName, text: "A made-up payslip")

        #expect(throws: (any Error).self) {
            try Filer(folder: f.folder).file(try #require(try f.library().inbox.first), in: FolderPath(path: "Work/Norvik GmbH")!)
        }
        #expect(try String(contentsOf: f.url("Work", "Norvik GmbH"), encoding: .utf8) == "The owner's own made-up file without an extension")
        #expect(try f.names(in: "Inbox") == [Self.payslipName])
        #expect(try f.store.read(details.id)?.state == .ready)
    }

    @Test func fileAllIntoSubfoldersThenUndoPutsEveryLetterBack() throws {
        let f = try DomFixture()
        try f.makeFolder("Work/Norvik GmbH")
        let payslip = try f.document("Inbox", Self.payslipName, text: "A made-up payslip", suggested: "Work/Norvik GmbH")
        let contract = try f.document(
            "Inbox", "2026-01-15 · Norvik GmbH · Contract.pdf", text: "A made-up contract", suggested: "work/norvik gmbh"
        )
        let bill = try f.document("Inbox", DomFixture.billName)
        let newFolder = try f.document("Inbox", "Scan.pdf", text: "A made-up letter for a new folder", suggested: "Work/Acme")
        try f.file("Work/Norvik GmbH", Self.payslipName, "The owner's own made-up copy")
        let before = try f.library()
        let filer = Filer(folder: f.folder)

        let filings = filer.fileAllAsSuggested(before.inbox)
        #expect(Set(filings.map(\.id)) == [payslip.id, contract.id, bill.id])
        #expect(try f.names(in: "Inbox") == ["Scan.pdf"])
        #expect(!(try f.folder.folderPaths().contains("Work/Acme")))
        #expect(try f.store.read(newFolder.id)?.state == .ready)
        #expect(try f.names(in: "Work/Norvik GmbH").count == 3)

        try filer.undo(filings)
        let after = try f.library()
        #expect(after.inbox.map(\.id) == before.inbox.map(\.id))
        #expect(after.inbox.map(\.status) == before.inbox.map(\.status))
        #expect(try f.names(in: "Work/Norvik GmbH") == [Self.payslipName])
        #expect(try String(contentsOf: f.url("Work/Norvik GmbH", Self.payslipName), encoding: .utf8) == "The owner's own made-up copy")
        for id in [payslip.id, contract.id, bill.id] {
            #expect(try f.store.read(id)?.folder == "Inbox")
            #expect(try f.store.read(id)?.state == .ready)
        }
    }

    @Test func movingAFiledLetterToAnotherFolderNeverReplacesAndUndoPutsItBack() throws {
        let f = try DomFixture()
        let details = try f.document("Work", DomFixture.billName, state: .filed)
        try f.file("Apartment", DomFixture.billName, "The owner's own made-up copy")
        let item = try #require(try f.library().items(in: "Work").first)
        let filer = Filer(folder: f.folder)

        let filing = try filer.file(item, in: FolderPath(path: "Apartment/Lichtwerke")!)
        let moved = try #require(try f.store.read(details.id))
        #expect(moved.state == .filed)
        #expect(moved.folder == "Apartment/Lichtwerke")
        #expect(try f.names(in: "Work").isEmpty)
        #expect(try f.names(in: "Apartment/Lichtwerke") == [DomFixture.billName])

        let back = try filer.file(try #require(try f.library().items(in: "Apartment/Lichtwerke").first), in: FolderPath(path: "Apartment")!)
        let copy = "2026-10-28 · Lichtwerke · Electricity bill · October (2).pdf"
        #expect(back.to.lastPathComponent == copy)
        #expect(try String(contentsOf: f.url("Apartment", DomFixture.billName), encoding: .utf8) == "The owner's own made-up copy")

        try filer.undo([back])
        try filer.undo([filing])
        let restored = try #require(try f.store.read(details.id))
        #expect(restored.state == .filed)
        #expect(restored.folder == "Work")
        #expect(restored.fileName == DomFixture.billName)
        #expect(try f.names(in: "Work") == [DomFixture.billName])
        #expect(try f.names(in: "Apartment") == [DomFixture.billName, "Lichtwerke"])
    }

    @Test func filingIntoANewTopicJoinsItButAnExistingOldFolderDoesNot() throws {
        let f = try DomFixture()
        try f.makeFolder("Car/Kestrel")
        try f.document("Inbox", "Scan 1.pdf", text: "A made-up parking letter")
        try f.document("Inbox", "Scan 2.pdf", text: "A made-up insurance letter")
        let filer = Filer(folder: f.folder)
        let inbox = try f.library().inbox

        _ = try filer.file(try #require(inbox.first { $0.fileName == "Scan 1.pdf" }), in: FolderPath(path: "Car/Parking")!)
        _ = try filer.file(try #require(inbox.first { $0.fileName == "Scan 2.pdf" }), in: FolderPath(path: "Car/Kestrel")!)
        let car = try #require(TopicStore(folder: f.folder).read().topics["Car"])
        #expect(car.last == "Parking")
        #expect(!car.contains("Kestrel"))
    }

    @Test func aTopicThatCantBeWrittenStillFilesTheLetter() throws {
        let f = try DomFixture()
        try Data().write(to: CloudPlaceholder.placeholderURL(for: f.folder.topicsURL))
        try f.document("Inbox", "Scan.pdf", text: "A made-up parking letter")

        let filing = try Filer(folder: f.folder).file(try #require(try f.library().inbox.first), in: FolderPath(path: "Car/Parking")!)
        #expect(filing.folder == "Car/Parking")
        #expect(try f.names(in: "Car/Parking") == ["Scan.pdf"])
        #expect(!FileManager.default.fileExists(atPath: f.folder.topicsURL.path(percentEncoded: false)))
    }

    // MARK: Sort this folder

    static let sortedName = "2026-10-28 · Lichtwerke · Electricity bill · October.pdf"

    /// A filed letter under an old name in `folderName`.
    func filedLetter(_ f: DomFixture, in folderName: String = "Car", name: String = "Old name.pdf") throws -> LibraryItem {
        try f.makeFolder(folderName)
        let details = try f.document(folderName, name, state: .filed)
        return try #require(try f.library().items.first { $0.details?.id == details.id })
    }

    @Test func renameAndMoveMakesTheMissingSubfolderAndKeepsTheLetterFiled() throws {
        let f = try DomFixture()
        let item = try filedLetter(f, in: "Car/Kestrel")

        let filing = try Filer(folder: f.folder).renameAndMove(item, to: FolderPath(path: "car/insurance")!, name: Self.sortedName)
        #expect(try f.names(in: "Car/Kestrel").isEmpty)
        #expect(try f.names(in: "Car/insurance") == [Self.sortedName])
        let details = try #require(try f.store.read(filing.id))
        #expect(details.state == .filed)
        #expect(details.folder == "Car/insurance")
        #expect(details.fileName == Self.sortedName)
        #expect(details.sender == "Lichtwerke")
    }

    @Test func aTakenNameStaysWhereItIsAndNothingIsReplaced() throws {
        let f = try DomFixture()
        let item = try filedLetter(f)
        try f.makeFolder("Apartment/Power")
        try f.file("Apartment/Power", Self.sortedName.uppercased(), "The owner's own made-up copy")
        let filer = Filer(folder: f.folder)

        #expect(throws: FilerError.nameTaken) {
            try filer.renameAndMove(item, to: FolderPath(path: "Apartment/Power")!, name: Self.sortedName)
        }
        #expect(try f.names(in: "Car") == ["Old name.pdf"])
        #expect(try String(contentsOf: f.url("Apartment/Power", Self.sortedName.uppercased()), encoding: .utf8) == "The owner's own made-up copy")
        #expect(try f.store.read(#require(item.details).id)?.folder == "Car")

        try Data().write(to: CloudPlaceholder.placeholderURL(for: f.url("Work", Self.sortedName)))
        #expect(throws: FilerError.nameTaken) { try filer.renameAndMove(item, to: FolderPath(path: "Work")!, name: Self.sortedName) }
        #expect(try f.names(in: "Car") == ["Old name.pdf"])
    }

    @Test func renameAndMoveOnlyMovesFiledDomLetters() throws {
        let f = try DomFixture()
        try f.document("Inbox", DomFixture.billName)
        try f.file("Car", "My own notes.pdf")
        let filer = Filer(folder: f.folder)
        for item in try f.library().items {
            #expect(throws: FilerError.notADomDocument) { try filer.renameAndMove(item, to: FolderPath(path: "Car")!, name: "New.pdf") }
        }
    }

    @Test func undoPutsTheLetterBackUnderItsOldName() throws {
        let f = try DomFixture()
        let item = try filedLetter(f)
        let filer = Filer(folder: f.folder)
        let filing = try filer.renameAndMove(item, to: FolderPath(path: "Apartment")!, name: Self.sortedName)

        try filer.undo([filing])
        #expect(try f.names(in: "Car") == ["Old name.pdf"])
        #expect(try f.names(in: "Apartment").isEmpty)
        let details = try #require(try f.store.read(filing.id))
        #expect(details.folder == "Car")
        #expect(details.fileName == "Old name.pdf")
        #expect(details.state == .filed)
    }

    @Test func undoAfterALaterChangeDoesNothing() throws {
        let f = try DomFixture()
        let item = try filedLetter(f)
        let filer = Filer(folder: f.folder)
        let filing = try filer.renameAndMove(item, to: FolderPath(path: "Apartment")!, name: Self.sortedName)
        let moved = try #require(try f.library().items.first { $0.details?.id == filing.id })
        _ = try filer.file(moved, in: FolderPath(path: "Work")!)

        try filer.undo([filing])
        #expect(try f.names(in: "Work") == [Self.sortedName])
        #expect(try f.names(in: "Car").isEmpty)
    }
}
