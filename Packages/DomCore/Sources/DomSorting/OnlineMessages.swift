import DomCore
import Foundation

/// The reading schema as the online AIs take it. `ReadingRequest.schema` itself stays as local models get it.
public enum OnlineSchema {
    /// Neither Mistral's nor Anthropic's docs name an enum limit; 100 keeps the request small.
    public static let maxEnum = 100
    /// Anthropic's structured outputs, checked 2026-12-19: at most 16 fields with `anyOf` or a type list and 24 fields
    /// left out of `required`, across the whole schema. Mistral's docs name no schema limits.
    public static let maxUnionParameters = 16
    public static let maxOptionalParameters = 24

    /// Every object gets `additionalProperties: false` (inside `anyOf` too); an enum longer than `maxEnum` becomes a
    /// plain string, which `ModelAnswer.validate` checks against the places.
    public static func strict(_ schema: JSONValue, maxEnum: Int = maxEnum) -> JSONValue {
        guard case .object(var fields) = schema else { return schema }
        if case .object(let properties) = fields["properties"] {
            fields["properties"] = .object(properties.mapValues { strict($0, maxEnum: maxEnum) })
        }
        if let items = fields["items"] {
            fields["items"] = strict(items, maxEnum: maxEnum)
        }
        if case .array(let options) = fields["anyOf"] {
            fields["anyOf"] = .array(options.map { strict($0, maxEnum: maxEnum) })
        }
        if isObject(fields["type"]) || fields["properties"] != nil {
            fields["additionalProperties"] = .bool(false)
        }
        if case .array(let values) = fields["enum"], values.count > maxEnum {
            fields["enum"] = nil
        }
        return .object(fields)
    }

    private static func isObject(_ type: JSONValue?) -> Bool {
        switch type {
        case .string("object"): true
        case .array(let types): types.contains(.string("object"))
        default: false
        }
    }
}

/// Mistral's chat completions request and response, pure. The reader adds the address and the key.
public enum MistralMessages {
    /// Pinned to the version, never an alias: Mistral 5 Flash (v5.0).
    public static let model = "mistral-5-0-flash"
    public static let maxTokens = 4_096
    public static let headers = ["content-type": "application/json"]

    /// Only the messages and the strict schema; no tools, no files, no metadata.
    public static func body(messages: [ChatMessage], schema: JSONValue) -> Data {
        let body = Body(
            model: model, messages: messages,
            response_format: .init(type: "json_schema", json_schema: .init(name: "letter", schema: OnlineSchema.strict(schema), strict: true)),
            temperature: 0, max_tokens: maxTokens
        )
        return encoded(body)
    }

    /// The first choice's text; text chunks joined when the content comes as a list.
    public static func answer(status: Int, data: Data) throws(OnlineReaderError) -> String {
        guard status == 200 else { throw error(status: status) }
        guard let response = try? JSONDecoder().decode(Response.self, from: data),
              let content = response.choices.first?.message.content
        else { throw .noAnswer }
        let text = content.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw .noAnswer }
        return text
    }

    static func error(status: Int) -> OnlineReaderError {
        switch status {
        case 401, 403: .keyRejected
        case 402: .noCredit
        case 429, 500...599: .busy
        default: .failed(status: status)
        }
    }

    // The API's own field names.

    private struct Body: Encodable {
        struct ResponseFormat: Encodable {
            struct Schema: Encodable {
                let name: String
                let schema: JSONValue
                let strict: Bool
            }

            let type: String
            let json_schema: Schema
        }

        let model: String
        let messages: [ChatMessage]
        let response_format: ResponseFormat
        let temperature: Double
        let max_tokens: Int
    }

    private struct Response: Decodable {
        struct Choice: Decodable {
            struct Message: Decodable {
                let content: Content?
            }

            let message: Message
        }

        let choices: [Choice]
    }

    private enum Content: Decodable {
        case text(String)
        case chunks([Chunk])

        struct Chunk: Decodable {
            let type: String
            let text: String?
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let text = try? container.decode(String.self) {
                self = .text(text)
            } else {
                self = .chunks(try container.decode([Chunk].self))
            }
        }

        var text: String {
            switch self {
            case .text(let text): text
            case .chunks(let chunks): chunks.filter { $0.type == "text" }.compactMap(\.text).joined()
            }
        }
    }
}

/// The Messages API request and response for reading a letter, pure. Explain's headers and model; the reader adds
/// the address and the key.
public enum ClaudeReadingMessages {
    public static let model = ClaudeMessages.model
    public static let maxTokens = 4_096
    public static let headers = ClaudeMessages.headers

    /// System messages go to `system`; the rest stay in order. No tools, no files, no metadata.
    public static func body(messages: [ChatMessage], schema: JSONValue) -> Data {
        let system = messages.filter { $0.role == "system" }.map(\.content).joined(separator: "\n\n")
        let body = Body(
            model: model, max_tokens: maxTokens,
            output_config: .init(effort: "low", format: .init(type: "json_schema", schema: OnlineSchema.strict(schema))),
            system: system, messages: messages.filter { $0.role != "system" }, fallbacks: "default"
        )
        return encoded(body)
    }

    /// The text blocks joined; a refusal is no answer.
    public static func answer(status: Int, data: Data) throws(OnlineReaderError) -> String {
        guard status == 200 else { throw error(status: status, data: data) }
        guard let response = try? JSONDecoder().decode(Response.self, from: data) else { throw .noAnswer }
        if response.stop_reason == "refusal" { throw .noAnswer }
        let text = response.content.filter { $0.type == "text" }.compactMap(\.text).joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw .noAnswer }
        return text
    }

    /// By the response's `error.type`, else by status. The error's own message is never read.
    static func error(status: Int, data: Data) -> OnlineReaderError {
        switch (try? JSONDecoder().decode(ErrorResponse.self, from: data))?.error.type {
        case "authentication_error", "permission_error": return .keyRejected
        case "billing_error": return .noCredit
        case "rate_limit_error", "overloaded_error", "api_error": return .busy
        default: break
        }
        switch status {
        case 401, 403: return .keyRejected
        case 402: return .noCredit
        case 429, 500...599: return .busy
        default: return .failed(status: status)
        }
    }

    // The API's own field names.

    private struct Body: Encodable {
        struct OutputConfig: Encodable {
            struct Format: Encodable {
                let type: String
                let schema: JSONValue
            }

            let effort: String
            let format: Format
        }

        let model: String
        let max_tokens: Int
        let output_config: OutputConfig
        let system: String
        let messages: [ChatMessage]
        let fallbacks: String
    }

    private struct Response: Decodable {
        struct Block: Decodable {
            let type: String
            let text: String?
        }

        let content: [Block]
        let stop_reason: String?
    }

    private struct ErrorResponse: Decodable {
        struct Detail: Decodable {
            let type: String
        }

        let error: Detail
    }
}

private func encoded(_ body: some Encodable) -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    // Strings, numbers and JSON values always encode.
    return try! encoder.encode(body)
}
