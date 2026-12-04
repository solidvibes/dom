@testable import DomCore
import Foundation
import Testing

struct TidyResultMessageTests {
    func result(moved: Int, left: Int, nameTaken: Int) -> TidyResult {
        let id = FactsSample.id(1)
        let filing = Filing(
            id: id, from: URL(filePath: "/Dom/Car/Kestrel/A.pdf"), to: URL(filePath: "/Dom/Car/Insurance/A.pdf"),
            folder: "Car/Insurance", stateBefore: .filed, folderBefore: "Car/Kestrel", fileNameBefore: "A.pdf"
        )
        return TidyResult(
            from: FolderPath(path: "Car/Kestrel")!, to: FolderPath(path: "Car/Insurance")!,
            filings: Array(repeating: TidyFiling(filing: filing, labelsBefore: nil, labelsAfter: nil), count: moved),
            left: left, nameTaken: nameTaken
        )
    }

    @Test func everyBranchOfTheStayedMessage() {
        #expect(result(moved: 3, left: 1, nameTaken: 0).stayedMessage == "Moved 3 of 4 letters. 1 stayed in Car › Kestrel.")
        #expect(result(moved: 0, left: 1, nameTaken: 0).stayedMessage == "1 letter stayed in Car › Kestrel.")
        #expect(result(moved: 0, left: 2, nameTaken: 0).stayedMessage == "2 letters stayed in Car › Kestrel.")
        #expect(
            result(moved: 3, left: 1, nameTaken: 1).stayedMessage
                == "Moved 3 of 4 letters. 1 stayed in Car › Kestrel because a file with the same name is already in Car › Insurance."
        )
        #expect(
            result(moved: 1, left: 2, nameTaken: 2).stayedMessage
                == "Moved 1 of 3 letters. 2 stayed in Car › Kestrel because files with the same names are already in Car › Insurance."
        )
        #expect(
            result(moved: 0, left: 3, nameTaken: 1).stayedMessage
                == "3 letters stayed in Car › Kestrel. 1 has the same name as a file already in Car › Insurance."
        )
        #expect(
            result(moved: 2, left: 3, nameTaken: 2).stayedMessage
                == "Moved 2 of 5 letters. 3 stayed in Car › Kestrel. 2 have the same names as files already in Car › Insurance."
        )
    }
}

struct TidierTests {
    /// Every file under the Dom folder (details and tidy.json included), as relative paths.
    func listing(_ f: DomFixture) throws -> Set<String> {
        let root = f.folder.root.resolvingSymlinksInPath().path(percentEncoded: false)
        let enumerator = try #require(FileManager.default.enumerator(atPath: root))
        return Set(enumerator.compactMap { $0 as? String })
    }

    func move(_ t: TidyFixture) throws -> (TidySuggestion, TidyResult) {
        let suggestion = try #require(try t.suggestions().first)
        return (suggestion, try Tidier(folder: t.f.folder).move(suggestion, items: try t.f.library().items))
    }

    @Test func movesOnlyFiledDomLettersStillInTheOldFolder() throws {
        let t = try TidyFixture()
        let a = try t.letter("A.pdf")
        let b = try t.letter("B.pdf")
        try t.f.file("Car/Kestrel", "My own notes.pdf")

        let (_, result) = try move(t)
        #expect(Set(result.filings.map(\.filing.id)) == [a.id, b.id])
        #expect(result.left == 0)
        #expect(try t.f.names(in: "Car/Insurance") == ["A.pdf", "B.pdf"])
        #expect(try t.f.names(in: "Car/Kestrel") == ["My own notes.pdf"], "The owner's own file stays")
        let moved = try #require(try t.f.store.read(a.id))
        #expect(moved.folder == "Car/Insurance")
        #expect(moved.state == .filed)
    }

    @Test func theOldFolderStaysWhenEmpty() throws {
        let t = try TidyFixture()
        try t.letter("A.pdf")
        _ = try move(t)
        #expect(try t.f.names(in: "Car/Kestrel").isEmpty)
        #expect(try t.f.folder.folderPaths().contains("Car/Kestrel"))
    }

