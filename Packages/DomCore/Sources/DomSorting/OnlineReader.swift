import DomCore
import Foundation

/// Why an online AI gave no answer. Never carries the provider's own message.
public enum OnlineReaderError: Error, Equatable, Sendable {
    case noKey
    /// The device is locked; the key can't be read until it is unlocked.
    case keyLocked
    case keyRejected
    case noCredit
    case busy
    case offline
    case timeout
    /// A refusal, or nothing usable came back.
    case noAnswer
    case failed(status: Int)
}

/// Reads with Mistral using the owner's own key. Only a letter's saved text and the schema are sent.
/// No cookies, cache, stored credentials or redirects; nothing is logged.
public struct MistralReader: DocumentReading {
    public static let id = "Mistral (online)"
    private static let address = URL(string: "https://api.mistral.ai/v1/chat/completions")!

    private let key: @Sendable () -> KeyLookup
    private let session: URLSession

    public init(key: @escaping @Sendable () -> KeyLookup) {
        self.init(key: key, session: onlineSession())
    }

    init(key: @escaping @Sendable () -> KeyLookup, session: URLSession) {
        self.key = key
        self.session = session
    }

    /// Listed while a key is saved, also on a locked device, so the Sorter asks and waits on `keyLocked`.
    public func installedModels() async throws -> [String] {
        key() == .none ? [] : [Self.id]
    }

    public func answer(model: String, messages: [ChatMessage], format: JSONValue, timeout: TimeInterval) async throws -> String {
        var request = try authorized(Self.address, headers: MistralMessages.headers, timeout: timeout, key: key()) {
            $0.setValue("Bearer \($1)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = MistralMessages.body(messages: messages, schema: format)
        let (status, data) = try await send(request, with: session)
        return try MistralMessages.answer(status: status, data: data)
    }
}

/// Reads with Claude using the owner's own key (the one Explain uses). Only a letter's saved text and the schema are
/// sent. No cookies, cache, stored credentials or redirects; nothing is logged.
public struct ClaudeReader: DocumentReading {
    public static let id = "Claude (online)"
    private static let address = URL(string: "https://api.anthropic.com/v1/messages")!

    private let key: @Sendable () -> KeyLookup
    private let session: URLSession

    public init(key: @escaping @Sendable () -> KeyLookup) {
        self.init(key: key, session: onlineSession())
    }

    init(key: @escaping @Sendable () -> KeyLookup, session: URLSession) {
        self.key = key
        self.session = session
    }

    /// Listed while a key is saved, also on a locked device, so the Sorter asks and waits on `keyLocked`.
    public func installedModels() async throws -> [String] {
        key() == .none ? [] : [Self.id]
    }

    public func answer(model: String, messages: [ChatMessage], format: JSONValue, timeout: TimeInterval) async throws -> String {
        var request = try authorized(Self.address, headers: ClaudeReadingMessages.headers, timeout: timeout, key: key()) {
            $0.setValue($1, forHTTPHeaderField: "x-api-key")
        }
        request.httpBody = ClaudeReadingMessages.body(messages: messages, schema: format)
        let (status, data) = try await send(request, with: session)
        return try ClaudeReadingMessages.answer(status: status, data: data)
    }
}

/// The longest an online answer may take, whatever the caller allows.
let onlineTimeoutCap: TimeInterval = 120

private func onlineSession() -> URLSession {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.httpCookieStorage = nil
    configuration.httpShouldSetCookies = false
    configuration.urlCache = nil
    configuration.urlCredentialStorage = nil
    configuration.timeoutIntervalForRequest = onlineTimeoutCap
    configuration.timeoutIntervalForResource = onlineTimeoutCap
    return URLSession(configuration: configuration)
}

private func authorized(
    _ address: URL, headers: [String: String], timeout: TimeInterval, key lookup: KeyLookup,
    addKey: (inout URLRequest, String) -> Void
) throws(OnlineReaderError) -> URLRequest {
    let key: String
    switch lookup {
    case .key(let saved): key = saved
    case .none: throw .noKey
    case .locked: throw .keyLocked
    }
    var request = URLRequest(url: address, timeoutInterval: min(timeout, onlineTimeoutCap))
    request.httpMethod = "POST"
    for (name, value) in headers {
        request.setValue(value, forHTTPHeaderField: name)
    }
    addKey(&request, key)
    return request
}

private func send(_ request: URLRequest, with session: URLSession) async throws -> (Int, Data) {
    do {
        let (data, response) = try await session.data(for: request, delegate: NoRedirects())
        return ((response as? HTTPURLResponse)?.statusCode ?? 0, data)
    } catch let error as URLError {
        switch error.code {
        case .cancelled: throw CancellationError()
        case .timedOut: throw OnlineReaderError.timeout
        case .notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed,
             .dataNotAllowed, .internationalRoamingOff:
            throw OnlineReaderError.offline
        default: throw OnlineReaderError.failed(status: 0)
        }
    }
}
