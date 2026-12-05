import Foundation

/// What a card is about. Picks only a new card's starter list, its identity field and the question's words.
public enum CardKind: String, Codable, CaseIterable, Sendable {
    case car, home, person, employer, company

    /// The fields that tell two cards apart, first set one wins (a car by plate, else VIN).
    public var identityKeys: [String] {
        switch self {
        case .car: ["plate", "vin"]
        case .home: ["address"]
        case .person: ["name"]
        case .employer: ["employer"]
        case .company: []
        }
    }

    /// The section that holds the identity fields; a company has none.
    public var identitySection: String? {
        switch self {
        case .car: "vehicle"
        case .home: "home"
        case .person: "person"
        case .employer: "job"
        case .company: nil
        }
    }

    /// The fields the reader asks for besides the picked section's: car make and model, plate, VIN.
    public var identityFields: [FactField] {
        guard let identitySection, let section = CardSections.section(identitySection) else { return [] }
        let keys = self == .car ? ["makeAndModel", "plate", "vin"] : identityKeys
        return keys.compactMap { section.field($0) }
    }

    /// "New car: …?"
    public var noun: String {
        switch self {
        case .car: "car"
        case .home: "home"
        case .person: "person"
        case .employer: "employer"
        case .company: "company"
        }
    }

    /// The word a past card's status starts with: "sold 2023-06-30".
    public var pastWord: String {
        switch self {
        case .car: "sold"
        case .home: "moved out"
        case .person: "ended"
        case .employer: "left"
        case .company: "ended"
        }
    }

    /// A new card's title from its identity values: "VW Golf · M-AB 1234", the address, the name, the employer.
    public func title(from values: [String: String]) -> String? {
        let parts: [String?] = switch self {
        case .car: [values["makeAndModel"], values["plate"] ?? values["vin"]]
        case .home: [values["address"]]
        case .person: [values["name"]]
        case .employer: [values["employer"]]
        case .company: []
        }
        let title = parts.compactMap { $0.flatMap { FactRules.text($0) } }.joined(separator: " · ")
        return title.isEmpty ? nil : title
    }

    /// The sections a new card starts with, by its top folder's built-in name; a person card in a folder with
    /// another name gets every person section.
    public func starterSections(topFolder: String) -> [String] {
        switch self {
        case .car: ["vehicle", "insurance", "carTax", "tuv", "service", "financing", "breakdown"]
        case .home: ["home", "lease", "electricity", "heating", "internet", "phone", "homeContents", "broadcasting"]
        case .employer: ["job", "workPension"]
        case .company: ["tax", "bank", "insurance", "phone", "internet"]
        case .person:
            switch topFolder {
            case "Health": Self.healthPerson
            case "Bank & Tax": Self.bankPerson
            case "Other": Self.otherPerson
            default: Self.healthPerson + Self.bankPerson.dropFirst() + Self.otherPerson.dropFirst()
            }
        }
    }

    private static let healthPerson = ["person", "health", "extraHealth", "dentist", "doctor", "vaccination"]
    private static let bankPerson = ["person", "tax", "pension", "liability", "legal", "bank"]
    private static let otherPerson = ["person", "address", "passport", "idCard", "drivingLicence"]

    /// The kind of a built-in top folder's cards.
    public static func builtIn(topFolder: String) -> CardKind? {
        switch topFolder {
        case "Car": .car
        case "Apartment": .home
        case "Health", "Bank & Tax", "Other": .person
        case "Work": .employer
        default: nil
        }
    }

    /// A person folder's first card.
    public static let meTitle = "Me"
}

/// How a section's field becomes a deadline.
public enum CardDeadlineRule: Equatable, Sendable {
    /// The last day to cancel: `end` minus `notice`, rolled forward yearly.
    case cancel(end: String, notice: String)
    /// A check that is due: "Book TÜV".
    case due(String)
    /// A document that expires: "Passport expires".
    case expires(String)

    /// The field the deadline is recorded under.
    public var field: String {
        switch self {
        case .cancel(let end, _): end
        case .due(let field), .expires(let field): field
        }
    }
}

