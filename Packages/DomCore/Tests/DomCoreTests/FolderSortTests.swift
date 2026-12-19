@testable import DomCore
import Foundation
import Testing

struct FolderSortTests {
    static let name = "2026-10-28 · Lichtwerke · Electricity bill · October.pdf"
    static let now = Date(timeIntervalSince1970: 1_793_481_243)

    func filed(
        _ f: DomFixture, _ folderName: String, _ name: String, suggested: String? = nil, text: String? = nil
    ) throws -> DocumentDetails {
        try f.makeFolder(folderName)
        return try f.document(folderName, name, state: .filed, text: text ?? "Made-up letter \(folderName) \(name)", suggested: suggested)
    }

    func items(_ f: DomFixture, under path: String) throws -> [LibraryItem] {
        try f.library().items(under: path)
    }

    // MARK: Proposals

    @Test func aLetterGetsItsNewNameAndSuggestedPlace() throws {
        let f = try DomFixture()
        try f.makeFolder("Car/Insurance")
        let details = try filed(f, "Car/Kestrel", "Scan.pdf", suggested: "car/insurance")
        let paths = try f.folder.folderPaths()

        let proposal = try #require(FolderSort.proposal(for: details, folderPaths: paths))
        #expect(proposal.fromFolder == "Car/Kestrel")
        #expect(proposal.fromName == "Scan.pdf")
        #expect(proposal.toFolder == "Car/Insurance")
        #expect(proposal.toName == Self.name)
        #expect(proposal.moves)
        #expect(!proposal.isNewFolder)
    }

    @Test func aNewSubfolderIsMarkedAndAMissingTopFolderKeepsThePlace() throws {
        let f = try DomFixture()
        let details = try filed(f, "Car", Self.name, suggested: "Car/Parking")
        let paths = try f.folder.folderPaths()
        let proposal = try #require(FolderSort.proposal(for: details, folderPaths: paths))
        #expect(proposal.toFolder == "Car/Parking")
        #expect(proposal.isNewFolder)

        var garden = details
        garden.suggestedFolder = "Garden/Shed"
        #expect(FolderSort.proposal(for: garden, folderPaths: paths) == nil, "Name fits, and Garden isn't a folder")
    }

    @Test func aLetterThatFitsGetsNoProposalEvenWithANumberFromAClash() throws {
        let f = try DomFixture()
        let paths = try f.folder.folderPaths()
        let fits = try filed(f, "Car", Self.name, suggested: "Car")
        #expect(FolderSort.proposal(for: fits, folderPaths: paths) == nil)
        let clash = try filed(f, "Car", "2026-10-28 · Lichtwerke · Electricity bill · October (2).pdf", text: "Another made-up letter")
        #expect(FolderSort.proposal(for: clash, folderPaths: paths) == nil)
        let renamed = try filed(f, "Car", "2026-10-28 · Lichtwerke · Electricity bill · October (draft).pdf", text: "A third made-up letter")
        #expect(FolderSort.proposal(for: renamed, folderPaths: paths)?.toName == Self.name)
    }

    @Test func toReadLeavesOutLettersReadAgainLatelyOrWaitingForARequest() throws {
        let f = try DomFixture()
        let old = try filed(f, "Car", "A.pdf")
        var fresh = try filed(f, "Car", "B.pdf")
        fresh.rereadAt = Self.now.addingTimeInterval(-3_600)
        var waiting = try filed(f, "Car", "C.pdf")
        waiting.readAgain = Self.now
        var yesterday = try filed(f, "Car", "D.pdf")
        yesterday.rereadAt = Self.now.addingTimeInterval(-FolderSort.freshFor)

        #expect(FolderSort.toRead([old, fresh, waiting, yesterday], now: Self.now) == [old.id, yesterday.id])
    }

