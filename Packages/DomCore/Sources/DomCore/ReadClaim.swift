import Foundation

/// A device's claim to read a new letter: `.dom/claims/<id>.json`. Created only when none is there, changed only by
/// the device that made it (to give the letter up), never deleted.
public struct ReadClaim: Codable, Equatable, Sendable {
    public static let freshFor: TimeInterval = 30 * 60

    public var installID: String
    public var device: ReadPlace
    /// To the second, as it is written.
    public var claimedAt: Date
    /// The device gave the letter up; a released claim counts as no claim.
    public var released: Bool

    public init(installID: String, device: ReadPlace, claimedAt: Date, released: Bool = false) {
        self.installID = installID
        self.device = device
        self.claimedAt = Date(timeIntervalSince1970: claimedAt.timeIntervalSince1970.rounded(.down))
        self.released = released
    }

    /// Younger than 30 minutes. An older claim on a letter still unread lets the named Mac read it.
    public func isFresh(now: Date) -> Bool {
        now.timeIntervalSince(claimedAt) < Self.freshFor
    }

    /// Earliest first, ties by install ID.
    static func wins(_ lhs: ReadClaim, over rhs: ReadClaim) -> Bool {
        (lhs.claimedAt, lhs.installID) < (rhs.claimedAt, rhs.installID)
    }
}

public enum ReadClaimError: Error, Equatable {
    /// The claim on disk isn't this device's claim, so it isn't changed.
    case notOwnClaim
}

/// Creates, releases and reads claims. iCloud can still end up with two claims for one letter (two devices offline):
/// every read looks at the unresolved conflict versions too and the earliest unreleased claim wins. Conflicts are
/// never resolved and claims never deleted.
public struct ReadClaimStore: Sendable {
    public let folder: DomFolder
    let conflicts: ConflictVersions

    public init(folder: DomFolder) {
        self.init(folder: folder, conflicts: .iCloud)
    }

    init(folder: DomFolder, conflicts: ConflictVersions) {
        self.folder = folder
        self.conflicts = conflicts
    }

    public enum Found: Equatable, Sendable {
        /// The winning unreleased claim.
        case claim(ReadClaim)
        /// Only iCloud's placeholder or a conflict version not downloaded yet is here; the download has started.
        case downloading
        /// A claim file or conflict version this build can't read (a newer Dom's, or broken): taken, so the letter is
        /// left alone, never read as no claim.
        case unreadable
        /// No claim, or only released ones.
        case none
    }

    public func find(_ id: DocumentID) -> Found {
        let url = folder.claimURL(for: id)
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: url.path(percentEncoded: false)) else {
            guard fileManager.fileExists(atPath: CloudPlaceholder.placeholderURL(for: url).path(percentEncoded: false)) else { return .none }
            try? fileManager.startDownloadingUbiquitousItem(at: url)
            return .downloading
        }
        let versions = conflicts.unresolved(url)
        if versions.contains(where: { !$0.isLocal }) {
            try? fileManager.startDownloadingUbiquitousItem(at: url)
            return .downloading
        }
        let claims = [(try? Coordinated.read(url)).flatMap(Self.decode)] + versions.map { (try? Data(contentsOf: $0.url)).flatMap(Self.decode) }
        guard !claims.contains(nil) else { return .unreadable }
        let winner = claims.compactMap { $0 }.filter { !$0.released }.min(by: ReadClaim.wins)
        return winner.map(Found.claim) ?? .none
    }

    /// Writes the claim only when no claim file (nor its iCloud placeholder) is there. Returns whether it was written;
    /// `false` means another device got there first.
    public func create(_ claim: ReadClaim, for id: DocumentID) throws -> Bool {
        let url = folder.claimURL(for: id)
        let fileManager = FileManager.default
        guard !fileManager.fileExists(atPath: CloudPlaceholder.placeholderURL(for: url).path(percentEncoded: false)) else { return false }
        try fileManager.createDirectory(at: folder.claimsFolder, withIntermediateDirectories: true)
        do {
            try Coordinated.create(url, with: Self.encode(claim))
        } catch CocoaError.fileWriteFileExists {
            return false
        }
        return true
    }

    /// Marks this device's own claim released, only while the file still holds exactly that claim.
    public func release(_ claim: ReadClaim, for id: DocumentID) throws {
        var released = claim
        released.released = true
        try Coordinated.replace(folder.claimURL(for: id), with: Self.encode(released)) { onDisk in
            guard let data = onDisk, Self.decode(data) == claim else { throw ReadClaimError.notOwnClaim }
        }
    }

    private static func decode(_ data: Data) -> ReadClaim? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(ReadClaim.self, from: data)
    }

    private static func encode(_ claim: ReadClaim) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(claim)
    }
}
