import DomCore
@testable import DomSorting
import Foundation
import Synchronization
import Testing

/// Made-up letters, keys and responses; nothing here touches the network.
struct OnlineMessagesTests {
    static let request = ReadingRequest(topics: .starter, folders: ["Apartment", "Car", "Car/Insurance", "Other"], today: Day(year: 2026, month: 12, day: 16)!)
    static let letter = "Lichtwerke Example GmbH\nRechnung Nr. 4711\nBitte zahlen Sie 84,20 EUR bis zum 15.01.2027."
    static let messages: [ChatMessage] = [.system(request.systemPrompt), .user(request.userMessage(text: letter))]

    static func json(_ data: Data) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    static func fields(_ value: JSONValue?) -> [String: JSONValue] {
        if case .object(let fields) = value { return fields }
        return [:]
    }

    // MARK: Strict schema

    @Test func everyObjectGetsNoExtraPropertiesInsideAnyOfToo() {
        let strict = Self.fields(OnlineSchema.strict(Self.request.schema))
        #expect(strict["additionalProperties"] == .bool(false))
        let properties = Self.fields(strict["properties"])
        for name in ["amount", "dueWithin"] {
            guard case .array(let options) = Self.fields(properties[name])["anyOf"] else {
                Issue.record("\(name) has no anyOf")
                continue
            }
            #expect(Self.fields(options[0])["additionalProperties"] == .bool(false))
            #expect(Self.fields(options[1]) == ["type": .string("null")])
        }
        #expect(Self.fields(properties["sender"]) == ["type": .string("string")])
        #expect(Self.fields(Self.request.schema)["additionalProperties"] == nil)
    }

    @Test func nestedArraysAndTypeListsAreStrictToo() {
        let schema: JSONValue = .object([
            "type": .string("array"),
            "items": .object(["type": .array([.string("object"), .string("null")]), "properties": .object([:])]),
        ])
        let items = Self.fields(Self.fields(OnlineSchema.strict(schema))["items"])
        #expect(items["additionalProperties"] == .bool(false))
        #expect(Self.fields(OnlineSchema.strict(schema))["additionalProperties"] == nil)
    }

    @Test func aLongEnumBecomesAPlainString() {
        func folder(_ count: Int) -> JSONValue {
            .object(["type": .string("string"), "enum": .array((0..<count).map { .string("Place \($0)") })])
        }
        let kept = Self.fields(OnlineSchema.strict(folder(OnlineSchema.maxEnum)))
        #expect(kept["enum"] != nil)
        let plain = Self.fields(OnlineSchema.strict(folder(OnlineSchema.maxEnum + 1)))
        #expect(plain == ["type": .string("string")])
        let places = Self.fields(Self.fields(Self.fields(OnlineSchema.strict(Self.request.schema))["properties"])["suggestedFolder"])
        #expect(places["enum"] == .array(Self.request.choices.map(JSONValue.string)))
    }

    /// Fields with `anyOf` or a type list, and fields left out of `required`, anywhere in the schema.
    static func counts(_ schema: JSONValue) -> (unions: Int, optional: Int) {
        let fields = fields(schema)
        var unions = 0, optional = 0
        if case .object(let properties) = fields["properties"] {
            var required: [JSONValue] = []
            if case .array(let names) = fields["required"] { required = names }
            for (name, property) in properties {
                let inner = Self.fields(property)
                if inner["anyOf"] != nil { unions += 1 }
                if case .array = inner["type"] { unions += 1 }
                if !required.contains(.string(name)) { optional += 1 }
            }
            for property in properties.values {
                let nested = counts(property)
                unions += nested.unions
                optional += nested.optional
            }
        }
        if case .array(let options) = fields["anyOf"] {
            for option in options {
                let nested = counts(option)
                unions += nested.unions
                optional += nested.optional
            }
        }
        return (unions, optional)
    }

    /// Mistral and Claude get the same schema; Anthropic's limits are the tighter ones.
    @Test func theOnlineSchemaStaysWithinBothProvidersLimits() {
        let request = ReadingRequest(topics: .starter, folders: ["Apartment", "Car", "Other"], today: Day(year: 2026, month: 12, day: 19)!, readsEverything: true)
        let counted = Self.counts(OnlineSchema.strict(request.schema))
        #expect(counted.unions <= OnlineSchema.maxUnionParameters, "\(counted.unions)")
        #expect(counted.optional <= OnlineSchema.maxOptionalParameters, "\(counted.optional)")
    }