    @Test func aTakenNameLeavesTheLetterAndReplacesNothing() throws {
        let t = try TidyFixture()
        let a = try t.letter("A.pdf")
        let b = try t.letter("B.pdf")
        try t.f.makeFolder("Car/Insurance")
        try t.f.file("Car/Insurance", "A.pdf", "The owner's own made-up copy")

        let (_, result) = try move(t)
        #expect(result.filings.map(\.filing.id) == [b.id])
        #expect(result.left == 1)
        #expect(result.nameTaken == 1)
        #expect(try t.f.names(in: "Car/Kestrel") == ["A.pdf"])
        #expect(try t.f.names(in: "Car/Insurance") == ["A.pdf", "B.pdf"])
        #expect(try String(contentsOf: t.f.url("Car/Insurance", "A.pdf"), encoding: .utf8) == "The owner's own made-up copy")
        #expect(try t.f.store.read(a.id)?.folder == "Car/Kestrel")
        #expect(try t.f.store.read(a.id)?.labels == nil)
    }

    @Test func aNameTakenByAnICloudPlaceholderAlsoLeavesTheLetter() throws {
        let t = try TidyFixture()
        try t.letter("A.pdf")
        try t.f.makeFolder("Car/Insurance")
        try t.f.file("Car/Insurance", ".A.pdf.icloud", "placeholder")
        let (_, result) = try move(t)
        #expect(result.filings.isEmpty)
        #expect(result.nameTaken == 1)
        #expect(try t.f.names(in: "Car/Kestrel") == ["A.pdf"])
    }

    @Test func aNameTakenInAnotherCaseAlsoLeavesTheLetter() throws {
        let t = try TidyFixture()
        try t.letter("A.pdf")
        try t.f.makeFolder("Car/Insurance")
        try t.f.file("Car/Insurance", "a.pdf", "The owner's own made-up copy")
        let (_, result) = try move(t)
        #expect(result.filings.isEmpty)
        #expect(result.nameTaken == 1)
        #expect(try t.f.names(in: "Car/Kestrel") == ["A.pdf"])
        #expect(try String(contentsOf: t.f.url("Car/Insurance", "a.pdf"), encoding: .utf8) == "The owner's own made-up copy")
    }

    @Test func aFileMovedAwayAfterTheCardIsSkipped() throws {
        let t = try TidyFixture()
        let a = try t.letter("A.pdf")
        try t.letter("B.pdf")
        let suggestion = try #require(try t.suggestions().first)
        let items = try t.f.library().items
        try FileManager.default.moveItem(at: t.f.url("Car/Kestrel", "A.pdf"), to: t.f.url("Car", "A.pdf"))

        let result = try Tidier(folder: t.f.folder).move(suggestion, items: items)
        #expect(result.filings.count == 1)
        #expect(result.skipped == 1)
        #expect(result.left == 0)
        #expect(try t.f.names(in: "Car").contains("A.pdf"))
        #expect(try t.f.store.read(a.id)?.folder == "Car/Kestrel", "Dom Sorter's path upkeep fixes it, not the tidy-up")
    }

    @Test func aLetterWhoseDetailsSayFromButWhoseFileIsElsewhereIsSkipped() throws {
        let t = try TidyFixture()
        try t.letter("A.pdf")
        let suggestion = try #require(try t.suggestions().first)
        try FileManager.default.moveItem(at: t.f.url("Car/Kestrel", "A.pdf"), to: t.f.url("Car", "A.pdf"))
        let result = try Tidier(folder: t.f.folder).move(suggestion, items: try t.f.library().items)
        #expect(result.filings.isEmpty)
        #expect(result.skipped == 1)
        #expect(try t.f.names(in: "Car").contains("A.pdf"))
    }

