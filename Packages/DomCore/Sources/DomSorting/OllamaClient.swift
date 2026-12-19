import DomCore
import Foundation

public enum OllamaError: Error, Equatable {
    /// The address is not this Mac. Dom never sends a document anywhere else.
    case notLoopback
    /// The model runs on ollama.com, not on this Mac. Nothing is sent to it.
    case cloudModel
    case unreachable
    case timeout
    case badResponse(status: Int)
    /// Ollama couldn't download the model.
    case pullFailed
}

public struct ChatMessage: Codable, Equatable, Sendable {
    public var role: String
    public var content: String

    public init(role: String, content: String) {
        self.role = role
        self.content = content
    }

    public static func system(_ content: String) -> ChatMessage { ChatMessage(role: "system", content: content) }
    public static func user(_ content: String) -> ChatMessage { ChatMessage(role: "user", content: content) }
    public static func assistant(_ content: String) -> ChatMessage { ChatMessage(role: "assistant", content: content) }
}

/// Talks to Ollama on this Mac only. The one connection for reading.
public struct OllamaClient: Sendable {
    public static let defaultBaseURL = URL(string: "http://127.0.0.1:11434")!
    static let loopbackHosts: Set<String> = ["127.0.0.1", "::1", "[::1]"]

    public let baseURL: URL
    private let session: URLSession

    /// Ollama on this Mac at its usual address.
    public init() {
        self.init(loopback: Self.defaultBaseURL)
    }

    public init(baseURL: URL) throws {
        guard Self.isLoopback(baseURL) else { throw OllamaError.notLoopback }
        self.init(loopback: baseURL)
    }

    private init(loopback baseURL: URL) {
        self.baseURL = baseURL
        let configuration = URLSessionConfiguration.ephemeral
        // No system or PAC proxy: the request goes straight to this Mac.
        configuration.connectionProxyDictionary = [:]
        session = URLSession(configuration: configuration)
    }

    public static func isLoopback(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host = url.host(percentEncoded: false)?.lowercased()
        else { return false }
        return loopbackHosts.contains(host)
    }

    /// Names of the models installed in Ollama that run on this Mac; cloud models are left out.
    public func installedModels() async throws -> [String] {
        let data = try await send(path: "api/tags", body: nil as String?, timeout: 10)
        return try LocalModel.names(inTags: data)
    }

    /// What a model can do, e.g. `completion`, `thinking`.
    public func capabilities(of model: String) async throws -> [String] {
        struct Show: Decodable { let capabilities: [String]? }
        let data = try await send(path: "api/show", body: ["model": model], timeout: 30)
        return try JSONDecoder().decode(Show.self, from: data).capabilities ?? []
    }

    /// Asks once, without streaming, for an answer in `format` (a JSON schema). Returns the answer's text.
    public func chat(
        model: String, messages: [ChatMessage], format: JSONValue, think: Bool?, timeout: TimeInterval
    ) async throws -> String {
        guard !LocalModel.isCloud(model) else { throw OllamaError.cloudModel }
        let body = ChatRequest(
            model: model, messages: messages, stream: false, format: format,
            options: .init(temperature: 0, contextLength: 8192), keepAlive: "10m", think: think
        )
        let data = try await send(path: "api/chat", body: body, timeout: timeout)
        return try JSONDecoder().decode(ChatResponse.self, from: data).message.content
    }

    /// Asks Ollama on this Mac to download a model and keep it here. Reports how much is done (0...1) when Ollama says.
    /// Only model files come down; no letter or text is sent.
    public func pull(_ model: String, progress: @Sendable (Double?) async -> Void) async throws {
        guard !LocalModel.isCloud(model) else { throw OllamaError.cloudModel }
        var request = URLRequest(url: baseURL.appending(path: "api/pull"), timeoutInterval: 60)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(["model": model])
        let bytes: URLSession.AsyncBytes
        let response: URLResponse
        do {
            (bytes, response) = try await session.bytes(for: request, delegate: NoRedirects())
        } catch is URLError {
            throw OllamaError.unreachable
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw OllamaError.badResponse(status: status) }
        do {
            for try await line in bytes.lines {
                switch try PullLine(Data(line.utf8)) {
                case .progress(let done): await progress(done)
                case .success: return
                }
            }
        } catch let error as URLError where error.code == .timedOut {
            throw OllamaError.timeout
        } catch is URLError {
            throw OllamaError.unreachable
        }
        throw OllamaError.pullFailed
    }

    /// One line of Ollama's streamed `/api/pull` answer.
    enum PullLine: Equatable {
        case progress(Double?)
        case success

        init(_ data: Data) throws {
            struct Line: Decodable {
                let status: String?
                let error: String?
                let total: Double?
                let completed: Double?
            }
            let line = try JSONDecoder().decode(Line.self, from: data)
            if line.error != nil { throw OllamaError.pullFailed }
            if line.status == "success" {
                self = .success
            } else if let total = line.total, total > 0 {
                self = .progress(min(max((line.completed ?? 0) / total, 0), 1))
            } else {
                self = .progress(nil)
            }
        }
    }

    struct ChatRequest: Encodable {
        struct Options: Encodable {
            let temperature: Double
            let contextLength: Int

            enum CodingKeys: String, CodingKey {
                case temperature
                case contextLength = "num_ctx"
            }
        }

        let model: String
        let messages: [ChatMessage]
        let stream: Bool
        let format: JSONValue
        let options: Options
        let keepAlive: String
        let think: Bool?

        enum CodingKeys: String, CodingKey {
            case model, messages, stream, format, options, think
            case keepAlive = "keep_alive"
        }
    }

    private struct ChatResponse: Decodable {
        let message: ChatMessage
    }

    private func send<Body: Encodable>(path: String, body: Body?, timeout: TimeInterval) async throws -> Data {
        var request = URLRequest(url: baseURL.appending(path: path), timeoutInterval: timeout)
        if let body {
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(body)
        }
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request, delegate: NoRedirects())
        } catch let error as URLError where error.code == .timedOut {
            throw OllamaError.timeout
        } catch is URLError {
            throw OllamaError.unreachable
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw OllamaError.badResponse(status: status) }
        return data
    }
}

/// A redirect could point somewhere else (away from this Mac, or to another server with the key); never follow one.
final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest
    ) async -> URLRequest? {
        nil
    }
}
