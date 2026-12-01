import CryptoKit
import Foundation

/// SHA-256 of a file's bytes, as 64 lowercase hex characters.
public struct DocumentID: Hashable, Sendable, Codable, CustomStringConvertible {
    public let hex: String

    public init?(hex: String) {
        guard hex.count == 64, hex.allSatisfy({ $0.isHexDigit && !$0.isUppercase }) else { return nil }
        self.hex = hex
    }

    public static func of(fileAt url: URL) throws -> DocumentID {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        let hex = hasher.finalize().map { String(format: "%02x", $0) }.joined()
        return DocumentID(hex: hex)!
    }

    /// The only form that may appear in logs.
    public var short: String { String(hex.prefix(8)) }

    public var description: String { short }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let value = try container.decode(String.self)
        guard let id = DocumentID(hex: value) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a SHA-256 hex string")
        }
        self = id
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(hex)
    }
}
