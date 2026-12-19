import DomCore
@testable import DomSorting
import Foundation
import Testing

/// The Sorter on the iPhone (`SorterScope.claimed`): first reads of new letters it claimed, nothing else.
struct SorterClaimedScopeTests {
    static let me = ChoiceSetup.reader.id
    static let mac = "M-mac"

    func phone(_ choice: ReadingChoice = ReadingChoice(reader: .mistral)) throws -> ChoiceSetup {
        try ChoiceSetup(place: .iPhone, choice: choice)
    }

    func id(_ s: ChoiceSetup, _ name: String = "Scan.pdf") throws -> DocumentID {
        try DocumentID.of(fileAt: s.h.inboxURL(name))
    }

    @discardableResult
    func claim(_ s: ChoiceSetup, _ name: String = "Scan.pdf", by installID: String = Self.me, minute: Double = 0) throws -> ReadClaim {
        let claim = ReadClaim(installID: installID, device: installID == Self.me ? .iPhone : .mac, claimedAt: at(minute))
        #expect(try ReadClaimStore(folder: s.h.folder).create(claim, for: try id(s, name)))
        return claim
    }

    func at(_ minute: Double) -> Date { Harness.today.addingTimeInterval(minute * 60) }

    /// A named Mac reader's `sorter.json`, last written at `minute`.
    func macHeartbeat(_ s: ChoiceSetup, minute: Double, state: ReaderState = .idle) throws {
        var heartbeat = ReaderHeartbeat(hostName: "Made-up Mac", heartbeat: at(minute), lastReadAt: nil)
        heartbeat.readerID = Self.mac
        heartbeat.readerName = "Made-up Mac"
        heartbeat.state = state
        try heartbeat.write(in: s.h.folder)
    }

    var noSorterJSON: (ChoiceSetup) -> Bool {
        { !FileManager.default.fileExists(atPath: $0.h.folder.readerStatusURL.path(percentEncoded: false)) }
    }

    // MARK: Which letters

    @Test func itsOwnFreshClaimIsReadNamedInInboxAndWritesNoSorterJSON() async throws {
        let s = try phone()
        try s.h.inboxFile("Scan.pdf", "Made-up electricity bill")
        try claim(s)
        try macHeartbeat(s, minute: 0)
        let before = try Data(contentsOf: s.h.folder.readerStatusURL)
        await s.passes(s.sorter(), at: [1])

        let details = try #require(try s.details(named: "Scan.pdf"))
        #expect(details.state == .ready)
        #expect(details.readWith == ReadWith(model: MistralReader.id, ocr: false, place: .iPhone))
        #expect(details.done.renamed)
        #expect(!details.done.tagged, "Tags are left for the Mac")
        #expect(try s.h.inboxNames() != ["Scan.pdf"], "Renamed inside Inbox")
        #expect(try Data(contentsOf: s.h.folder.readerStatusURL) == before, "The Mac's sorter.json is never written")
    }

    @Test func itWritesNoSorterJSONOfItsOwn() async throws {
        let s = try phone()
        try s.h.inboxFile("Scan.pdf", "Made-up electricity bill")
        await s.passes(s.sorter(), at: [0])
        #expect(try s.details(named: "Scan.pdf")?.state == .ready)
        #expect(noSorterJSON(s))
    }

    @Test func itsOwnStaleClaimIsLeftForTheMac() async throws {
        let s = try phone()
        try s.h.inboxFile("Scan.pdf", "Made-up electricity bill")
        let mine = try claim(s)
        await s.passes(s.sorter(), at: [31])

        #expect(try s.h.details().isEmpty)
        #expect(s.online.calls.isEmpty)
        #expect(ReadClaimStore(folder: s.h.folder).find(try id(s)) == .claim(mine))
    }

    @Test(arguments: [0.0, 40])
    func anotherDevicesClaimFreshOrStaleIsNeverRead(minute: Double) async throws {
        let s = try phone()
        try s.h.inboxFile("Scan.pdf", "Made-up electricity bill")
        let theirs = try claim(s, by: Self.mac)
        await s.passes(s.sorter(), at: [minute])

        #expect(try s.h.details().isEmpty)
        #expect(s.online.calls.isEmpty)
        #expect(ReadClaimStore(folder: s.h.folder).find(try id(s)) == .claim(theirs))
    }

    @Test func aLetterGivenUpIsNotReadAgain() async throws {
        let s = try phone()
        try s.h.inboxFile("Scan.pdf", "Made-up electricity bill")
        let mine = try claim(s)
        try ReadClaimStore(folder: s.h.folder).release(mine, for: try id(s))
        await s.passes(s.sorter(), at: [1])

        #expect(try s.h.details().isEmpty)
        #expect(s.online.calls.isEmpty)
    }

