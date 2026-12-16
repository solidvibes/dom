import DomCore
@testable import DomSorting
import Foundation
import Testing

struct AppleSchemaTests {
    let today = Day(year: 2026, month: 10, day: 31)!
    var schema: JSONValue {
        ReadingRequest(topics: .starter, folders: ["Apartment", "Holidays", "Other"], today: today).schema
    }

    @Test func missingFieldsBecomeNull() throws {
        let filled = AppleSchema.withNulls(#"{"sender": "Lichtwerke", "type": "Bill"}"#, for: schema)
        let fields = try JSONDecoder().decode([String: JSONValue].self, from: Data(filled.utf8))
        #expect(fields["sender"] == .string("Lichtwerke"))
        #expect(fields["amount"] == JSONValue.null)
        #expect(fields["appointmentEnd"] == JSONValue.null)
        #expect(fields.count == 15)
    }

    @Test func aCompleteAnswerKeepsItsValues() throws {
        let answer = #"{"amount": {"currency": "EUR", "value": 84.2}, "sender": "Lichtwerke"}"#
        let fields = try JSONDecoder().decode([String: JSONValue].self, from: Data(AppleSchema.withNulls(answer, for: schema).utf8))
        #expect(fields["amount"] == .object(["value": .number(84.2), "currency": .string("EUR")]))
    }

    @Test func anAnswerThatIsNotAnObjectStaysAsItIs() {
        #expect(AppleSchema.withNulls("Sorry, I can't", for: schema) == "Sorry, I can't")
        #expect(AppleSchema.withNulls("{}", for: .string("x")) == "{}")
    }
}

#if canImport(FoundationModels)
import FoundationModels

struct AppleGenerationSchemaTests {
    let today = Day(year: 2026, month: 10, day: 31)!

    func readingSchema() -> JSONValue {
        ReadingRequest(topics: .starter, folders: ["Apartment", "Holidays", "Other"], today: today).schema
    }

    @available(macOS 26, iOS 26, *)
    func encoded(_ schema: GenerationSchema) throws -> [String: JSONValue] {
        try JSONDecoder().decode([String: JSONValue].self, from: JSONEncoder().encode(schema))
    }

    @Test func theReadingSchemaBecomesOneApplesAIAccepts() throws {
        guard #available(macOS 26, iOS 26, *) else { return }
        let schema = try AppleSchema.generationSchema(from: readingSchema())
        let text = schema.debugDescription
        for name in ModelAnswer.fieldNames + ModelAnswer.appointmentNames {
            #expect(text.contains(name))
        }
        #expect(text.contains("Apartment/Rent"))
        #expect(text.contains("toPay"))
    }

    @Test func nullableFieldsAreOptionalAndTheRestAreRequired() throws {
        guard #available(macOS 26, iOS 26, *) else { return }
        let schema = try AppleSchema.generationSchema(from: .object([
            "type": .string("object"),
            "properties": .object([
                "name": .object(["type": .string("string")]),
                "note": .object(["type": .array([.string("string"), .string("null")])]),
                "total": .object(["anyOf": .array([
                    .object(["type": .string("object"), "properties": .object(["value": .object(["type": .string("number")])]), "required": .array([.string("value")])]),
                    .object(["type": .string("null")]),
                ])]),
            ]),
            "required": .array([.string("name"), .string("note"), .string("total")]),
        ]))
        let fields = try encoded(schema)
        guard case .array(let required)? = fields["required"] else { Issue.record("no required list: \(schema.debugDescription)"); return }
        #expect(required == [.string("name")])
    }

    @Test func aSchemaItCannotKeepToIsRefused() {
        guard #available(macOS 26, iOS 26, *) else { return }
        #expect(throws: AppleSchemaError.self) { try AppleSchema.generationSchema(from: .string("x")) }
        #expect(throws: AppleSchemaError.self) {
            try AppleSchema.generationSchema(from: .object(["type": .array([.string("string"), .string("number")])]))
        }
        #expect(throws: AppleSchemaError.self) {
            try AppleSchema.generationSchema(from: .object(["type": .array([.string("object"), .string("null")]), "properties": .object([:])]))
        }
    }
}
#endif
