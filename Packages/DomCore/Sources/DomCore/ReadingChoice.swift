import Foundation

/// An AI that reads letters, by Dom's own name for it.
public enum ReaderKind: String, Codable, Sendable {
    case builtIn, apple, ollama, mistral, claude
}

/// The household's choice of AI, in `.dom/reading.json`. Keys are never in it.
public struct ReadingChoice: Codable, Equatable, Sendable {
    public static let currentSchema = 1
    public static let defaultExcludedFolders = [OnlineGate.healthFolder]

    /// `nil`: not chosen yet, or a reader this build doesn't know.
    public var reader: ReaderKind?
    /// The Mac's own reader (Dom's own AI or Ollama), for when the choice is the Mac.
    public var macReader: ReaderKind?
    public var ollamaModel: String?
    /// Top folders online AIs may not read.
    public var excludedFolders: [String]
    /// Me papers (passport, residence permit, …) may not go online.
    public var mePapersExcluded: Bool

    public init(
        reader: ReaderKind? = nil, macReader: ReaderKind? = nil, ollamaModel: String? = nil,
        excludedFolders: [String] = ReadingChoice.defaultExcludedFolders, mePapersExcluded: Bool = true
    ) {
        self.reader = reader
        self.macReader = macReader
        self.ollamaModel = ollamaModel
        self.excludedFolders = excludedFolders
        self.mePapersExcluded = mePapersExcluded
    }

    /// After the key of `provider` is removed: while that AI is the choice, Apple's AI reads when it can on this device,
    /// else Dom's own AI.
    public func removingKey(of provider: ReaderKind, appleReady: Bool) -> ReadingChoice {
        guard reader == provider else { return self }
        var next = self
        next.reader = appleReady ? .apple : .builtIn
        return next
    }

    private enum CodingKeys: String, CodingKey {
        case schema, reader, macReader, ollamaModel, excludedFolders, mePapersExcluded
    }

    /// A missing exclusion reads as the default, so a short file never sends more than the defaults allow.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        reader = try? values.decodeIfPresent(ReaderKind.self, forKey: .reader)
        macReader = try? values.decodeIfPresent(ReaderKind.self, forKey: .macReader)
        ollamaModel = try values.decodeIfPresent(String.self, forKey: .ollamaModel)
        excludedFolders = try values.decodeIfPresent([String].self, forKey: .excludedFolders) ?? Self.defaultExcludedFolders
        mePapersExcluded = try values.decodeIfPresent(Bool.self, forKey: .mePapersExcluded) ?? true
    }

    public func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(Self.currentSchema, forKey: .schema)
        try values.encodeIfPresent(reader, forKey: .reader)
        try values.encodeIfPresent(macReader, forKey: .macReader)
        try values.encodeIfPresent(ollamaModel, forKey: .ollamaModel)
        try values.encode(excludedFolders, forKey: .excludedFolders)
        try values.encode(mePapersExcluded, forKey: .mePapersExcluded)
    }
}