/// One section of the catalogue: its heading, its typed fields, and what it does on a card.
public struct CardSection: Equatable, Sendable {
    /// Stored in the companion and never renamed.
    public let key: String
    /// The `## ` heading written on the card.
    public let name: String
    public let fields: [FactField]
    /// Who the contract is with; a newer letter naming another moves the old contract's fields to history.
    public let keyField: String?
    /// A repeatable section's identity field (`## Bank account · <bank>` by IBAN); `nil` for one per card.
    public let instanceField: String?
    /// The fields a folder home shows for it.
    public let summary: [String]
    public let deadlines: [CardDeadlineRule]
    /// The words in a deadline's title: "Last day to cancel Allianz insurance", "Book TÜV".
    public let noun: String
    /// Fields added to the catalogue after cards were written: the reader asks for them and adds their line, once,
    /// to a section without it.
    public let addedFields: [String]

    init(
        _ key: String, _ name: String, _ fields: [FactField], keyField: String? = nil, instanceField: String? = nil,
        summary: [String], deadlines: [CardDeadlineRule] = [], noun: String? = nil, addedFields: [String] = []
    ) {
        self.key = key
        self.name = name
        self.fields = fields
        self.keyField = keyField
        self.instanceField = instanceField
        self.summary = summary
        self.deadlines = deadlines
        self.noun = noun ?? name
        self.addedFields = addedFields
    }

    public var isRepeatable: Bool { instanceField != nil }

    /// The one field that holds the contract's number (policy, customer, member, contract, contribution, tax or pension insurance number); the first by kind order when several.
    public var numberField: String? {
        AccountNumberKind.allCases.flatMap(\.fields).first { field($0) != nil }
    }

    public func field(_ key: String) -> FactField? {
        fields.first { $0.key == key }
    }

    /// The catalogue field written under this label, ignoring case.
    public func field(label: String) -> FactField? {
        fields.first { $0.label.caseInsensitiveCompare(label) == .orderedSame }
    }
}

/// The one table of card sections. Keys are stored and never renamed; labels are written on the card.
public enum CardSections {
    public static let all: [CardSection] = vehicle + insurances + contracts + others

    public static func section(_ key: String) -> CardSection? {
        all.first { $0.key == key }
    }

