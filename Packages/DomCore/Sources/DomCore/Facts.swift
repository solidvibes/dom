import Foundation

/// What a letter kept track of before cards; read only, for Read folder again.
public enum FactKind: String, Codable, CaseIterable, Sendable {
    case vehicle, lease, insurance, contract, checkDue, expires

    /// The kind's fields in order. Keys are stored in the details file and never renamed.
    public var fields: [FactField] {
        switch self {
        case .insurance: [
            FactField("insurer", "Insurer", .text),
            FactField("covers", "Covers", .text),
            FactField("policyNumber", "Policy number", .text),
            FactField("costPerYear", "Per year", .amount),
            FactField("start", "Start", .day),
            FactField("end", "Runs until", .day),
            FactField("noticePeriod", "Notice", .period),
        ]
        case .contract: [
            FactField("provider", "Provider", .text),
            FactField("what", "What", .text),
            FactField("customerNumber", "Customer number", .text),
            FactField("costPerMonth", "Per month", .amount),
            FactField("start", "Start", .day),
            FactField("minimumTermUntil", "Minimum term until", .day),
            FactField("noticePeriod", "Notice", .period),
        ]
        case .lease: [
            FactField("landlord", "Landlord", .text),
            FactField("address", "Address", .text),
            FactField("sizeSquareMetres", "Size (m²)", .number),
            FactField("rooms", "Rooms", .number),
            FactField("rent", "Rent", .amount),
            FactField("extraCosts", "Extra costs", .amount),
            FactField("deposit", "Deposit", .amount),
            FactField("start", "Start", .day),
            FactField("noticePeriod", "Notice", .period),
        ]
        case .vehicle: [
            FactField("makeAndModel", "Make and model", .text),
            FactField("plate", "Plate", .text),
            FactField("vin", "VIN", .text),
            FactField("firstRegistration", "First registration", .day),
        ]
        case .checkDue: [
            FactField("what", "What", .text),
            FactField("lastDone", "Last done", .day),
            FactField("nextDue", "Next due", .day),
        ]
        case .expires: [
            FactField("what", "What", .text),
            FactField("expiresOn", "Expires on", .day),
        ]
        }
    }

    public func field(_ key: String) -> FactField? {
        fields.first { $0.key == key }
    }
}

/// One fact the kind has no field for: "Parking space" / "no. 14".
public struct ExtraFact: Codable, Equatable, Sendable {
    public var label: String
    public var value: String

    public init(label: String, value: String) {
        self.label = label
        self.value = value
    }
}

/// What a letter says about the thing it keeps track of. `fields` stay raw JSON, read through the kind's table,
/// so a field a newer Dom adds survives every write and a value that doesn't read counts as not set.
public struct Facts: Codable, Equatable, Sendable {
    public var kind: FactKind
    /// What the facts are about: "VW Golf · K-AB 1234", "Lindenstr. 12".
    public var thing: String?
    public var fields: [String: JSONValue]
    public var extra: [ExtraFact]

    public init(kind: FactKind, thing: String? = nil, fields: [String: JSONValue] = [:], extra: [ExtraFact] = []) {
        self.kind = kind
        self.thing = thing
        self.fields = fields
        self.extra = extra
    }

    public subscript(key: String) -> FactValue? {
        get {
            guard let field = kind.field(key), let json = fields[key] else { return nil }
            return FactValue(json, as: field.type)
        }
        set {
            fields[key] = newValue?.json
        }
    }

    enum CodingKeys: String, CodingKey, CaseIterable {
        case kind, thing, fields, extra
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        kind = try container.decode(FactKind.self, forKey: .kind)
        thing = try container.decodeIfPresent(String.self, forKey: .thing)
        fields = try container.decodeIfPresent([String: JSONValue].self, forKey: .fields) ?? [:]
        extra = try container.decodeIfPresent([ExtraFact].self, forKey: .extra) ?? []
    }

    /// Empty parts are left out.
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(kind, forKey: .kind)
        try container.encodeIfPresent(thing, forKey: .thing)
        if !fields.isEmpty { try container.encode(fields, forKey: .fields) }
        if !extra.isEmpty { try container.encode(extra, forKey: .extra) }
    }
}

/// The one deadline reminder Dom Sorter made for a letter.
public struct DeadlineReminder: Codable, Equatable, Sendable {
    public var deadline: Day
    public var externalID: String
    /// Dom Sorter ticked it done; nothing is made for this letter again. Written only when true.
    public var completed: Bool?

    public init(deadline: Day, externalID: String, completed: Bool? = nil) {
        self.deadline = deadline
        self.externalID = externalID
        self.completed = completed
    }

    enum CodingKeys: String, CodingKey, CaseIterable {
        case deadline, externalID, completed
    }
}