    @Test func aLetterWithDetailsIsTheMacs() async throws {
        let s = try phone()
        try s.h.inboxFile("Scan.pdf", "Made-up electricity bill")
        try claim(s)
        try DetailsStore(folder: s.h.folder).write(DocumentDetails(
            id: try id(s), state: .reading, folder: DomFolder.inboxName, fileName: "Scan.pdf", fileSize: 24,
            originalFileName: "Scan.pdf", addedAt: Harness.today
        ))
        await s.passes(s.sorter(), at: [1])
        #expect(try s.details(named: "Scan.pdf")?.state == .reading)
        #expect(s.online.calls.isEmpty)
    }

    @Test func detailsStillInICloudAreTheMacs() async throws {
        let s = try phone()
        try s.h.inboxFile("Scan.pdf", "Made-up electricity bill")
        let details = s.h.folder.detailsURL(for: try id(s))
        try FileManager.default.createDirectory(at: details.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: CloudPlaceholder.placeholderURL(for: details))
        await s.passes(s.sorter(), at: [0])

        #expect(s.online.calls.isEmpty)
        #expect(try s.h.inboxNames() == ["Scan.pdf"])
        #expect(ReadClaimStore(folder: s.h.folder).find(try id(s)) == .none)
    }

    @Test func withoutAHouseholdChoiceItReadsNothing() async throws {
        let s = try phone()
        s.h.settings.choice = nil
        s.h.settings.model = "mistral"
        s.h.model.reachable = true
        try s.h.inboxFile("Scan.pdf", "Made-up electricity bill")
        await s.passes(s.sorter(), at: [0])
        #expect(try s.h.details().isEmpty)
        #expect(ReadClaimStore(folder: s.h.folder).find(try id(s)) == .none)
    }

    @Test func itsOwnClaimAboutToGoStaleIsLeftForTheMac() async throws {
        let s = try phone()
        try s.h.inboxFile("Scan.pdf", "Made-up electricity bill")
        try claim(s)
        await s.passes(s.sorter(), at: [29.9])
        #expect(try s.h.details().isEmpty, "Two answers could outlast the claim")
        #expect(s.online.calls.isEmpty)
    }

    @Test func photosAndOtherFilesAreTheMacs() async throws {
        let s = try phone()
        try s.h.inboxFile("Photo.jpg", "not really a photo")
        try s.h.inboxFile("Notes.txt", "Made-up notes")
        await s.passes(s.sorter(), at: [0])
        #expect(try s.h.details().isEmpty)
        #expect(try s.h.inboxNames() == ["Notes.txt", "Photo.jpg"])
    }

    @Test func unclaimedLettersWaitWhileAMacReaderIsOn() async throws {
        let s = try phone()
        try s.h.inboxFile("Scan.pdf", "Made-up electricity bill")
        try macHeartbeat(s, minute: 0)
        let letter = try id(s)
        let sorter = s.sorter()
        await s.passes(sorter, at: [5])
        #expect(try s.h.details().isEmpty)
        #expect(ReadClaimStore(folder: s.h.folder).find(letter) == .none)

        await s.passes(sorter, at: [31])
        #expect(try s.details(named: "Scan.pdf")?.state == .ready, "The Mac has been away for 30 minutes")
        #expect(ReadClaimStore(folder: s.h.folder).find(letter) == .claim(ReadClaim(installID: Self.me, device: .iPhone, claimedAt: at(31))))
    }

    @Test(arguments: [ReaderState.paused, .off])
    func unclaimedLettersAreReadWhileTheMacReaderIsPausedOrOff(state: ReaderState) async throws {
        let s = try phone()
        try s.h.inboxFile("Scan.pdf", "Made-up electricity bill")
        try macHeartbeat(s, minute: 0, state: state)
        await s.passes(s.sorter(), at: [1])
        #expect(try s.details(named: "Scan.pdf")?.state == .ready)
    }

    @Test func itsOwnClaimsComeFirst() async throws {
        let s = try phone()
        try s.h.inboxFile("A.pdf", "Made-up water bill")
        try s.h.inboxFile("B.pdf", "Made-up electricity bill")
        try claim(s, "B.pdf")
        await s.passes(s.sorter(), at: [1])

        #expect(s.online.calls.count == 2)
        #expect(s.online.calls.first?.dropFirst().first?.content.contains("electricity") == true)
    }

