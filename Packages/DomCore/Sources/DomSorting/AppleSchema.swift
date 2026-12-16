import DomCore
import Foundation

public struct AppleSchemaError: Error, Equatable {
    /// Where in the schema (`Letter.amount`), never what a letter says.
    public let at: String
}

public enum AppleSchema {
    /// Apple's AI leaves out a field it has nothing for, and `ModelAnswer.validate` wants every field: each field the
    /// schema lists and the answer lacks is written as null. An answer that isn't a JSON object stays as it is.
    public static func withNulls(_ json: String, for schema: JSONValue) -> String {
        guard case .object(let root) = schema, case .object(let properties) = root["properties"],
              var fields = try? JSONDecoder().decode([String: JSONValue].self, from: Data(json.utf8))
        else { return json }
        for name in properties.keys where fields[name] == nil {
            fields[name] = .null
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return (try? encoder.encode(fields)).map { String(decoding: $0, as: UTF8.self) } ?? json
    }
}

#if canImport(FoundationModels)
import FoundationModels

@available(macOS 26, iOS 26, *)
extension AppleSchema {
    /// The reading's JSON schema as one Apple's AI keeps its answer to. A field that may be null, or isn't required,
    /// becomes an optional one; Apple's schemas have no null type.
    public static func generationSchema(from schema: JSONValue, name: String = "Letter") throws -> GenerationSchema {
        let root = try node(schema, name: name)
        guard !root.isNullable else { throw AppleSchemaError(at: name) }
        return try GenerationSchema(root: root.schema, dependencies: [])
    }

    private struct Node {
        let schema: DynamicGenerationSchema
        let isNullable: Bool
    }

    private static let null: JSONValue = .object(["type": .string("null")])

    private static func node(_ value: JSONValue, name: String) throws -> Node {
        guard case .object(let fields) = value else { throw AppleSchemaError(at: name) }
        if case .array(let options) = fields["anyOf"] {
            let choices = options.filter { $0 != null }
            let isNullable = choices.count < options.count
            if choices.count == 1, let only = choices.first {
                return Node(schema: try node(only, name: name).schema, isNullable: isNullable)
            }
            let schemas = try choices.enumerated().map { try node($1, name: "\(name)\($0)").schema }
            guard !schemas.isEmpty else { throw AppleSchemaError(at: name) }
            return Node(schema: DynamicGenerationSchema(name: name, anyOf: schemas), isNullable: isNullable)
        }
        var types: [String] = []
        switch fields["type"] {
        case .string(let type): types = [type]
        case .array(let list): types = list.compactMap { if case .string(let type) = $0 { type } else { nil } }
        default: throw AppleSchemaError(at: name)
        }
        let isNullable = types.contains("null")
        types.removeAll { $0 == "null" }
        guard types.count == 1, let type = types.first else { throw AppleSchemaError(at: name) }

        switch type {
        case "string":
            if case .array(let choices) = fields["enum"] {
                let words = choices.compactMap { if case .string(let word) = $0 { word } else { nil } }
                guard words.count == choices.count, !words.isEmpty else { throw AppleSchemaError(at: name) }
                return Node(schema: DynamicGenerationSchema(name: name, anyOf: words), isNullable: isNullable)
            }
            return Node(schema: DynamicGenerationSchema(type: String.self), isNullable: isNullable)
        case "number":
            return Node(schema: DynamicGenerationSchema(type: Double.self), isNullable: isNullable)
        case "integer":
            return Node(schema: DynamicGenerationSchema(type: Int.self), isNullable: isNullable)
        case "boolean":
            return Node(schema: DynamicGenerationSchema(type: Bool.self), isNullable: isNullable)
        case "array":
            guard let items = fields["items"] else { throw AppleSchemaError(at: name) }
            return Node(schema: DynamicGenerationSchema(arrayOf: try node(items, name: name + "Item").schema), isNullable: isNullable)
        case "object":
            guard case .object(let properties) = fields["properties"] else { throw AppleSchemaError(at: name) }
            var required: [String] = []
            if case .array(let list) = fields["required"] {
                required = list.compactMap { if case .string(let key) = $0 { key } else { nil } }
            }
            // The answer is written in this order: the schema's `required` order, then the rest by name.
            let keys = required.filter { properties[$0] != nil } + properties.keys.filter { !required.contains($0) }.sorted()
            let list = try keys.map { key in
                let child = try node(properties[key] ?? .null, name: name + key.prefix(1).uppercased() + key.dropFirst())
                return DynamicGenerationSchema.Property(
                    name: key, schema: child.schema, isOptional: child.isNullable || !required.contains(key)
                )
            }
            return Node(schema: DynamicGenerationSchema(name: name, properties: list), isNullable: isNullable)
        default:
            throw AppleSchemaError(at: name)
        }
    }
}
#endif