    // MARK: Bodies

    @Test func mistralsBodyHoldsOnlyTheMessagesAndTheSchema() throws {
        let body = try Self.json(MistralMessages.body(messages: Self.messages, schema: Self.request.schema))
        #expect(Set(body.keys) == ["model", "messages", "response_format", "temperature", "max_tokens"])
        #expect(body["model"] as? String == "mistral-5-0-flash")
        #expect(!MistralMessages.model.hasSuffix("latest"))
        #expect(body["temperature"] as? Double == 0)
        #expect(body["max_tokens"] as? Int == 4_096)
        let messages = try #require(body["messages"] as? [[String: String]])
        #expect(messages == Self.messages.map { ["role": $0.role, "content": $0.content] })
        let format = try #require(body["response_format"] as? [String: Any])
        #expect(format["type"] as? String == "json_schema")
        let schema = try #require(format["json_schema"] as? [String: Any])
        #expect(Set(schema.keys) == ["name", "schema", "strict"])
        #expect(schema["name"] as? String == "letter")
        #expect(schema["strict"] as? Bool == true)
        let sent = try JSONDecoder().decode(JSONValue.self, from: JSONSerialization.data(withJSONObject: schema["schema"] as Any))
        #expect(sent == OnlineSchema.strict(Self.request.schema))
    }

    @Test func claudesBodyHoldsOnlyTheMessagesAndTheSchema() throws {
        let retry = Self.messages + [.assistant("{}"), .user(Self.request.retryMessage(problem: "no sender"))]
        let body = try Self.json(ClaudeReadingMessages.body(messages: retry, schema: Self.request.schema))
        #expect(Set(body.keys) == ["model", "max_tokens", "output_config", "system", "messages", "fallbacks"])
        #expect(body["model"] as? String == "claude-sonnet-5-5")
        #expect(body["max_tokens"] as? Int == 4_096)
        #expect(body["fallbacks"] as? String == "default")
        #expect(body["system"] as? String == Self.request.systemPrompt)
        let messages = try #require(body["messages"] as? [[String: String]])
        #expect(messages == retry.dropFirst().map { ["role": $0.role, "content": $0.content] })
        let config = try #require(body["output_config"] as? [String: Any])
        #expect(Set(config.keys) == ["effort", "format"])
        #expect(config["effort"] as? String == "low")
        let format = try #require(config["format"] as? [String: Any])
        #expect(Set(format.keys) == ["type", "schema"])
        #expect(format["type"] as? String == "json_schema")
        #expect(ClaudeReadingMessages.headers["anthropic-version"] == "2026-10-21")
        #expect(ClaudeReadingMessages.headers["anthropic-beta"] == "server-side-fallback-2026-07-01")
        #expect(ClaudeReadingMessages.headers.keys.allSatisfy { !$0.lowercased().contains("key") })
    }

    // MARK: Answers