    @Test func nothingIsReadWhileDomSorterReads() async throws {
        let s = try phone()
        try s.h.inboxFile("Scan.pdf", "Made-up electricity bill")
        try claim(s)
        try ReaderHeartbeat(hostName: "Made-up Mac", heartbeat: at(0), lastReadAt: nil).write(in: s.h.folder)
        let sorter = s.sorter()
        await s.passes(sorter, at: [1])

        #expect(await sorter.status.activity == .oldSorterReading)
        #expect(try s.h.details().isEmpty)
        #expect(s.online.calls.isEmpty)
    }

    // MARK: Giving a letter up

    @Test func applesRefusalReleasesTheClaimWithoutAnAttempt() async throws {
        let s = try phone(ReadingChoice(reader: .apple))
        let apple = RecordingOnlineReader()
        apple.listed = [ReaderKind.appleModel]
        apple.script = [AppleReaderError.refused]
        try s.h.inboxFile("Scan.pdf", "Made-up electricity bill")
        let mine = try claim(s)
        let sorter = s.sorter(apple: apple)
        await s.passes(sorter, at: [1, 2])

        #expect(try s.h.details().isEmpty, "Not counted: nothing needs a look")
        #expect(apple.calls.count == 1, "Not asked again")
        #expect(ReadClaimStore(folder: s.h.folder).find(try id(s)) == .none)
        var released = mine
        released.released = true
        #expect(try Data(contentsOf: s.h.folder.claimURL(for: try id(s))).isEmpty == false)
        #expect(try JSONDecoder.iso.decode(ReadClaim.self, from: Data(contentsOf: s.h.folder.claimURL(for: try id(s)))) == released)
        #expect(await sorter.status.activity == .allSorted)
    }

    @Test func applesAINotReadyWaitsAndKeepsTheClaim() async throws {
        let s = try phone(ReadingChoice(reader: .apple))
        let apple = RecordingOnlineReader()
        apple.listed = [ReaderKind.appleModel]
        apple.script = [AppleReaderError.notReady, AppleReaderError.notReady]
        try s.h.inboxFile("Scan.pdf", "Made-up electricity bill")
        let mine = try claim(s)
        let sorter = s.sorter(apple: apple)
        await s.passes(sorter, at: [1, 2])

        #expect(await sorter.status.activity == .waitingForAI(.appleNotReady))
        #expect(try s.h.details().isEmpty)
        #expect(ReadClaimStore(folder: s.h.folder).find(try id(s)) == .claim(mine))
        await s.passes(sorter, at: [3])
        #expect(try s.details(named: "Scan.pdf")?.state == .ready, "Read once it is ready")
    }

    @Test func anExcludedLetterWithNoLocalReaderIsLeftForTheMacAndTheOthersAreRead() async throws {
        let s = try phone()
        s.firstReads.installed = []
        s.local.installed = []
        try s.h.inboxFile("A.pdf", "Made-up appointment at the Zahnarztpraxis Sonnenschein")
        try s.h.inboxFile("B.pdf", "Made-up electricity bill")
        try claim(s, "A.pdf")
        try claim(s, "B.pdf")
        let sorter = s.sorter()
        await s.passes(sorter, at: [1])

        #expect(try s.details(named: "A.pdf") == nil)
        #expect(ReadClaimStore(folder: s.h.folder).find(try id(s, "A.pdf")) == .none, "Released: the Mac reads it")
        #expect(try s.details(named: "B.pdf")?.readWith?.model == MistralReader.id)
        #expect(!s.online.texts.contains { $0.contains("Zahnarztpraxis") })
        #expect(await sorter.status.activity == .allSorted)
    }

    @Test func withNoKeyAndNoAppleItReadsNothingAndGivesItsClaimsUp() async throws {
        let s = try phone()
        s.online.listed = []
        s.firstReads.installed = []
        try s.h.inboxFile("Scan.pdf", "Made-up electricity bill")
        try claim(s)
        await s.passes(s.sorter(), at: [1])

        #expect(try s.h.details().isEmpty)
        #expect(ReadClaimStore(folder: s.h.folder).find(try id(s)) == .none)
    }

    // MARK: Skipped steps

    @Test func cardsReadAgainTidyGuessesAndUpkeepStayOnTheMac() async throws {
        let s = try phone()
        var readAgain = try s.filed("Made-up filed letter about a premium", in: "Car", number: 1)
        readAgain.readAgain = Harness.today
        try DetailsStore(folder: s.h.folder).write(readAgain)
        try ChoiceSetup.policyCard(s)
        try s.filed("A made-up letter about a premium", in: "Car", number: 3)
        await s.passes(s.sorter(), at: [0, 15, 30])

        #expect(s.online.calls.isEmpty)
        #expect(s.local.calls.isEmpty, "No card step, tidy guess or topic question")
        #expect(s.firstReads.calls.isEmpty)
        #expect(try DetailsStore(folder: s.h.folder).read(readAgain.id)?.readAgain == Harness.today, "Read again waits for the Mac")
        #expect(noSorterJSON(s))
    }

