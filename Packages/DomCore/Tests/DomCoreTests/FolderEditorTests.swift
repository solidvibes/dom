@testable import DomCore
import Foundation
import Testing

struct FolderEditorTests {
    @Test func addAFolder() throws {
        let f = try DomFixture()
        let editor = FolderEditor(folder: f.folder)
        #expect(try editor.add("  Garden ") == "Garden")
        #expect(try f.folder.folderNames().contains("Garden"))
        #expect(throws: FolderEditorError.nameTaken) { try editor.add("Garden") }
        #expect(throws: FolderEditorError.emptyName) { try editor.add(" / ") }
        #expect(throws: FolderEditorError.inbox) { try editor.add("inbox") }
        #expect(try editor.add("../.Secret") == "Secret")
    }

    @Test func renameMovesTheFolderAndUpdatesTheDetailsInside() throws {
        let f = try DomFixture()
        let inside = try f.document("Apartment", DomFixture.billName, state: .filed)
        let elsewhere = try f.document("Car", "2026-09-01 · ADAC · Membership.pdf", state: .filed, text: "A made-up membership")
        try f.file("Apartment", "My own notes.pdf")

        #expect(try FolderEditor(folder: f.folder).rename("Apartment", to: "Home") == "Home")
        #expect(try f.names(in: "Home").sorted() == [DomFixture.billName, "My own notes.pdf"].sorted())
        #expect(!(try f.folder.folderNames().contains("Apartment")))
        let moved = try #require(try f.store.read(inside.id))
        #expect(moved.folder == "Home")
        #expect(moved.fileName == inside.fileName)
        #expect(try f.store.read(elsewhere.id)?.folder == "Car")
        #expect(try f.library().items(in: "Home").first { $0.details != nil }?.status == .filed)
    }

    @Test func renameUpdatesWhatReadyInboxLettersSuggest() throws {
        let f = try DomFixture()
        let ready = try f.document("Inbox", DomFixture.billName)
        let stillReading = try f.document("Inbox", "Scan.pdf", state: .reading, text: "A made-up letter being read")
        let other = try f.document("Inbox", "Scan 2.pdf", text: "A made-up car letter", suggested: "Car")
        try SuggestionTag.add("Apartment", to: f.url("Inbox", DomFixture.billName))

        try FolderEditor(folder: f.folder).rename("Apartment", to: "Home")
        #expect(try f.store.read(ready.id)?.suggestedFolder == "Home")
        #expect(try f.store.read(ready.id)?.folder == "Inbox")
        #expect(try f.store.read(stillReading.id)?.suggestedFolder == "Apartment")
        #expect(try f.store.read(other.id)?.suggestedFolder == "Car")
        #expect(SuggestionTag.has("Home", f.url("Inbox", DomFixture.billName)))
        #expect(!SuggestionTag.has("Apartment", f.url("Inbox", DomFixture.billName)))

        let library = try f.library()
        let filings = Filer(folder: f.folder).fileAllAsSuggested(library.inbox)
        #expect(Set(filings.map(\.id)) == [ready.id, other.id])
        #expect(try f.names(in: "Home") == [DomFixture.billName])
    }

    @Test func renamePointsRulesAtTheNewName() throws {
        let f = try DomFixture()
        let rules = RuleStore(folder: f.folder)
        try rules.add(SortingRule(kind: .from, name: "HKV", folder: FolderPath(path: "Car/Insurance")!))
        try rules.add(SortingRule(kind: .from, name: "Lichtwerke", folder: FolderPath(path: "Apartment")!))
        try FolderEditor(folder: f.folder).rename("Car", to: "Vehicle")
        #expect(rules.read().rules.map(\.folder.path) == ["Vehicle/Insurance", "Apartment"])
    }

    @Test func aRuleWriteThatFailsNeverFailsTheRename() throws {
        let f = try DomFixture()
        try Data("not json".utf8).write(to: f.folder.rulesURL)
        #expect(try FolderEditor(folder: f.folder).rename("Car", to: "Vehicle") == "Vehicle")
        #expect(try Data(contentsOf: f.folder.rulesURL) == Data("not json".utf8))
    }

    @Test func renameKeepsTheFolderOnTheOnlineList() throws {
        let f = try DomFixture()
        let store = ReadingChoiceStore(folder: f.folder)
        try store.write(ReadingChoice(reader: .mistral, excludedFolders: ["Health", "Car"]))
        try FolderEditor(folder: f.folder).rename("Car", to: "Vehicle")
        #expect(store.read()?.excludedFolders == ["Health", "Vehicle"])
        try FolderEditor(folder: f.folder).rename("Apartment", to: "Home")
        #expect(store.read()?.excludedFolders == ["Health", "Vehicle"])
    }