    @Test func aLetterRefiledMeanwhileIsSkipped() throws {
        let t = try TidyFixture()
        let a = try t.letter("A.pdf")
        let suggestion = try #require(try t.suggestions().first)
        let items = try t.f.library().items
        _ = try Filer(folder: t.f.folder).file(try #require(items.first { $0.details?.id == a.id }), in: FolderPath(path: "Apartment")!)

        let result = try Tidier(folder: t.f.folder).move(suggestion, items: items)
        #expect(result.filings.isEmpty)
        #expect(result.skipped == 1)
        #expect(try t.f.names(in: "Apartment") == ["A.pdf"])
    }

    @Test func aLetterNoLongerFiledIsSkipped() throws {
        let t = try TidyFixture()
        var a = try t.letter("A.pdf")
        let suggestion = try #require(try t.suggestions().first)
        a.state = .needsLook
        try t.f.store.write(a)
        let result = try Tidier(folder: t.f.folder).move(suggestion, items: try t.f.library().items)
        #expect(result.filings.isEmpty)
        #expect(try t.f.names(in: "Car/Kestrel") == ["A.pdf"])
    }

    @Test func aGuessChangedSinceTheCardIsSkipped() throws {
        let t = try TidyFixture()
        let a = try t.letter("A.pdf")
        try t.letter("B.pdf")
        let suggestion = try #require(try t.suggestions().first)
        t.guesses[a.id] = TidyGuess(folder: "Car/Kestrel", topic: "Fines", list: t.list)
        try t.writeGuesses()

        let result = try Tidier(folder: t.f.folder).move(suggestion, items: try t.f.library().items)
        #expect(result.filings.count == 1)
        #expect(result.skipped == 1)
        #expect(try t.f.names(in: "Car/Kestrel") == ["A.pdf"])
    }

    @Test func aMissingTidyFileAtTapTimeMovesNothing() throws {
        let t = try TidyFixture()
        try t.letter("A.pdf")
        let suggestion = try #require(try t.suggestions().first)
        try FileManager.default.removeItem(at: t.f.folder.tidyURL)
        let result = try Tidier(folder: t.f.folder).move(suggestion, items: try t.f.library().items)
        #expect(result.filings.isEmpty)
        #expect(try t.f.names(in: "Car/Kestrel") == ["A.pdf"])
    }

    @Test func anOldFolderThatBecameATopicMovesNothing() throws {
        let t = try TidyFixture()
        try t.letter("A.pdf")
        let suggestion = try #require(try t.suggestions().first)
        try TopicStore(folder: t.f.folder).add(FolderPath(path: "Car/Kestrel")!)
        #expect(throws: TidierError.suggestionChanged) {
            try Tidier(folder: t.f.folder).move(suggestion, items: try t.f.library().items)
        }
        #expect(try t.f.names(in: "Car/Kestrel") == ["A.pdf"])
    }