    // MARK: Privacy

    /// The privacy test in the iPhone's scope: every new letter claimed, the online AI sees only the allowed ones; the
    /// excluded ones are read with Apple's AI, the number step and topic questions ask only the local-only router, and
    /// the steps that stay on the Mac (a filed Health letter asked to be read again, cards, tidy guesses) ask nobody.
    @Test func theOnlineReaderNeverSeesAnExcludedLetterNorAnyOtherStep() async throws {
        let s = try phone()
        let folder = s.h.folder
        try RuleStore(folder: folder).add(SortingRule(folder: FolderPath(path: "Health")!, when: .init(words: "Beihilfestelle")))
        try RuleStore(folder: folder).add(SortingRule(kind: .from, name: "Finanzamt", folder: FolderPath(path: "Car")!))
        var flat = try CardStore(folder: folder).create(kind: .home, title: "Flat Lindenstraße", inTopFolder: "Apartment")
        flat.file.setValue("Lichtwerke", atLine: try #require(flat.slot("electricity")?.field("provider")).line)
        try CardStore(folder: folder).write(flat)
        s.local.topicAnswer = #"{"topic": "Fines"}"#

        let letters = [
            "1.pdf": "Made-up notice from the Beihilfestelle Nord",
            "2.pdf": "Made-up appointment at the Zahnarztpraxis Sonnenschein",
            "3.pdf": "Made-up note: your Reisepass is ready",
            "4.pdf": NumberSorterTests.bill,
            "5.pdf": "Made-up company tax letter",
        ]
        for (name, text) in letters {
            try s.h.inboxFile(name, text)
            try claim(s, name)
        }
        var filedHealth = try s.filed("Made-up filed letter QX-FILED-HEALTH", in: "Health/Doctor", number: 1)
        filedHealth.readAgain = Harness.today
        try DetailsStore(folder: folder).write(filedHealth)
        try ChoiceSetup.policyCard(s)
        try s.filed("A made-up letter about a premium", in: "Car/Kestrel", number: 3)

        await s.passes(s.sorter(), at: [0, 3, 15, 29])

        for text in s.online.texts {
            for word in SorterGateTests.excluded {
                #expect(!text.contains(word), "An excluded letter reached the online reader")
            }
        }
        func isFirstRead(_ call: [ChatMessage]) -> Bool {
            call.first?.content.hasPrefix("You read one letter or document for Dom, the owner's personal home organiser. Today is") == true
        }
        #expect(s.online.calls.allSatisfy(isFirstRead), "Only first reads go online")
        #expect(s.firstReads.calls.allSatisfy(isFirstRead), "No other step gets the full router")
        #expect(!s.local.calls.contains(where: isFirstRead), "First reads go through the full router")
        let onlineLetters = Set(s.online.calls.compactMap { $0.dropFirst().first?.content })
        #expect(onlineLetters.contains { $0.contains("Kundennummer") }, "The allowed letters do go online")
        #expect(onlineLetters.contains { $0.contains("company tax letter") })

        let firstReadTexts = s.firstReads.calls.flatMap { $0.map(\.content) }
        for word in SorterGateTests.excluded.dropLast() {
            #expect(firstReadTexts.contains { $0.contains(word) }, "Read with Apple's AI instead")
        }
        let everyText = (s.online.calls + s.firstReads.calls + s.local.calls).flatMap { $0.map(\.content) }
        #expect(!everyText.contains { $0.contains("QX-FILED-HEALTH") }, "Read again stays on the Mac")
        #expect(!everyText.contains { $0.contains("car insurance policy") }, "The card step stays on the Mac")
        #expect(!everyText.contains { $0.contains("about a premium") }, "Tidy guesses stay on the Mac")
        #expect(s.local.pickCalls.contains { $0[1].content.contains("Kundennummer") }, "The number step asked locally")
        #expect(!s.local.topicCalls.isEmpty, "The topic question asked locally")
        #expect(try s.h.details().filter { $0.folder == DomFolder.inboxName }.allSatisfy { $0.state == .ready })
        #expect(try s.h.details().filter { $0.folder == DomFolder.inboxName }.count == 5)
    }
}

private extension JSONDecoder {
    static var iso: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