    @Test func renamingHealthKeepsHealthOnTheList() throws {
        let f = try DomFixture()
        let store = ReadingChoiceStore(folder: f.folder)
        try store.write(ReadingChoice(reader: .claude))
        try FolderEditor(folder: f.folder).rename("Health", to: "Doctors")
        #expect(store.read()?.excludedFolders == ["Doctors", "Health"])
    }

    @Test func aListStillComingFromICloudStopsTheRename() throws {
        let f = try DomFixture()
        try Data().write(to: CloudPlaceholder.placeholderURL(for: f.folder.readingChoiceURL))
        #expect(throws: ReadingChoiceStoreError.waitingForICloud) { try FolderEditor(folder: f.folder).rename("Car", to: "Vehicle") }
        #expect(try f.folder.folderNames().contains("Car"))
    }

    @Test func renameNeverReplacesAFolder() throws {
        let f = try DomFixture()
        try f.file("Car", "My own notes.pdf")
        let editor = FolderEditor(folder: f.folder)
        #expect(throws: FolderEditorError.nameTaken) { try editor.rename("Apartment", to: "Car") }
        #expect(throws: FolderEditorError.inbox) { try editor.rename("Inbox", to: "Post") }
        #expect(throws: FolderEditorError.inbox) { try editor.rename("Car", to: "Inbox") }
        #expect(throws: FolderEditorError.notFound) { try editor.rename("Garden", to: "Yard") }
        #expect(throws: FolderEditorError.notFound) { try editor.rename(".dom", to: "Data") }
        #expect(throws: FolderEditorError.notFound) { try editor.rename("inbox", to: "Post") }
        #expect(throws: FolderEditorError.notFound) { try editor.rename("Car/..", to: "Post") }
        #expect(try f.names(in: "Car") == ["My own notes.pdf"])
    }

    @Test func changingOnlyTheCase() throws {
        let f = try DomFixture()
        let details = try f.document("Car", "2026-09-01 · ADAC · Membership.pdf", state: .filed)
        #expect(try FolderEditor(folder: f.folder).rename("Car", to: "car") == "car")
        #expect(try f.folder.folderNames().contains("car"))
        #expect(try f.store.read(details.id)?.folder == "car")
    }

    @Test func renameRewritesPathsBelowTheFolder() throws {
        let f = try DomFixture()
        try f.makeFolder("Car/Leasing")
        let nested = try f.document("Car/Leasing", "2026-09-01 · ALD · Leasing.pdf", state: .filed, text: "A made-up leasing letter")
        let ready = try f.document("Inbox", "Scan.pdf", text: "A made-up leasing offer", suggested: "Car/Leasing")
        let lookalike = try f.document("Inbox", "Scan 2.pdf", text: "A made-up card letter", suggested: "Carpool")
        try SuggestionTag.add("Car/Leasing", to: f.url("Inbox", "Scan.pdf"))
        #expect(SuggestionTag.has("Car › Leasing", f.url("Inbox", "Scan.pdf")))

        try FolderEditor(folder: f.folder).rename("Car", to: "Vehicle")
        #expect(try f.names(in: "Vehicle/Leasing") == [nested.fileName])
        #expect(try f.store.read(nested.id)?.folder == "Vehicle/Leasing")
        #expect(try f.store.read(ready.id)?.suggestedFolder == "Vehicle/Leasing")
        #expect(try f.store.read(lookalike.id)?.suggestedFolder == "Carpool")
        #expect(SuggestionTag.has("Vehicle/Leasing", f.url("Inbox", "Scan.pdf")))
        #expect(!SuggestionTag.has("Car/Leasing", f.url("Inbox", "Scan.pdf")))
        #expect(try f.library().items(in: "Vehicle/Leasing").first?.status == .filed)
    }
}

struct SubfolderTests {
    @Test func makesSubfoldersTwoAndThreeLevelsDeep() throws {
        let f = try DomFixture()
        let editor = FolderEditor(folder: f.folder)

        let second = try editor.addSubfolder("  Norvik GmbH ", in: FolderPath(path: "Work")!)
        #expect(second.path == "Work/Norvik GmbH")
        let third = try editor.addSubfolder("Payroll", in: second)
        #expect(third.path == "Work/Norvik GmbH/Payroll")
        #expect(try f.folder.folderPaths().contains("Work/Norvik GmbH/Payroll"))
        #expect(try editor.addSubfolder("..Hidden", in: FolderPath(path: "Car")!).path == "Car/Hidden")
    }