    @Test func aRenamedAreaMovesNothing() throws {
        let t = try TidyFixture()
        try t.letter("A.pdf")
        let suggestion = try #require(try t.suggestions().first)
        _ = try FolderEditor(folder: t.f.folder).rename("Car", to: "Vehicle")
        #expect(throws: TidierError.suggestionChanged) {
            try Tidier(folder: t.f.folder).move(suggestion, items: try t.f.library().items)
        }
        #expect(try t.f.names(in: "Vehicle/Kestrel") == ["A.pdf"])
    }

    @Test func theOldFolderBecomesTheFirstLabel() throws {
        let t = try TidyFixture()
        let a = try t.letter("A.pdf", labels: ["Insurance", "Casco", "Renewal"])
        let b = try t.letter("B.pdf", labels: ["Casco", "kestrel"])
        let c = try t.letter("C.pdf")
        _ = try move(t)
        #expect(try t.f.store.read(a.id)?.labels == ["Kestrel", "Insurance", "Casco"], "Cap 3: the last one goes")
        #expect(try t.f.store.read(b.id)?.labels == ["kestrel", "Casco"], "An existing one moves to the front")
        #expect(try t.f.store.read(c.id)?.labels == ["Kestrel"])
    }

    @Test func anOldFolderNameThatCantBeALabelIsSkipped() throws {
        let t = try TidyFixture()
        try t.f.makeFolder("Car/Old letters from the insurance")
        let a = try t.letter("A.pdf", in: "Car/Old letters from the insurance", labels: ["Casco"])
        let (suggestion, result) = try move(t)
        #expect(suggestion.label == nil)
        #expect(result.filings.count == 1)
        #expect(try t.f.store.read(a.id)?.labels == ["Casco"])
    }

    @Test func undoPutsFilesAndLabelsBack() throws {
        let t = try TidyFixture()
        let a = try t.letter("A.pdf", labels: ["Casco"])
        let b = try t.letter("B.pdf")
        try t.writeGuesses()
        let before = try listing(t.f)
        let (_, result) = try move(t)

        #expect(Tidier(folder: t.f.folder).undo(result) == 0)
        #expect(try t.f.names(in: "Car/Kestrel") == ["A.pdf", "B.pdf"])
        #expect(try t.f.names(in: "Car/Insurance").isEmpty, "The topic folder made by the move stays")
        #expect(try t.f.store.read(a.id)?.labels == ["Casco"])
        #expect(try t.f.store.read(b.id)?.labels == nil)
        #expect(try t.f.store.read(a.id)?.folder == "Car/Kestrel")
        let after = try listing(t.f)
        #expect(after.subtracting(before) == ["Car/Insurance"], "Nothing deleted; only the new folder added")
        #expect(before.isSubset(of: after))
    }

    @Test func undoLeavesLabelsTheOwnerChangedSince() throws {
        let t = try TidyFixture()
        let a = try t.letter("A.pdf", labels: ["Casco"])
        let (_, result) = try move(t)
        var changed = try #require(try t.f.store.read(a.id))
        changed.labels = ["Kestrel"]
        try t.f.store.write(changed)
        _ = Tidier(folder: t.f.folder).undo(result)
        #expect(try t.f.store.read(a.id)?.labels == ["Kestrel"])
        #expect(try t.f.store.read(a.id)?.folder == "Car/Kestrel")
    }

    /// A file macOS won't move (locked); unlocked again when the test ends, so the temp folder can go.
    func lock(_ url: URL, _ locked: Bool = true) throws {
        try FileManager.default.setAttributes([.immutable: locked], ofItemAtPath: url.path(percentEncoded: false))
    }

    @Test func aFailedMoveCountsLeftAndTheRestStillMove() throws {
        let t = try TidyFixture()
        let a = try t.letter("A.pdf")
        let b = try t.letter("B.pdf")
        try lock(t.f.url("Car/Kestrel", "A.pdf"))
        defer { try? lock(t.f.url("Car/Kestrel", "A.pdf"), false) }

        let (_, result) = try move(t)
        #expect(result.filings.map(\.filing.id) == [b.id])
        #expect(result.left == 1)
        #expect(result.nameTaken == 0)
        #expect(try t.f.names(in: "Car/Insurance") == ["B.pdf"])
        #expect(try t.f.names(in: "Car/Kestrel") == ["A.pdf"])
        #expect(try t.f.store.read(a.id)?.folder == "Car/Kestrel")
        #expect(try t.f.store.read(a.id)?.labels == nil)
    }

    @Test func undoAfterAPartialMovePutsBackOnlyTheMovedOnesAndGoesOnPastAFailure() throws {
        let t = try TidyFixture()
        let a = try t.letter("A.pdf")
        let b = try t.letter("B.pdf")
        let c = try t.letter("C.pdf")
        try t.f.makeFolder("Car/Insurance")
        try t.f.file("Car/Insurance", "C.pdf", "The owner's own made-up copy")
        let (_, result) = try move(t)
        #expect(Set(result.filings.map(\.filing.id)) == [a.id, b.id])
        #expect(result.left == 1)

        // A can't go back (locked), and it comes first.
        let first = try #require(result.filings.first { $0.filing.id == a.id })
        try lock(first.filing.to)
        defer { try? lock(first.filing.to, false) }
        let ordered = TidyResult(from: result.from, to: result.to, filings: [first] + result.filings.filter { $0.filing.id != a.id })

        #expect(Tidier(folder: t.f.folder).undo(ordered) == 1)
        #expect(try t.f.store.read(a.id)?.folder == "Car/Insurance")
        #expect(try t.f.store.read(a.id)?.labels == ["Kestrel"], "A stayed, so its label stays")
        #expect(try t.f.store.read(b.id)?.folder == "Car/Kestrel", "Undo went on past A")
        #expect(try t.f.store.read(b.id)?.labels == nil)
        #expect(try t.f.names(in: "Car/Kestrel") == ["B.pdf", "C.pdf"], "C never moved")
        #expect(try t.f.store.read(c.id)?.folder == "Car/Kestrel")
        #expect(try String(contentsOf: t.f.url("Car/Insurance", "C.pdf"), encoding: .utf8) == "The owner's own made-up copy")
    }

    @Test func moveAndUndoDeleteNothing() throws {
        let t = try TidyFixture()
        try t.letter("A.pdf", labels: ["Casco"])
        try t.letter("B.pdf")
        try t.f.file("Car/Kestrel", "My own notes.pdf")
        try t.writeGuesses()
        let before = try listing(t.f)
        let (_, result) = try move(t)
        let afterMove = try listing(t.f)
        #expect(afterMove.contains("Car/Kestrel"))
        #expect(afterMove.filter { $0.hasPrefix(".dom/") } == before.filter { $0.hasPrefix(".dom/") })
        #expect(afterMove.count == before.count + 1, "Two files moved, one folder made, nothing gone")
        _ = Tidier(folder: t.f.folder).undo(result)
        #expect(before.isSubset(of: try listing(t.f)))
    }

    #if os(macOS)
    @Test func theLabelBecomesAFinderTagOnTheMacAndUndoTakesItOff() throws {
        let t = try TidyFixture()
        let a = try t.letter("A.pdf")
        let (_, result) = try move(t)
        #expect(try SuggestionTag.tags(of: t.f.url("Car/Insurance", "A.pdf")).contains("Kestrel"))
        #expect(try t.f.store.read(a.id)?.labelTags == ["Kestrel"])
        _ = Tidier(folder: t.f.folder).undo(result)
        #expect(try !SuggestionTag.tags(of: t.f.url("Car/Kestrel", "A.pdf")).contains("Kestrel"))
        #expect(try t.f.store.read(a.id)?.labelTags == nil)
    }
    #endif

    // MARK: To rules

    @Test func aRuleCardMovesItsLettersWithoutALabelAndUndoPutsThemBack() throws {
        let t = try TidyFixture()
        _ = try t.addCompany()
        let a = try t.companyLetter("A.pdf")
        let b = try t.companyLetter("B.pdf", addressee: nil, guessedAddressee: "Muster Atelier")
        let before = try #require(try t.f.store.read(a.id)).labels

        let (suggestion, result) = try move(t)
        #expect(suggestion.reason == .toRule(name: "Muster Atelier"))
        #expect(result.to.path == "Muster Atelier/Tax")
        #expect(Set(result.filings.map(\.filing.id)) == [a.id, b.id])
        #expect(try t.f.names(in: "Muster Atelier/Tax") == ["A.pdf", "B.pdf"])
        #expect(try t.f.folder.folderPaths().contains("Bank & Tax/Tax"), "The folder they left stays")
        #expect(try t.f.store.read(a.id)?.labels == before)
        #expect(try t.f.store.read(b.id)?.addressee == nil, "The guess's addressee isn't written into the details")

        #expect(Tidier(folder: t.f.folder).undo(result) == 0)
        #expect(try t.f.names(in: "Bank & Tax/Tax") == ["A.pdf", "B.pdf"])
        #expect(try t.f.store.read(a.id)?.folder == "Bank & Tax/Tax")
    }

    @Test func aRuleChangedAtTheTapMovesNothing() throws {
        let t = try TidyFixture()
        let rule = try t.addCompany()
        let a = try t.companyLetter("A.pdf")
        let suggestion = try #require(try t.suggestions().first)
        try RuleStore(folder: t.f.folder).remove(id: rule.id)

        let result = try Tidier(folder: t.f.folder).move(suggestion, items: try t.f.library().items)
        #expect(result.filings.isEmpty)
        #expect(result.skipped == 1)
        #expect(try t.f.store.read(a.id)?.folder == "Bank & Tax/Tax")
        #expect(try t.f.names(in: "Bank & Tax/Tax") == ["A.pdf"])
    }

    @Test func aRuleGuessChangedAtTheTapMovesNothing() throws {
        let t = try TidyFixture()
        _ = try t.addCompany()
        let a = try t.companyLetter("A.pdf")
        let suggestion = try #require(try t.suggestions().first)
        t.guesses[rule: a.id]?.to = TidyFixture.company
        try t.writeGuesses()

        let result = try Tidier(folder: t.f.folder).move(suggestion, items: try t.f.library().items)
        #expect(result.filings.isEmpty)
        #expect(result.skipped == 1)
    }

    @Test func aRuleCardLeavesALetterWhoseNameIsTaken() throws {
        let t = try TidyFixture()
        _ = try t.addCompany()
        try t.companyLetter("A.pdf")
        try t.f.makeFolder("Muster Atelier/Tax")
        try t.f.file("Muster Atelier/Tax", "A.pdf", "The owner's own made-up copy")
        let (_, result) = try move(t)
        #expect(result.filings.isEmpty)
        #expect(result.nameTaken == 1)
        #expect(try String(contentsOf: t.f.url("Muster Atelier/Tax", "A.pdf"), encoding: .utf8) == "The owner's own made-up copy")
    }

    // MARK: Numbers

    @Test func aNumberCardMovesItsLettersWithoutALabelAndUndoPutsThemBack() throws {
        let t = try TidyFixture()
        let flat = try t.flat()
        let a = try t.numberLetter("A.pdf", card: flat)
        let b = try t.numberLetter("B.pdf", card: flat)
        let before = try listing(t.f)

        let (suggestion, result) = try move(t)
        #expect(suggestion.reason == .number(card: flat.id, slot: "homeContents", section: "Home contents insurance", thing: "Flat Lindenstraße"))
        #expect(result.to.path == "Apartment/Insurance")
        #expect(Set(result.filings.map(\.filing.id)) == [a.id, b.id])
        #expect(try t.f.names(in: "Apartment/Insurance") == ["A.pdf", "B.pdf"])
        #expect(try t.f.folder.folderPaths().contains("Bank & Tax/Insurance"), "The folder they left stays")
        #expect(try t.f.store.read(a.id)?.labels == nil, "A number card writes no label")
        #expect(try t.f.store.read(a.id)?.accountNumber == a.accountNumber)

        #expect(Tidier(folder: t.f.folder).undo(result) == 0)
        #expect(try t.f.names(in: "Bank & Tax/Insurance") == ["A.pdf", "B.pdf"])
        #expect(try t.f.store.read(b.id)?.folder == "Bank & Tax/Insurance")
        #expect(try listing(t.f).isSuperset(of: before), "Nothing is deleted")
    }

    @Test func aNumberGuessChangedAtTheTapMovesNothing() throws {
        let t = try TidyFixture()
        let flat = try t.flat()
        let a = try t.numberLetter("A.pdf", card: flat)
        let suggestion = try #require(try t.suggestions().first)
        t.guesses[number: a.id]?.to = "Apartment"
        try t.writeGuesses()

        let result = try Tidier(folder: t.f.folder).move(suggestion, items: try t.f.library().items)
        #expect(result.filings.isEmpty)
        #expect(result.skipped == 1)
        #expect(try t.f.names(in: "Bank & Tax/Insurance") == ["A.pdf"])
    }

    @Test func cardNumbersChangedAtTheTapMoveNothing() throws {
        let t = try TidyFixture()
        var flat = try t.flat()
        try t.numberLetter("A.pdf", card: flat)
        let suggestion = try #require(try t.suggestions().first)
        flat.file.setValue("40-999-000", atLine: try #require(flat.slot("homeContents")?.field("policyNumber")).line)
        try CardStore(folder: t.f.folder).write(flat)

        let result = try Tidier(folder: t.f.folder).move(suggestion, items: try t.f.library().items)
        #expect(result.filings.isEmpty)
        #expect(result.skipped == 1)
    }

    @Test func aLetterThatSaidNoneOfTheseOrWasRefiledAtTheTapStays() throws {
        let t = try TidyFixture()
        let flat = try t.flat()
        let a = try t.numberLetter("A.pdf", card: flat)
        let b = try t.numberLetter("B.pdf", card: flat)
        let suggestion = try #require(try t.suggestions().first)
        var details = try #require(try t.f.store.read(a.id))
        details.accountNumber = AccountNumber(shown: "40-112-993", field: "policyNumber", ignored: true)
        try t.f.store.write(details)
        details = try #require(try t.f.store.read(b.id))
        details.state = .ready
        try t.f.store.write(details)

        let result = try Tidier(folder: t.f.folder).move(suggestion, items: try t.f.library().items)
        #expect(result.filings.isEmpty)
        #expect(result.skipped == 2)
        #expect(try t.f.names(in: "Bank & Tax/Insurance") == ["A.pdf", "B.pdf"])
    }

    @Test func aNumberCardNeverReplacesAFile() throws {
        let t = try TidyFixture()
        let flat = try t.flat()
        try t.numberLetter("A.pdf", card: flat)
        try t.f.makeFolder("Apartment/Insurance")
        try t.f.file("Apartment/Insurance", "A.pdf", "The owner's own made-up copy")
        let (_, result) = try move(t)
        #expect(result.filings.isEmpty)
        #expect(result.nameTaken == 1)
        #expect(try t.f.names(in: "Bank & Tax/Insurance") == ["A.pdf"])
        #expect(try String(contentsOf: t.f.url("Apartment/Insurance", "A.pdf"), encoding: .utf8) == "The owner's own made-up copy")
    }
}
