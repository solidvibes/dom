import DomCore
@testable import DomSorting
import Foundation
import Testing

/// Read once: the Sorter claims a new letter before its first read and leaves letters another device claimed.
struct SorterClaimTests {
    static let macReads = ReadingChoice(reader: .ollama, ollamaModel: "mistral")
    static let phone = "B-phone"

    func letterID(_ s: ChoiceSetup, _ name: String = "Scan.pdf") throws -> DocumentID {
        try DocumentID.of(fileAt: s.h.inboxURL(name))
    }

    @discardableResult
    func claim(_ s: ChoiceSetup, by installID: String, at date: Date, released: Bool = false) throws -> ReadClaim {
        let claim = ReadClaim(installID: installID, device: .iPhone, claimedAt: date)
        #expect(try ReadClaimStore(folder: s.h.folder).create(claim, for: try letterID(s)))
        if released { try ReadClaimStore(folder: s.h.folder).release(claim, for: try letterID(s)) }
        return claim
    }

    func isRead(_ s: ChoiceSetup) throws -> Bool {
        try s.details(named: "Scan.pdf")?.state == .ready
    }

    @Test func theMacClaimsALetterBeforeReadingIt() async throws {
        let s = try ChoiceSetup(choice: Self.macReads)
        try s.h.inboxFile("Scan.pdf", "Made-up electricity bill")
        let id = try letterID(s)
        await s.passes(s.sorter(), at: [0])

        #expect(try isRead(s))
        #expect(ReadClaimStore(folder: s.h.folder).find(id) == .claim(ReadClaim(installID: ChoiceSetup.reader.id, device: .mac, claimedAt: Harness.today)))
    }

    @Test func aFreshClaimOfAnotherDeviceLeavesTheLetterAlone() async throws {
        let s = try ChoiceSetup(choice: Self.macReads)
        try s.h.inboxFile("Scan.pdf", "Made-up electricity bill")
        let theirs = try claim(s, by: Self.phone, at: Harness.today)
        await s.passes(s.sorter(), at: [0, 10, 29])

        #expect(try s.h.details().isEmpty)
        #expect(try s.h.inboxNames() == ["Scan.pdf"])
        #expect(s.h.model.calls.isEmpty)
        #expect(ReadClaimStore(folder: s.h.folder).find(try letterID(s)) == .claim(theirs), "Never changed by another device")
    }

    @Test func aStaleClaimLetsTheNamedMacRead() async throws {
        let s = try ChoiceSetup(choice: Self.macReads)
        try s.h.inboxFile("Scan.pdf", "Made-up electricity bill")
        try claim(s, by: Self.phone, at: Harness.today)
        await s.passes(s.sorter(), at: [30])
        #expect(try isRead(s))
    }

    @Test func itsOwnClaimIsReadAfterARestart() async throws {
        let s = try ChoiceSetup(choice: Self.macReads)
        try s.h.inboxFile("Scan.pdf", "Made-up electricity bill")
        try claim(s, by: ChoiceSetup.reader.id, at: Harness.today)
        await s.passes(s.sorter(), at: [1])
        #expect(try isRead(s))
    }

    @Test func aReleasedClaimCountsAsNoClaim() async throws {
        let s = try ChoiceSetup(choice: Self.macReads)
        try s.h.inboxFile("Scan.pdf", "Made-up electricity bill")
        let id = try letterID(s)
        try claim(s, by: Self.phone, at: Harness.today, released: true)
        let before = try Data(contentsOf: s.h.folder.claimURL(for: id))
        await s.passes(s.sorter(), at: [0])

        #expect(try isRead(s))
        #expect(try Data(contentsOf: s.h.folder.claimURL(for: id)) == before, "The released claim stays as it was")
    }