    @Test func aTopicLevelFolderJoinsTheTopicsButAnEmployerDoesNot() throws {
        let f = try DomFixture()
        let editor = FolderEditor(folder: f.folder)
        let employer = try editor.addSubfolder("Acme GmbH", in: FolderPath(path: "Work")!)
        #expect(!FileManager.default.fileExists(atPath: f.folder.topicsURL.path(percentEncoded: false)))

        try editor.addSubfolder("Pension", in: employer)
        try editor.addSubfolder("Parking", in: FolderPath(path: "Car")!)
        try editor.addSubfolder("Kestrel", in: FolderPath(path: "Car/Parking")!)
        let list = TopicStore(folder: f.folder).read()
        #expect(list.workTopics.last == "Pension")
        #expect(list.topics["Car"]?.last == "Parking")
        #expect(list.topics["Car"]?.contains("Kestrel") == false)
    }

    @Test func renamingATopFolderMovesItsTopics() throws {
        let f = try DomFixture()
        let editor = FolderEditor(folder: f.folder)
        try editor.addSubfolder("Parking", in: FolderPath(path: "Car")!)
        try editor.rename("Car", to: "Vehicle")
        try editor.rename("Work", to: "Jobs")
        let list = TopicStore(folder: f.folder).read()
        #expect(list.topics["Car"] == nil)
        #expect(list.topics["Vehicle"]?.last == "Parking")
        #expect(list.employerArea == "Jobs")
    }

    @Test func refusesAFourthLevelATakenNameAndABadName() throws {
        let f = try DomFixture()
        try f.makeFolder("Work/Norvik GmbH/Payroll")
        try f.file("Work", "Notes", "The owner's own made-up file without an extension")
        let editor = FolderEditor(folder: f.folder)
        let work = FolderPath(path: "Work")!

        #expect(throws: FolderEditorError.tooDeep) { try editor.addSubfolder("2026", in: FolderPath(path: "Work/Norvik GmbH/Payroll")!) }
        #expect(throws: FolderEditorError.nameTaken) { try editor.addSubfolder("NORVIK gmbh", in: work) }
        #expect(throws: FolderEditorError.nameTaken) { try editor.addSubfolder("notes", in: work) }
        #expect(throws: FolderEditorError.emptyName) { try editor.addSubfolder(" / ", in: work) }
        #expect(throws: FolderEditorError.nameTooLong) { try editor.addSubfolder(String(repeating: "x", count: 41), in: work) }
        #expect(throws: FolderEditorError.notFound) { try editor.addSubfolder("Travel", in: FolderPath(path: "Pets")!) }
        #expect(try f.folder.folderPaths().filter { $0.hasPrefix("Work/") } == ["Work/Norvik GmbH", "Work/Norvik GmbH/Payroll"])
        #expect(try String(contentsOf: f.url("Work", "Notes"), encoding: .utf8) == "The owner's own made-up file without an extension")
    }

    // MARK: Renaming a topic

    @Test func renameTopicMovesTheFolderAndPointsEverythingAtIt() throws {
        let f = try DomFixture()
        try f.makeFolder("Car/Insurance")
        let filed = try f.document("Car/Insurance", "2026-03-14 · Kestrel · Policy.pdf", state: .filed, text: "A made-up policy")
        let ready = try f.document("Inbox", DomFixture.billName, suggested: "Car/insurance")
        let rules = RuleStore(folder: f.folder)
        try rules.add(SortingRule(kind: .from, name: "Kestrel", folder: FolderPath(path: "Car/Insurance")!))

        let renames = try FolderEditor(folder: f.folder).renameTopic("insurance", in: "Car", to: " Car insurance ")
        #expect(renames == [FolderRename(from: FolderPath(path: "Car/Insurance")!, to: FolderPath(path: "Car/Car insurance")!)])
        #expect(try f.folder.folderPaths().filter { $0.hasPrefix("Car/") } == ["Car/Car insurance"])
        #expect(try f.names(in: "Car/Car insurance") == ["2026-03-14 · Kestrel · Policy.pdf"])
        #expect(try f.store.read(filed.id)?.folder == "Car/Car insurance")
        #expect(try f.store.read(ready.id)?.suggestedFolder == "Car/Car insurance")
        #expect(rules.read().rules.map(\.folder.path) == ["Car/Car insurance"])
        let list = TopicStore(folder: f.folder).read()
        #expect(list.topics(in: FolderPath(path: "Car")!)?.contains("Car insurance") == true)
        #expect(list.topics(in: FolderPath(path: "Car")!)?.contains("Insurance") == false)
    }

    @Test func renameAnUnmadeTopicChangesOnlyTheListAndReferences() throws {
        let f = try DomFixture()
        let ready = try f.document("Inbox", DomFixture.billName, suggested: "Car/Fines")
        let renames = try FolderEditor(folder: f.folder).renameTopic("Fines", in: "Car", to: "Tickets")
        #expect(renames.map(\.to.path) == ["Car/Tickets"])
        #expect(try f.folder.folderPaths().filter { $0.hasPrefix("Car/") }.isEmpty)
        #expect(try f.store.read(ready.id)?.suggestedFolder == "Car/Tickets")
    }

