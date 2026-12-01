import Foundation

/// What a letter keeps track of. The order is the order of tiles on a folder home.
public enum FactKind: String, Codable, CaseIterable, Sendable {
    case vehicle, lease, insurance, contract, checkDue, expires

    public var label: String {
        switch self {
        case .vehicle: "Vehicle"
        case .lease: "Lease"
        case .insurance: "Insurance"
        case .contract: "Contract"
        case .checkDue: "Check due"
        case .expires: "Expires"
        }
    }

    /// The kind's fields in order. Keys are stored in the details file and never renamed.
    public var fields: [FactField] {
        switch self {
        case .insurance: [
            FactField("insurer", "Insurer", .text),
            FactField("covers", "Covers", .text),
            FactField("policyNumber", "Policy number", .text),
            FactField("costPerYear", "Per year", .amount, onTile: true),
            FactField("start", "Start", .day),
            FactField("end", "Runs until", .day, onTile: true),
            FactField("noticePeriod", "Notice", .period),
        ]
        case .contract: [
            FactField("provider", "Provider", .text),
            FactField("what", "What", .text),
            FactField("customerNumber", "Customer number", .text),
            FactField("costPerMonth", "Per month", .amount, onTile: true),
            FactField("start", "Start", .day),
            FactField("minimumTermUntil", "Minimum term until", .day, onTile: true),
            FactField("noticePeriod", "Notice", .period),
        ]
        case .lease: [
            FactField("landlord", "Landlord", .text),
            FactField("address", "Address", .text),
            FactField("sizeSquareMetres", "Size (m²)", .number, onTile: true),
            FactField("rooms", "Rooms", .number, onTile: true),
            FactField("rent", "Rent", .amount, onTile: true),
            FactField("extraCosts", "Extra costs", .amount),
            FactField("deposit", "Deposit", .amount),
            FactField("start", "Start", .day),
            FactField("noticePeriod", "Notice", .period),
        ]
        case .vehicle: [
            FactField("makeAndModel", "Make and model", .text, onTile: true),
            FactField("plate", "Plate", .text),
            FactField("vin", "VIN", .text),
            FactField("firstRegistration", "First registration", .day, onTile: true),
        ]
        case .checkDue: [
            FactField("what", "What", .text),
            FactField("lastDone", "Last done", .day, onTile: true),
            FactField("nextDue", "Next due", .day),
        ]
        case .expires: [
            FactField("what", "What", .text),
            FactField("expiresOn", "Expires on", .day),
        ]
        }
    }

    /// The fields that name who or what the facts come from, first set one wins (a vehicle by plate, else VIN).
    public var providerKeys: [String] {
        switch self {
        case .insurance: ["insurer"]
        case .contract: ["provider"]
        case .lease: ["landlord"]
        case .vehicle: ["plate", "vin"]
        case .checkDue, .expires: ["what"]
        }
    }

    /// Fields that only break a tie between several letters that could be replaced.
    public var tieBreakKeys: [String] {
        switch self {
        case .insurance: ["covers", "policyNumber"]
        case .contract: ["what", "customerNumber"]
        case .lease: ["address"]
        case .vehicle, .checkDue, .expires: []
        }
    }

    public func field(_ key: String) -> FactField? {
        fields.first { $0.key == key }
    }
}

public enum FactFieldType: Sendable {
    case text, day, amount, number, period
}

public struct FactField: Equatable, Sendable {
    public let key: String
    public let label: String
    public let type: FactFieldType
    /// One of the up to 3 rows a folder home tile shows.
    public let onTile: Bool

    init(_ key: String, _ label: String, _ type: FactFieldType, onTile: Bool = false) {
        self.key = key
        self.label = label
        self.type = type
        self.onTile = onTile
    }
}

/// A notice period: 1 to 36 days, weeks, months or years.
public struct FactPeriod: Codable, Equatable, Sendable {
    public enum Unit: String, Codable, CaseIterable, Sendable {
        case day, week, month, year
    }

    public var count: Int
    public var unit: Unit

    public init(count: Int, unit: Unit) {
        self.count = count
        self.unit = unit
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

/// One field's value, read for its type.
public enum FactValue: Equatable, Sendable {
    case text(String)
    case day(Day)
    case amount(Amount)
    case number(Double)
    case period(FactPeriod)

    var json: JSONValue {
        switch self {
        case .text(let text): .string(text)
        case .day(let day): .string(day.description)
        case .amount(let amount): .object(["minor": .integer(amount.minor), "currency": .string(amount.currency)])
        case .number(let number): number.rounded() == number && abs(number) < 1e15 ? .integer(Int64(number)) : .number(number)
        case .period(let period): .object(["count": .integer(Int64(period.count)), "unit": .string(period.unit.rawValue)])
        }
    }

    init?(_ json: JSONValue, as type: FactFieldType) {
        switch (type, json) {
        case (.text, .string(let text)) where !text.isEmpty:
            self = .text(text)
        case (.day, .string(let text)):
            guard let day = Day(string: text) else { return nil }
            self = .day(day)
        case (.amount, .object(let object)):
            guard case .integer(let minor)? = object["minor"], case .string(let currency)? = object["currency"] else { return nil }
            self = .amount(Amount(minor: minor, currency: currency))
        case (.number, .integer(let number)):
            self = .number(Double(number))
        case (.number, .number(let number)):
            self = .number(number)
        case (.period, .object(let object)):
            guard case .integer(let count)? = object["count"], case .string(let raw)? = object["unit"],
                  let unit = FactPeriod.Unit(rawValue: raw), let count = Int(exactly: count)
            else { return nil }
            self = .period(FactPeriod(count: count, unit: unit))
        default:
            return nil
        }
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

    public func text(_ key: String) -> String? {
        if case .text(let text)? = self[key] { text } else { nil }
    }

    public func day(_ key: String) -> Day? {
        if case .day(let day)? = self[key] { day } else { nil }
    }

    public func amount(_ key: String) -> Amount? {
        if case .amount(let amount)? = self[key] { amount } else { nil }
    }

    public func number(_ key: String) -> Double? {
        if case .number(let number)? = self[key] { number } else { nil }
    }

    public func period(_ key: String) -> FactPeriod? {
        if case .period(let period)? = self[key] { period } else { nil }
    }

    /// Who or what the facts come from: the insurer, the landlord, a vehicle's plate (else VIN).
    public var provider: String? {
        kind.providerKeys.lazy.compactMap { text($0) }.first
    }

    /// Every field of the kind that is set, in the table's order.
    public var setFields: [(field: FactField, value: FactValue)] {
        kind.fields.compactMap { field in self[field.key].map { (field, $0) } }
    }

    /// "Car insurance" from what it covers, else the kind's label.
    public var heading: String {
        guard kind == .insurance, let covers = text("covers") else { return kind.label }
        let capitalised = covers.prefix(1).uppercased() + covers.dropFirst()
        return covers.localizedCaseInsensitiveContains("insurance") ? capitalised : capitalised + " insurance"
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