    static func mistralResponse(_ content: String) -> Data {
        Data(#"{"id":"x","choices":[{"index":0,"message":{"role":"assistant","content":\#(content)},"finish_reason":"stop"}]}"#.utf8)
    }

    static func claudeResponse(_ content: String, stop: String = "end_turn") -> Data {
        Data(#"{"id":"x","type":"message","content":\#(content),"stop_reason":"\#(stop)"}"#.utf8)
    }

    @Test func mistralsAnswerIsTheFirstChoicesText() throws {
        #expect(try MistralMessages.answer(status: 200, data: Self.mistralResponse(#"" {\"sender\":\"A\"} ""#)) == #"{"sender":"A"}"#)
        let chunks = #"[{"type":"thinking","thinking":[]},{"type":"text","text":"{\"a\":"},{"type":"text","text":"1}"}]"#
        #expect(try MistralMessages.answer(status: 200, data: Self.mistralResponse(chunks)) == #"{"a":1}"#)
        #expect(throws: OnlineReaderError.noAnswer) { try MistralMessages.answer(status: 200, data: Self.mistralResponse(#""  ""#)) }
        #expect(throws: OnlineReaderError.noAnswer) { try MistralMessages.answer(status: 200, data: Self.mistralResponse("null")) }
        #expect(throws: OnlineReaderError.noAnswer) { try MistralMessages.answer(status: 200, data: Data("nope".utf8)) }
    }

    @Test func claudesAnswerJoinsTheTextAndARefusalIsNoAnswer() throws {
        let blocks = #"[{"type":"thinking","thinking":""},{"type":"text","text":"{\"sender\":\"A\"}"}]"#
        #expect(try ClaudeReadingMessages.answer(status: 200, data: Self.claudeResponse(blocks)) == #"{"sender":"A"}"#)
        #expect(throws: OnlineReaderError.noAnswer) {
            try ClaudeReadingMessages.answer(status: 200, data: Self.claudeResponse(blocks, stop: "refusal"))
        }
        #expect(throws: OnlineReaderError.noAnswer) { try ClaudeReadingMessages.answer(status: 200, data: Self.claudeResponse("[]")) }
        #expect(throws: OnlineReaderError.noAnswer) { try ClaudeReadingMessages.answer(status: 200, data: Data("nope".utf8)) }
    }

    // MARK: Errors

    @Test(arguments: [
        (401, OnlineReaderError.keyRejected), (403, .keyRejected), (402, .noCredit), (429, .busy), (500, .busy), (503, .busy),
        (400, .failed(status: 400)), (422, .failed(status: 422)),
    ])
    func everyMistralStatusHasAnError(status: Int, expected: OnlineReaderError) {
        #expect(throws: expected) { try MistralMessages.answer(status: status, data: Data(#"{"message":"made-up detail"}"#.utf8)) }
    }

    @Test(arguments: [
        ("authentication_error", 400, OnlineReaderError.keyRejected), ("permission_error", 400, .keyRejected),
        ("billing_error", 400, .noCredit), ("rate_limit_error", 400, .busy), ("overloaded_error", 400, .busy),
        ("api_error", 400, .busy), ("invalid_request_error", 400, .failed(status: 400)),
        ("", 401, .keyRejected), ("", 403, .keyRejected), ("", 402, .noCredit), ("", 429, .busy), ("", 500, .busy),
        ("", 529, .busy), ("", 413, .failed(status: 413)),
    ])
    func everyClaudeErrorHasAnError(type: String, status: Int, expected: OnlineReaderError) {
        let data = Data(#"{"type":"error","error":{"type":"\#(type)","message":"made-up detail"}}"#.utf8)
        #expect(throws: expected) { try ClaudeReadingMessages.answer(status: status, data: data) }
    }
}

/// The readers against a fake server in this process: what leaves, and how failures come back.
@Suite(.serialized)
struct OnlineReaderTests {
    static let key = "made-up-key-0123456789-not-real"

    @Test func mistralSendsTheKeyOnlyInTheAuthHeader() async throws {
        let reader = MistralReader(key: { .key(Self.key) }, session: FakeServer.session)
        FakeServer.reply(status: 200, body: OnlineMessagesTests.mistralResponse(#""{}""#))
        #expect(try await reader.answer(model: MistralReader.id, messages: OnlineMessagesTests.messages, format: OnlineMessagesTests.request.schema, timeout: 300) == "{}")
        let sent = try #require(FakeServer.requests.first)
        #expect(FakeServer.requests.count == 1)
        #expect(sent.url == "https://api.mistral.ai/v1/chat/completions")
        #expect(sent.method == "POST")
        #expect(sent.headers["Authorization"] == "Bearer \(Self.key)")
        #expect(sent.timeout == 120)
        try Self.expectKeyOnlyIn("Authorization", of: sent)
        #expect(Set(try OnlineMessagesTests.json(sent.body).keys) == ["model", "messages", "response_format", "temperature", "max_tokens"])
    }

    @Test func claudeSendsTheKeyOnlyInTheKeyHeader() async throws {
        let reader = ClaudeReader(key: { .key(Self.key) }, session: FakeServer.session)
        FakeServer.reply(status: 200, body: OnlineMessagesTests.claudeResponse(#"[{"type":"text","text":"{}"}]"#))
        #expect(try await reader.answer(model: ClaudeReader.id, messages: OnlineMessagesTests.messages, format: OnlineMessagesTests.request.schema, timeout: 30) == "{}")
        let sent = try #require(FakeServer.requests.first)
        #expect(sent.url == "https://api.anthropic.com/v1/messages")
        #expect(sent.headers["x-api-key"] == Self.key)
        #expect(sent.headers["anthropic-version"] == "2026-10-21")
        #expect(sent.timeout == 30)
        try Self.expectKeyOnlyIn("x-api-key", of: sent)
        #expect(Set(try OnlineMessagesTests.json(sent.body).keys) == ["model", "max_tokens", "output_config", "system", "messages", "fallbacks"])
    }

    static func expectKeyOnlyIn(_ header: String, of sent: FakeServer.Sent) throws {
        #expect(!sent.url.contains(key))
        #expect(sent.headers.filter { $0.key != header }.values.allSatisfy { !$0.contains(key) })
        #expect(!(try #require(String(data: sent.body, encoding: .utf8))).contains(key))
        #expect(String(data: sent.body, encoding: .utf8)?.contains("Lichtwerke Example GmbH") == true)
    }

    @Test func noKeyOrALockedDeviceSendsNothing() async throws {
        FakeServer.reply(status: 200, body: Data())
        await #expect(throws: OnlineReaderError.noKey) {
            try await MistralReader(key: { .none }, session: FakeServer.session).answer(model: "", messages: OnlineMessagesTests.messages, format: .null, timeout: 10)
        }
        await #expect(throws: OnlineReaderError.keyLocked) {
            try await ClaudeReader(key: { .locked }, session: FakeServer.session).answer(model: "", messages: OnlineMessagesTests.messages, format: .null, timeout: 10)
        }
        #expect(FakeServer.requests.isEmpty)
        #expect(try await MistralReader(key: { .none }, session: FakeServer.session).installedModels().isEmpty)
        #expect(try await ClaudeReader(key: { .key(Self.key) }, session: FakeServer.session).installedModels() == [ClaudeReader.id])
        #expect(try await MistralReader(key: { .locked }, session: FakeServer.session).installedModels() == [MistralReader.id])
    }

    @Test func aRejectedKeyComesBackWithoutTheServersWords() async {
        FakeServer.reply(status: 401, body: Data(#"{"type":"error","error":{"type":"authentication_error","message":"made-up detail"}}"#.utf8))
        await #expect(throws: OnlineReaderError.keyRejected) {
            try await ClaudeReader(key: { .key(Self.key) }, session: FakeServer.session).answer(model: "", messages: OnlineMessagesTests.messages, format: .null, timeout: 10)
        }
    }

    @Test(arguments: [
        (URLError.Code.notConnectedToInternet, OnlineReaderError.offline), (.networkConnectionLost, .offline),
        (.cannotFindHost, .offline), (.timedOut, .timeout), (.badServerResponse, .failed(status: 0)),
    ])
    func networkFailuresHaveAnError(code: URLError.Code, expected: OnlineReaderError) async {
        FakeServer.fail(code)
        await #expect(throws: expected) {
            try await MistralReader(key: { .key(Self.key) }, session: FakeServer.session).answer(model: "", messages: OnlineMessagesTests.messages, format: .null, timeout: 10)
        }
    }
}

/// Answers every request in this process with the reply set last, and keeps what was sent.
final class FakeServer: URLProtocol {
    struct Sent: Sendable {
        let url: String
        let method: String
        let headers: [String: String]
        let body: Data
        let timeout: TimeInterval
    }

    private enum Reply {
        case response(status: Int, body: Data)
        case failure(URLError.Code)
    }

    private struct State {
        var reply: Reply = .response(status: 500, body: Data())
        var requests: [Sent] = []
    }

    private static let state = Mutex(State())

    static var session: URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeServer.self]
        return URLSession(configuration: configuration)
    }

    static var requests: [Sent] { state.withLock { $0.requests } }

    /// Also forgets what was sent before.
    static func reply(status: Int, body: Data) {
        state.withLock { $0 = State(reply: .response(status: status, body: body)) }
    }

    static func fail(_ code: URLError.Code) {
        state.withLock { $0 = State(reply: .failure(code)) }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let sent = Sent(
            url: request.url?.absoluteString ?? "", method: request.httpMethod ?? "",
            headers: request.allHTTPHeaderFields ?? [:], body: Self.body(of: request), timeout: request.timeoutInterval
        )
        let reply = Self.state.withLock { state in
            state.requests.append(sent)
            return state.reply
        }
        switch reply {
        case .response(let status, let body):
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: body)
            client?.urlProtocolDidFinishLoading(self)
        case .failure(let code):
            client?.urlProtocol(self, didFailWithError: URLError(code))
        }
    }

    override func stopLoading() {}

    /// A session hands the body over as a stream.
    private static func body(of request: URLRequest) -> Data {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4_096)
        while stream.hasBytesAvailable {
            let read = stream.read(&buffer, maxLength: buffer.count)
            guard read > 0 else { break }
            data.append(buffer, count: read)
        }
        return data
    }
}
