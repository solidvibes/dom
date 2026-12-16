import Foundation

/// How much of a request a reader can take. `.full` is the request every reader got before budgets existed.
public struct ReadingBudget: Sendable {
    /// The most tokens a prompt and its answer may take together; `nil`: no limit.
    public var maxPromptTokens: Int?
    /// Tokens kept free for the answer inside `maxPromptTokens`.
    public var reservedOutputTokens: Int
    public var maxPlaces: Int
    /// The most characters of the letter: its first part, then the last `endCharacters`.
    public var maxCharacters: Int
    public var endCharacters: Int
    /// With more places than fit, keep the ones the most letters were filed in (top folders are always kept).
    public var ranksPlacesByUse: Bool
    /// A retry sends the instructions, the letter and the problem, not the earlier answer.
    public var retryRebuilds: Bool
    /// The tokens a whole prompt takes (instructions, letter, schema) for this reader; with `maxPromptTokens`, the
    /// request shrinks the letter until the prompt and `reservedOutputTokens` fit.
    public var measure: (@Sendable (String) async -> Int)?

    public init(
        maxPromptTokens: Int? = nil, reservedOutputTokens: Int = 0, maxPlaces: Int, maxCharacters: Int, endCharacters: Int,
        ranksPlacesByUse: Bool = false, retryRebuilds: Bool = false, measure: (@Sendable (String) async -> Int)? = nil
    ) {
        self.maxPromptTokens = maxPromptTokens
        self.reservedOutputTokens = reservedOutputTokens
        self.maxPlaces = maxPlaces
        self.maxCharacters = maxCharacters
        self.endCharacters = endCharacters
        self.ranksPlacesByUse = ranksPlacesByUse
        self.retryRebuilds = retryRebuilds
        self.measure = measure
    }

    public static let full = ReadingBudget(
        maxPlaces: ReadingRequest.maxPlaces, maxCharacters: ReadingRequest.maxCharacters, endCharacters: ReadingRequest.endCharacters
    )

    /// A reader with a small context window (Apple's AI: 4,096 tokens, 800 kept for the answer).
    public static func small(contextTokens: Int, reservedOutputTokens: Int, measure: @escaping @Sendable (String) async -> Int) -> ReadingBudget {
        ReadingBudget(
            maxPromptTokens: contextTokens, reservedOutputTokens: reservedOutputTokens, maxPlaces: 40, maxCharacters: 12_000,
            endCharacters: 1_000, ranksPlacesByUse: true, retryRebuilds: true, measure: measure
        )
    }
}
