/// The cleaned letter the owner confirmed, kept for Try Again: a retry re-sends this same value and never cleans again.
public struct ExplainAttempt: Equatable, Sendable {
    public let letter: CleanedLetter
    public private(set) var failures = 0

    public init(letter: CleanedLetter) {
        self.letter = letter
    }

    public mutating func failed() {
        failures += 1
    }
}
