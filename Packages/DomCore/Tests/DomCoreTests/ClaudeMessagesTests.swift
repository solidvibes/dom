@testable import DomCore
import Foundation
import Testing

/// Made-up letters and responses; nothing here touches the network.
struct ClaudeMessagesTests {
    static let original = "Sehr geehrte Frau Example,\nIhr Konto DE89 3704 0044 0532 0130 00 wird am 15.12.2026 mit 84,20 EUR belastet."
    static let letter = LetterCleaner.clean(original, known: KnownDetails(names: ["Alex Example"]))

    static func json(_ data: Data) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test func theBodyHoldsOnlyTheCleanedText() throws {
        let data = try ClaudeMessages.body(for: Self.letter, language: .english)
        let body = try Self.json(data)
        #expect(body["model"] as? String == "claude-sonnet-5-5")
        #expect(body["max_tokens"] as? Int == 16_000)
        #expect((body["output_config"] as? [String: String]) == ["effort": "medium"])
        #expect(body["fallbacks"] as? String == "default")
        #expect(Set(body.keys) == ["model", "max_tokens", "output_config", "system", "messages", "fallbacks"])
        let messages = try #require(body["messages"] as? [[String: String]])
        #expect(messages == [["role": "user", "content": Self.letter.text]])
        let sent = try #require(String(data: data, encoding: .utf8))
        for swap in Self.letter.swaps { #expect(!sent.contains(swap.original)) }
        #expect(!sent.contains("Example"))
        #expect(!sent.contains("0532"))
    }

    @Test func theHeadersTurnOnTheFallback() {
        #expect(ClaudeMessages.headers["anthropic-version"] == "2026-10-21")
        #expect(ClaudeMessages.headers["anthropic-beta"] == "server-side-fallback-2026-07-01")
        #expect(ClaudeMessages.headers.keys.allSatisfy { !$0.lowercased().contains("key") })
    }

    @Test func theSystemPromptNamesTheLanguage() throws {
        #expect(ClaudeMessages.system(for: .english).hasSuffix("Write the explanation in English."))
        #expect(ClaudeMessages.system(for: .bulgarian).hasSuffix("Write the explanation in Bulgarian."))
        let body = try Self.json(try ClaudeMessages.body(for: Self.letter, language: .bulgarian))
        #expect(body["system"] as? String == ClaudeMessages.system(for: .bulgarian))
    }

    @Test func aTooLongLetterIsNeverSent() {
        let long = CleanedLetter(text: String(repeating: "a", count: ClaudeMessages.maxCharacters + 1), swaps: [])
        #expect(!ClaudeMessages.fits(long))
        #expect(throws: ExplainError.tooLong) { try ClaudeMessages.body(for: long, language: .english) }
        #expect(ClaudeMessages.fits(CleanedLetter(text: String(repeating: "a", count: ClaudeMessages.maxCharacters), swaps: [])))
    }

    // MARK: Answers

    static func response(_ content: String, stop: String = "end_turn") -> Data {
        Data(#"{"id":"msg_1","type":"message","role":"assistant","content":\#(content),"stop_reason":"\#(stop)"}"#.utf8)
    }

    @Test func theAnswerJoinsTheTextBlocksAndSkipsThinking() throws {
        let data = Self.response(#"[{"type":"thinking","thinking":"","signature":"x"},{"type":"text","text":"It is a bill. "},{"type":"text","text":"Pay [IBAN 1]."}]"#)
        #expect(try ClaudeMessages.answer(status: 200, data: data) == "It is a bill. Pay [IBAN 1].")
    }

    @Test func aCutOffAnswerStillShows() throws {
        let data = Self.response(#"[{"type":"text","text":"It is a bill"}]"#, stop: "max_tokens")
        #expect(try ClaudeMessages.answer(status: 200, data: data) == "It is a bill")
    }

    @Test func aRefusalOrNoTextIsAnError() {
        #expect(throws: ExplainError.refused) { try ClaudeMessages.answer(status: 200, data: Self.response("[]", stop: "refusal")) }
        #expect(throws: ExplainError.noAnswer) { try ClaudeMessages.answer(status: 200, data: Self.response("[]")) }
        #expect(throws: ExplainError.noAnswer) {
            try ClaudeMessages.answer(status: 200, data: Self.response(#"[{"type":"thinking","thinking":""}]"#))
        }
        #expect(throws: ExplainError.noAnswer) { try ClaudeMessages.answer(status: 200, data: Data("nope".utf8)) }
    }

    @Test(arguments: [
        ("authentication_error", 401, ExplainError.keyRefused),
        ("permission_error", 403, .keyNotAllowed),
        ("billing_error", 402, .noCredit),
        ("rate_limit_error", 429, .busy),
        ("overloaded_error", 529, .claudeDown),
        ("api_error", 500, .claudeDown),
        ("request_too_large", 413, .tooLong),
        ("invalid_request_error", 400, .failed(status: 400)),
        ("not_found_error", 404, .failed(status: 404)),
    ])
    func everyErrorTypeHasAPlainError(type: String, status: Int, expected: ExplainError) {
        let data = Data(#"{"type":"error","error":{"type":"\#(type)","message":"Alex Example's key sk-ant-test-0000"}}"#.utf8)
        #expect(throws: expected) { try ClaudeMessages.answer(status: status, data: data) }
        // A typed error wins over the status; without a body the status decides.
        #expect(ClaudeMessages.error(status: 418, data: data) == (expected == .failed(status: status) ? .failed(status: 418) : expected))
        #expect(ClaudeMessages.error(status: status, data: Data()) == expected)
    }

    @Test func networkErrors() {
        #expect(ClaudeMessages.error(for: URLError(.cancelled)) == nil)
        #expect(ClaudeMessages.error(for: URLError(.notConnectedToInternet)) == .offline)
        #expect(ClaudeMessages.error(for: URLError(.networkConnectionLost)) == .offline)
        #expect(ClaudeMessages.error(for: URLError(.timedOut)) == .timeout)
        #expect(ClaudeMessages.error(for: URLError(.badServerResponse)) == .failed(status: 0))
    }
}
