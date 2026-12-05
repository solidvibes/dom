import DomCore
import Foundation

/// The only connection to a server outside the owner's devices: one cleaned letter the owner confirmed goes to Claude.
/// No cookies, cache or stored credentials; nothing is logged.
struct ClaudeClient: LetterExplaining {
    private static let address = URL(string: "https://api.anthropic.com/v1/messages")!

    private let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 300
        configuration.timeoutIntervalForResource = 300
        return URLSession(configuration: configuration)
    }()

    func explain(_ letter: CleanedLetter, language: ExplainLanguage, key: String) async throws(ExplainError) -> String {
        var request = URLRequest(url: Self.address, timeoutInterval: 300)
        request.httpMethod = "POST"
        for (name, value) in ClaudeMessages.headers {
            request.setValue(value, forHTTPHeaderField: name)
        }
        request.setValue(key, forHTTPHeaderField: "x-api-key")
        request.httpBody = try ClaudeMessages.body(for: letter, language: language)
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError {
            // Cancelled by the owner: the model drops whatever comes back.
            throw ClaudeMessages.error(for: error) ?? .failed(status: 0)
        } catch {
            throw .failed(status: 0)
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        return try ClaudeMessages.answer(status: status, data: data)
    }
}