    @Test func renameAWorkTopicMovesItInEveryEmployer() throws {
        let f = try DomFixture()
        try f.makeFolder("Work/Acme GmbH/Payroll")
        try f.makeFolder("Work/Norvik GmbH/Payroll")
        try f.makeFolder("Work/Corp AG")
        let renames = try FolderEditor(folder: f.folder).renameTopic("Payroll", in: "Work", to: "Payslips")
        #expect(Set(renames.map(\.to.path)) == ["Work/Acme GmbH/Payslips", "Work/Norvik GmbH/Payslips", "Work/Corp AG/Payslips"])
        #expect(try f.folder.folderPaths().filter { $0.hasPrefix("Work/") }.sorted() == [
            "Work/Acme GmbH", "Work/Acme GmbH/Payslips", "Work/Corp AG", "Work/Norvik GmbH", "Work/Norvik GmbH/Payslips",
        ])
        #expect(TopicStore(folder: f.folder).read().listedWorkTopics == ["Contract", "Expenses", "Certificates", "Payslips"])
    }

    @Test func aTakenNameMovesNothingAndKeepsTheList() throws {
        let f = try DomFixture()
        try f.makeFolder("Work/Acme GmbH/Payroll")
        try f.makeFolder("Work/Norvik GmbH/Payroll")
        try f.file("Work/Norvik GmbH", "payslips", "The owner's own made-up file")
        let editor = FolderEditor(folder: f.folder)
        #expect(throws: FolderEditorError.nameTaken) { try editor.renameTopic("Payroll", in: "Work", to: "Payslips") }
        #expect(throws: FolderEditorError.nameTaken) { try editor.renameTopic("Payroll", in: "Work", to: "contract") }
        #expect(throws: FolderEditorError.notFound) { try editor.renameTopic("Pension", in: "Work", to: "Retirement") }
        #expect(throws: FolderEditorError.emptyName) { try editor.renameTopic("Payroll", in: "Work", to: " / ") }
        #expect(try f.folder.folderPaths().filter { $0.hasSuffix("/Payroll") }.count == 2)
        #expect(!FileManager.default.fileExists(atPath: f.folder.topicsURL.path(percentEncoded: false)))
    }

    @Test func aFileStillInICloudTakesTheName() throws {
        let f = try DomFixture()
        try f.makeFolder("Car/Insurance")
        try Data().write(to: f.url("Car", ".car insurance.icloud"))
        #expect(throws: FolderEditorError.nameTaken) {
            try FolderEditor(folder: f.folder).renameTopic("Insurance", in: "Car", to: "Car insurance")
        }
        #expect(try f.folder.folderPaths().contains("Car/Insurance"))
        #expect(!FileManager.default.fileExists(atPath: f.folder.topicsURL.path(percentEncoded: false)))
    }

    @Test func aListThatCantBeWrittenMovesNothing() throws {
        let f = try DomFixture()
        try f.makeFolder("Car/Insurance")
        try Data().write(to: CloudPlaceholder.placeholderURL(for: f.folder.topicsURL))
        #expect(throws: TopicStoreError.waitingForICloud) {
            try FolderEditor(folder: f.folder).renameTopic("Insurance", in: "Car", to: "Car insurance")
        }
        #expect(try f.folder.folderPaths().contains("Car/Insurance"))
        #expect(!(try f.folder.folderPaths().contains("Car/Car insurance")))
    }

    @Test func aFailedMovePutsTheMovedFoldersBackAndTheListToo() throws {
        let f = try DomFixture()
        try f.makeFolder("Work/Acme GmbH/Payroll")
        try f.makeFolder("Work/Norvik GmbH/Payroll")
        try f.file("Work/Acme GmbH/Payroll", "Payslip.pdf", "A made-up payslip")
        let locked = f.folder.root.appending(path: "Work/Norvik GmbH", directoryHint: .isDirectory)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: locked.path(percentEncoded: false))
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked.path(percentEncoded: false)) }

        #expect(throws: FolderEditorError.renameUndone) {
            try FolderEditor(folder: f.folder).renameTopic("Payroll", in: "Work", to: "Payslips")
        }
        #expect(try f.folder.folderPaths().filter { $0.hasPrefix("Work/") }.sorted() == [
            "Work/Acme GmbH", "Work/Acme GmbH/Payroll", "Work/Norvik GmbH", "Work/Norvik GmbH/Payroll",
        ])
        #expect(try f.names(in: "Work/Acme GmbH/Payroll") == ["Payslip.pdf"])
        let list = TopicStore(folder: f.folder).read()
        #expect(list.listedWorkTopics.contains("Payroll"))
        #expect(!list.listedWorkTopics.contains("Payslips"))
    }
}