    /// The catalogue section a `## ` heading names, ignoring case.
    public static func section(named name: String) -> CardSection? {
        all.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }
    }

    private static let vehicle = [
        CardSection("vehicle", "Car details", [
            FactField("makeAndModel", "Make and model", .text),
            FactField("plate", "Plate", .text),
            FactField("vin", "VIN", .text),
            FactField("firstRegistration", "First registration", .day),
        ], summary: ["makeAndModel", "plate"]),
    ]

    private static let insurances = [
        ("insurance", "Insurance", "insurance"),
        ("homeContents", "Home contents insurance", "home contents insurance"),
        ("extraHealth", "Extra or dental insurance", "extra insurance"),
        ("liability", "Personal liability insurance", "liability insurance"),
        ("legal", "Legal insurance", "legal insurance"),
        ("breakdown", "Breakdown cover", "breakdown cover"),
    ].map { key, name, noun in
        CardSection(key, name, [
            FactField("insurer", "Insurer", .text),
            FactField("covers", "Covers", .text),
            FactField("policyNumber", "Policy number", .text),
            FactField("costPerYear", "Per year", .amount),
            FactField("start", "Start", .day),
            FactField("end", "Runs until", .day),
            FactField("noticePeriod", "Notice period", .period),
        ], keyField: "insurer", summary: ["insurer", "costPerYear"],
        deadlines: [.cancel(end: "end", notice: "noticePeriod")], noun: noun)
    }

    private static let contracts = [
        ("electricity", "Electricity", "electricity"),
        ("heating", "Heating or gas", "heating"),
        ("internet", "Internet", "internet"),
        ("phone", "Phone", "phone contract"),
    ].map { key, name, noun in
        CardSection(key, name, [
            FactField("provider", "Provider", .text),
            FactField("customerNumber", "Customer number", .text),
            FactField("costPerMonth", "Per month", .amount),
            FactField("start", "Start", .day),
            FactField("minimumTermUntil", "Minimum term until", .day),
            FactField("noticePeriod", "Notice period", .period),
        ], keyField: "provider", summary: ["provider", "costPerMonth"],
        deadlines: [.cancel(end: "minimumTermUntil", notice: "noticePeriod")], noun: noun)
    }

    private static let checks = [
        ("tuv", "TÜV", "TÜV"),
        ("service", "Service", "service"),
        ("dentist", "Dentist check-up", "dentist check-up"),
        ("doctor", "Doctor check-up", "doctor check-up"),
    ].map { key, name, noun in
        CardSection(key, name, [
            FactField("lastDone", "Last done", .day),
            FactField("nextDue", "Next due", .day),
        ], summary: ["nextDue"], deadlines: [.due("nextDue")], noun: noun)
    }

    private static let documents = [
        ("passport", "Passport"),
        ("idCard", "ID card"),
        ("drivingLicence", "Driving licence"),
    ].map { key, name in
        CardSection(
            key, name, [FactField("number", "Number", .text), FactField("expiresOn", "Expires on", .day)],
            summary: ["number", "expiresOn"], deadlines: [.expires("expiresOn")], addedFields: ["number"]
        )
    }

    private static let others: [CardSection] = [
        CardSection("financing", "Financing or leasing", [
            FactField("provider", "Provider", .text),
            FactField("contractNumber", "Contract number", .text),
            FactField("costPerMonth", "Per month", .amount),
            FactField("end", "Runs until", .day),
        ], keyField: "provider", summary: ["provider", "costPerMonth"]),
        CardSection("carTax", "Car tax", [FactField("costPerYear", "Per year", .amount)], summary: ["costPerYear"]),
    ] + checks + [
        CardSection("person", "Person", [FactField("name", "Name", .text)], summary: ["name"]),
        CardSection("address", "Address", [
            FactField("address", "Address", .text),
            FactField("movedIn", "Moved in", .day),
            FactField("movedOut", "Moved out", .day),
        ], instanceField: "address", summary: ["address", "movedIn"], addedFields: ["address", "movedIn", "movedOut"]),
        CardSection("home", "Home", [
            FactField("address", "Address", .text),
            FactField("sizeSquareMetres", "Size (m²)", .number),
            FactField("rooms", "Rooms", .number),
        ], summary: ["address", "sizeSquareMetres"]),
        CardSection("lease", "Lease", [
            FactField("landlord", "Landlord", .text),
            FactField("rent", "Rent", .amount),
            FactField("extraCosts", "Extra costs", .amount),
            FactField("deposit", "Deposit", .amount),
            FactField("start", "Start", .day),
            FactField("noticePeriod", "Notice period", .period),
        ], keyField: "landlord", summary: ["rent"]),
        CardSection("broadcasting", "Broadcasting fee", [
            FactField("contributionNumber", "Contribution number", .text),
            FactField("costPerMonth", "Per month", .amount),
        ], summary: ["costPerMonth"]),
        CardSection("health", "Health insurance", [
            FactField("insurer", "Insurer", .text),
            FactField("memberNumber", "Member number", .text),
            FactField("costPerMonth", "Per month", .amount),
        ], keyField: "insurer", summary: ["insurer"]),
        CardSection("vaccination", "Vaccination", [
            FactField("what", "What", .text),
            FactField("nextDue", "Next due", .day),
        ], instanceField: "what", summary: ["nextDue"], deadlines: [.due("nextDue")], noun: "vaccination"),
        CardSection("tax", "Tax", [
            FactField("taxID", "Tax ID", .text),
            FactField("taxNumber", "Tax number", .text),
            FactField("taxOffice", "Tax office", .text),
        ], summary: ["taxOffice"]),
        CardSection("pension", "Pension", [FactField("insuranceNumber", "Insurance number", .text)], summary: []),
        CardSection("bank", "Bank account", [
            FactField("bank", "Bank", .text),
            FactField("iban", "IBAN", .text),
        ], keyField: "bank", instanceField: "iban", summary: ["bank"]),
        CardSection("job", "Job", [
            FactField("employer", "Employer", .text),
            FactField("start", "Start", .day),
            FactField("end", "End", .day),
            FactField("noticePeriod", "Notice period", .period),
        ], keyField: "employer", summary: ["employer"]),
        CardSection("workPension", "Pension at work", [
            FactField("provider", "Provider", .text),
            FactField("contractNumber", "Contract number", .text),
        ], keyField: "provider", summary: ["provider"]),
    ] + documents
}
