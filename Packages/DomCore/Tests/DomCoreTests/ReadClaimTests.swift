@testable import DomCore
import Foundation
import Synchronization
import Testing

struct ReadClaimTests {
    let id = DocumentID(hex: String(repeating: "2e", count: 32))!
    static let now = Date(timeIntervalSince1970: 1_800_000_000)
    static let phone = ReadClaim(installID: "B-phone", device: .iPhone, claimedAt: now)
    static let mac = ReadClaim(installID: "A-mac", device: .mac, claimedAt: now + 5)

    private func folder() throws -> (DomFolder, TempFolder) {
        let temp = try TempFolder()
        let folder = DomFolder(root: temp.url)
        try folder.setUp()
        return (folder, temp)
    }

    private func version(_ claim: ReadClaim, in temp: TempFolder, local: Bool = true) throws -> ConflictVersions.Version {
        let url = temp.url.appending(path: "\(UUID().uuidString).json")
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(claim).write(to: url)
        return .init(url: url, modified: claim.claimedAt, isLocal: local)
    }

    @Test func noClaimFileIsNoClaim() throws {
        let (folder, temp) = try folder()
        _ = temp
        #expect(ReadClaimStore(folder: folder).find(id) == .none)
    }

    @Test func aClaimThisBuildCantReadIsTakenNotNone() throws {
        let (folder, temp) = try folder()
        let store = ReadClaimStore(folder: folder)
        try FileManager.default.createDirectory(at: folder.claimsFolder, withIntermediateDirectories: true)
        try Data(#"{"installID": "C-new", "device": "watch"}"#.utf8).write(to: folder.claimURL(for: id))
        #expect(store.find(id) == .unreadable)

        let other = DocumentID(hex: String(repeating: "3f", count: 32))!
        #expect(try store.create(Self.phone, for: other))
        let fake = ConflictVersionsTests.FakeVersions()
        let broken = temp.url.appending(path: "broken.json")
        try Data("not a claim".utf8).write(to: broken)
        fake.versions = [.init(url: broken, modified: Self.now, isLocal: true)]
        #expect(ReadClaimStore(folder: folder, conflicts: fake.seam(currentModified: Self.now)).find(other) == .unreadable)
    }

    @Test func theFirstClaimWinsAndASecondIsRefused() throws {
        let (folder, temp) = try folder()
        _ = temp
        let store = ReadClaimStore(folder: folder)
        #expect(try store.create(Self.phone, for: id))
        #expect(try !store.create(Self.mac, for: id))
        #expect(store.find(id) == .claim(Self.phone))
    }

    @Test func twoDevicesAtOnceGiveExactlyOneClaim() throws {
        let (folder, temp) = try folder()
        _ = temp
        let store = ReadClaimStore(folder: folder)
        let won = Mutex(0)
        let claims = (0..<8).map { ReadClaim(installID: "install-\($0)", device: .mac, claimedAt: Self.now) }
        DispatchQueue.concurrentPerform(iterations: claims.count) { index in
            if (try? store.create(claims[index], for: id)) == true { won.withLock { $0 += 1 } }
        }
        #expect(won.withLock { $0 } == 1)
    }

    @Test func aClaimStillInICloudCountsAsTaken() throws {
        let (folder, temp) = try folder()
        _ = temp
        try FileManager.default.createDirectory(at: folder.claimsFolder, withIntermediateDirectories: true)
        try Data().write(to: CloudPlaceholder.placeholderURL(for: folder.claimURL(for: id)))
        let store = ReadClaimStore(folder: folder)
        #expect(store.find(id) == .downloading)
        #expect(try !store.create(Self.mac, for: id))
    }

    @Test func theEarliestClaimAcrossConflictVersionsWins() throws {
        let (folder, temp) = try folder()
        #expect(try ReadClaimStore(folder: folder).create(Self.mac, for: id))
        let fake = ConflictVersionsTests.FakeVersions()
        fake.versions = [try version(Self.phone, in: temp)]
        let store = ReadClaimStore(folder: folder, conflicts: fake.seam(currentModified: Self.now))
        #expect(store.find(id) == .claim(Self.phone))
        #expect(fake.resolved.isEmpty)
        #expect(fake.versions.count == 1)
    }

    @Test func aTieGoesToTheLowerInstallID() throws {
        let (folder, temp) = try folder()
        let first = ReadClaim(installID: "A-mac", device: .mac, claimedAt: Self.now)
        #expect(try ReadClaimStore(folder: folder).create(Self.phone, for: id))
        let fake = ConflictVersionsTests.FakeVersions()
        fake.versions = [try version(first, in: temp)]
        let store = ReadClaimStore(folder: folder, conflicts: fake.seam(currentModified: Self.now))
        #expect(store.find(id) == .claim(first))
    }

    @Test func aConflictVersionNotHereYetWaits() throws {
        let (folder, temp) = try folder()
        #expect(try ReadClaimStore(folder: folder).create(Self.mac, for: id))
        let fake = ConflictVersionsTests.FakeVersions()
        fake.versions = [try version(Self.phone, in: temp, local: false)]
        let store = ReadClaimStore(folder: folder, conflicts: fake.seam(currentModified: Self.now))
        #expect(store.find(id) == .downloading)
    }

    @Test func releasingGivesTheLetterUp() throws {
        let (folder, temp) = try folder()
        _ = temp
        let store = ReadClaimStore(folder: folder)
        #expect(try store.create(Self.phone, for: id))
        try store.release(Self.phone, for: id)
        #expect(store.find(id) == .none)
        #expect(FileManager.default.fileExists(atPath: folder.claimURL(for: id).path(percentEncoded: false)))
    }

    @Test func aReleasedClaimLetsTheLaterConflictClaimWin() throws {
        let (folder, temp) = try folder()
        let store = ReadClaimStore(folder: folder)
        #expect(try store.create(Self.phone, for: id))
        try store.release(Self.phone, for: id)
        let fake = ConflictVersionsTests.FakeVersions()
        fake.versions = [try version(Self.mac, in: temp)]
        #expect(ReadClaimStore(folder: folder, conflicts: fake.seam(currentModified: Self.now)).find(id) == .claim(Self.mac))
    }

    @Test func onlyTheMakerReleasesAClaim() throws {
        let (folder, temp) = try folder()
        _ = temp
        let store = ReadClaimStore(folder: folder)
        #expect(try store.create(Self.phone, for: id))
        let before = try Data(contentsOf: folder.claimURL(for: id))
        #expect(throws: ReadClaimError.notOwnClaim) { try store.release(Self.mac, for: id) }
        #expect(throws: ReadClaimError.notOwnClaim) { try store.release(Self.phone, for: DocumentID(hex: String(repeating: "3f", count: 32))!) }
        #expect(try Data(contentsOf: folder.claimURL(for: id)) == before)
        #expect(store.find(id) == .claim(Self.phone))
    }

    @Test func aClaimIsFreshForThirtyMinutes() {
        #expect(Self.phone.isFresh(now: Self.now))
        #expect(Self.phone.isFresh(now: Self.now + 30 * 60 - 1))
        #expect(!Self.phone.isFresh(now: Self.now + 30 * 60))
    }

    @Test func claimedAtIsKeptToTheSecond() throws {
        let (folder, temp) = try folder()
        _ = temp
        let claim = ReadClaim(installID: "B-phone", device: .iPhone, claimedAt: Self.now + 0.7)
        let store = ReadClaimStore(folder: folder)
        #expect(try store.create(claim, for: id))
        #expect(store.find(id) == .claim(Self.phone))
        try store.release(claim, for: id)
        #expect(store.find(id) == .none)
    }
}