    @Test func aClaimThisBuildCantReadCountsAsTaken() async throws {
        let s = try ChoiceSetup(choice: Self.macReads)
        try s.h.inboxFile("Scan.pdf", "Made-up electricity bill")
        try FileManager.default.createDirectory(at: s.h.folder.claimsFolder, withIntermediateDirectories: true)
        try Data(#"{"installID": "C-new", "device": "watch", "claimedAt": "2026-10-31T11:00:00Z", "released": false}"#.utf8)
            .write(to: s.h.folder.claimURL(for: try letterID(s)))
        await s.passes(s.sorter(), at: [0, 40])

        #expect(try s.h.details().isEmpty)
        #expect(s.h.model.calls.isEmpty)
    }

    @Test func aClaimStillDownloadingWaits() async throws {
        let s = try ChoiceSetup(choice: Self.macReads)
        try s.h.inboxFile("Scan.pdf", "Made-up electricity bill")
        try FileManager.default.createDirectory(at: s.h.folder.claimsFolder, withIntermediateDirectories: true)
        try Data().write(to: CloudPlaceholder.placeholderURL(for: s.h.folder.claimURL(for: try letterID(s))))
        await s.passes(s.sorter(), at: [0])
        #expect(try s.h.details().isEmpty)
    }

    // MARK: The Mac's grace period

    @Test(arguments: [ReadingChoice(reader: .mistral, ollamaModel: "mistral"), ReadingChoice(reader: .apple)])
    func whileAnIPhoneReadsTheMacWaitsTwoMinutesFromFirstSeeingTheLetter(choice: ReadingChoice) async throws {
        let s = try ChoiceSetup(choice: choice)
        let apple = RecordingOnlineReader()
        apple.listed = [ReaderKind.appleModel]
        try s.h.inboxFile("Scan.pdf", "Made-up electricity bill")
        let id = try letterID(s)
        let sorter = s.sorter(apple: apple)
        await s.passes(sorter, at: [10, 11.9])

        #expect(try s.h.details().isEmpty)
        #expect(ReadClaimStore(folder: s.h.folder).find(id) == .none, "No claim during the grace period")
        await s.passes(sorter, at: [12])
        #expect(try isRead(s))
        #expect(ReadClaimStore(folder: s.h.folder).find(id) == .claim(ReadClaim(
            installID: ChoiceSetup.reader.id, device: .mac, claimedAt: Harness.today.addingTimeInterval(12 * 60)
        )))
    }

    @Test func aClaimThatArrivesDuringTheGracePeriodWins() async throws {
        let s = try ChoiceSetup()
        try s.h.inboxFile("Scan.pdf", "Made-up electricity bill")
        let sorter = s.sorter()
        await s.passes(sorter, at: [0])
        try claim(s, by: Self.phone, at: Harness.today.addingTimeInterval(60))
        await s.passes(sorter, at: [3, 10])

        #expect(try s.h.details().isEmpty)
        #expect(s.online.calls.isEmpty)
    }

    @Test func theIPhoneHasNoGracePeriodAndClaimsAsAnIPhone() async throws {
        let s = try ChoiceSetup(place: .iPhone)
        try s.h.inboxFile("Scan.pdf", "Made-up electricity bill")
        let id = try letterID(s)
        await s.passes(s.sorter(), at: [0])

        #expect(try s.details(named: "Scan.pdf")?.readWith == ReadWith(model: MistralReader.id, ocr: false, place: .iPhone))
        #expect(ReadClaimStore(folder: s.h.folder).find(id) == .claim(ReadClaim(
            installID: ChoiceSetup.reader.id, device: .iPhone, claimedAt: Harness.today
        )))
    }

    @Test func withoutAHouseholdChoiceThereAreNoClaims() async throws {
        let h = try Harness()
        try h.inboxFile("Scan.pdf", "Made-up electricity bill")
        await h.sorter(reader: ChoiceSetup.reader).sortInbox()

        #expect(try h.details().first?.state == .ready)
        #expect(!FileManager.default.fileExists(atPath: h.folder.claimsFolder.path(percentEncoded: false)))
    }
}