    @Test func theListCountsFittingOwnFilesAndNotRead() throws {
        let f = try DomFixture()
        try f.makeFolder("Car/Insurance")
        let moves = try filed(f, "Car/Kestrel", "Scan.pdf", suggested: "Car/Insurance")
        _ = try filed(f, "Car", Self.name, text: "A made-up letter that fits")
        let notRead = try filed(f, "Car", "Old.pdf", text: "A made-up letter not read")
        try f.file("Car", "My own notes.pdf", "The owner's own made-up notes")
        try f.document("Inbox", "Inbox.pdf", text: "A made-up Inbox letter")

        let list = FolderSort.list(try items(f, under: "Car"), folderPaths: try f.folder.folderPaths(), notRead: [notRead.id])
        #expect(list.proposals.map(\.id) == [moves.id])
        #expect(list.fitting == 1)
        #expect(list.ownFiles == 1)
        #expect(list.notRead == 1)
        #expect(list.footer == "1 letter already fits. 1 of your own files stays as it is. 1 letter wasn't read again and stays as it is.")
        #expect(SortList(fitting: 18, ownFiles: 3, notRead: 4).footer
            == "18 letters already fit. 3 of your own files stay as they are. 4 letters weren't read again and stay as they are.")
    }

    @Test func aLaterLetterWithTheSameNewNameInTheSamePlaceStays() throws {
        let f = try DomFixture()
        try f.makeFolder("Car/Insurance")
        let first = try filed(f, "Car/Kestrel", "A.pdf", suggested: "Car/Insurance", text: "A made-up letter")
        _ = try filed(f, "Car/Kestrel", "B.pdf", suggested: "car/insurance", text: "Another made-up letter")
        let elsewhere = try filed(f, "Car/Kestrel", "C.pdf", text: "A third made-up letter")

        let list = FolderSort.list(try items(f, under: "Car"), folderPaths: try f.folder.folderPaths(), notRead: [])
        #expect(list.proposals.map(\.id) == [first.id, elsewhere.id])
        #expect(list.sameName == 1)
        #expect(list.footer == "1 letter stays as it is because another gets the same name in the same place.")
        #expect(SortList(sameName: 2).footer == "2 letters stay as they are because others get the same names in the same place.")
    }

    @Test func aProposalStillHoldsOnlyWhileTheLetterIsUnchanged() throws {
        let f = try DomFixture()
        let details = try filed(f, "Car", "Scan.pdf", suggested: "Apartment")
        let paths = try f.folder.folderPaths()
        let proposal = try #require(FolderSort.proposal(for: details, folderPaths: paths))
        #expect(FolderSort.stillHolds(proposal, details: details, folderPaths: paths))

        var moved = details
        moved.folder = "Work"
        var edited = details
        edited.subject = "November"
        var gone = details
        gone.state = .ready
        for changed in [moved, edited, gone] {
            #expect(!FolderSort.stillHolds(proposal, details: changed, folderPaths: paths))
        }
        #expect(!FolderSort.stillHolds(proposal, details: nil, folderPaths: paths))
    }

    // MARK: Who reads and the split

    @Test func theSplitFollowsTheGatePerLetter() throws {
        let f = try DomFixture()
        let bill = try filed(f, "Car", "A.pdf")
        let doctor = try filed(f, "Car", "B.pdf", text: "Made-up letter from the Arztpraxis")
        let health = try filed(f, "Health", "C.pdf")
        let texts = [doctor.id: "Rechnung der Arztpraxis Beispiel"]

        let split = FolderSort.split(
            [bill, doctor, health], text: { texts[$0] }, excluded: ReadingChoice.defaultExcludedFolders, mePapers: true
        )
        #expect(split.online == 1)
        #expect(split.local == 2)
    }

    @Test func aMacReaderCountsWhenSeenWithinHalfAnHourAndNotPausedOrThisDevice() {
        var heartbeat = ReaderHeartbeat(hostName: "Mac", heartbeat: Self.now.addingTimeInterval(-29 * 60), lastReadAt: nil)
        #expect(!FolderSort.macReads(heartbeat, except: nil, now: Self.now), "Dom Sorter names no reader")
        heartbeat.readerID = "mac"
        #expect(FolderSort.macReads(heartbeat, except: nil, now: Self.now))
        #expect(!FolderSort.macReads(heartbeat, except: "mac", now: Self.now))
        #expect(!FolderSort.macReads(heartbeat, except: nil, now: Self.now.addingTimeInterval(2 * 60)))
        heartbeat.state = .paused
        #expect(!FolderSort.macReads(heartbeat, except: nil, now: Self.now))
        #expect(!FolderSort.macReads(nil, except: nil, now: Self.now))
    }

    @Test func theRunEndsAfterTwoMinutesWithoutALetterOrFifteenInAll() {
        let start = Self.now
        #expect(!SortLimits.isOver(started: start, lastProgress: start, now: start.addingTimeInterval(119)))
        #expect(SortLimits.isOver(started: start, lastProgress: start, now: start.addingTimeInterval(120)))
        let late = start.addingTimeInterval(14 * 60)
        #expect(!SortLimits.isOver(started: start, lastProgress: late, now: late.addingTimeInterval(59)))
        #expect(SortLimits.isOver(started: start, lastProgress: late, now: start.addingTimeInterval(15 * 60)))
    }

    // MARK: Apply

    @Test func applyMovesTheTickedLettersAndATakenNameStays() throws {
        let f = try DomFixture()
        try f.makeFolder("Car/Insurance")
        let first = try filed(f, "Car/Kestrel", "A.pdf", suggested: "Car/Insurance", text: "Made-up letter A")
        var second = try filed(f, "Car/Kestrel", "B.pdf", suggested: "Car/Insurance", text: "Made-up letter B")
        second.subject = "November"
        try f.store.write(second)
        try f.file("Car/Insurance", "2026-10-28 · Lichtwerke · Electricity bill · November.pdf", "The owner's own made-up copy")
        let items = try items(f, under: "Car")
        let list = FolderSort.list(items, folderPaths: try f.folder.folderPaths(), notRead: [])
        #expect(list.proposals.count == 2)

        let applied = Filer(folder: f.folder).apply(list.proposals, items: items)
        #expect(applied.filings.map(\.id) == [first.id])
        #expect(applied.taken.map(\.id) == [second.id])
        #expect(try f.names(in: "Car/Kestrel") == ["B.pdf"])
        #expect(applied.message
            == "Sorted 1 of 2. 1 stayed in Car › Kestrel because a file with the same name is already in Car › Insurance.")
    }

    @Test func applySkipsALetterChangedSinceTheList() throws {
        let f = try DomFixture()
        var details = try filed(f, "Car", "A.pdf", suggested: "Apartment")
        let items = try items(f, under: "Car")
        let list = FolderSort.list(items, folderPaths: try f.folder.folderPaths(), notRead: [])
        details.subject = "Changed on another device"
        try f.store.write(details)

        let applied = Filer(folder: f.folder).apply(list.proposals, items: items)
        #expect(applied.filings.isEmpty)
        #expect(applied.others == 1)
        #expect(try f.names(in: "Car") == ["A.pdf"])
        #expect(applied.message == "1 letter stayed where it is.")
    }

    @Test func applyCountsACorrectionTheDetailsFileDoesNotHaveYet() throws {
        let f = try DomFixture()
        let details = try filed(f, "Car", "A.pdf")
        try CorrectionStore(folder: f.folder).set(.sender, to: .string("Nordwerke"), for: details.id)
        let items = try items(f, under: "Car")
        let list = FolderSort.list(items, folderPaths: try f.folder.folderPaths(), notRead: [])
        #expect(list.proposals.first?.toName.contains("Nordwerke") == true)

        let applied = Filer(folder: f.folder).apply(list.proposals, items: items)
        #expect(applied.filings.map(\.id) == [details.id])
    }

    @Test func messages() {
        let filing = Filing(
            id: DocumentID(hex: String(repeating: "a", count: 64))!, from: URL(filePath: "/a"), to: URL(filePath: "/b"),
            folder: "Car", stateBefore: .filed, folderBefore: "Car", fileNameBefore: "a"
        )
        #expect(SortApplied(filings: [filing]).message == "Sorted 1 letter")
        #expect(SortApplied(filings: Array(repeating: filing, count: 6)).message == "Sorted 6 letters")
        #expect(SortApplied(filings: [filing], others: 2).message == "Sorted 1 of 3. 2 stayed where they are.")
    }
}
