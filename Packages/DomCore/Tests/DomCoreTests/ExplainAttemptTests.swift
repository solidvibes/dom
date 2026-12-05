import DomCore
import Testing

struct ExplainAttemptTests {
    @Test func tryAgainSendsTheConfirmedLetterByteForByte() throws {
        let confirmed = LetterCleaner.clean("Sehr geehrte Frau Example,\nKundennummer: 4711", known: KnownDetails())
        var attempt = ExplainAttempt(letter: confirmed)
        let first = try ClaudeMessages.body(for: attempt.letter, language: .english)
        attempt.failed()
        attempt.failed()
        #expect(attempt.failures == 2)
        #expect(attempt.letter == confirmed)
        #expect(try ClaudeMessages.body(for: attempt.letter, language: .english) == first)
    }
}
