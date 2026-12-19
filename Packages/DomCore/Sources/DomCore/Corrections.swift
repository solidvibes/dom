import Foundation

/// What the owner corrected on a letter, `.dom/corrections/<id>.json`, schema 1. Per field the newest correction wins;
/// a `null` value means the owner removed the field. Read by the reader and the apps, written only by the apps through
/// `CorrectionStore`. See docs/how-it-works/dom-folder.md.
public struct Corrections: Equatable, Sendable {
    public static let currentSchema = 1

    /// The fields the owner can correct.
    public enum Name: String, CaseIterable, Sendable {
        case sender, amount, dueDate, objectBy, recipient, iban, reference, appointment
    }

    public struct Entry: Equatable, Sendable {
        public var value: JSONValue
        public var updated: Date

        public init(value: JSONValue, updated: Date) {
            self.value = value
            self.updated = updated
        }
    }

    /// A corrected value, or the owner's removal of the field.
    public enum Corrected<Value: Equatable & Sendable>: Equatable, Sendable {
        case value(Value)
        case removed

        public var value: Value? {
            if case .value(let value) = self { value } else { nil }
        }
    }

    /// By field name, so a field a newer Dom wrote is kept as it was.
    public private(set) var entries: [String: Entry]

    public init(entries: [String: Entry] = [:]) {
        self.entries = entries
    }

    public var isEmpty: Bool { entries.isEmpty }

    public func entry(_ name: Name) -> Entry? { entries[name.rawValue] }

    public mutating func set(_ name: Name, to value: JSONValue, at updated: Date) {
        entries[name.rawValue] = Entry(value: value, updated: updated)
    }

    /// Per field the newest correction; on the same time the later version in the list.
    static func merged(_ versions: [Corrections]) -> Corrections {
        var merged = Corrections()
        for version in versions {
            for (name, entry) in version.entries where entry.updated >= (merged.entries[name]?.updated ?? .distantPast) {
                merged.entries[name] = entry
            }
        }
        return merged
    }

    // MARK: Typed values

    public func text(_ name: Name) -> Corrected<String>? {
        switch entry(name)?.value {
        case .string(let value): .value(value)
        case .null: .removed
        default: nil
        }
    }

    public func amount() -> Corrected<Amount>? { decoded(.amount) }
    public func day(_ name: Name) -> Corrected<Day>? { decoded(name) }
    public func appointment() -> Corrected<Appointment>? { decoded(.appointment) }

    private func decoded<Value: Decodable & Equatable & Sendable>(_ name: Name) -> Corrected<Value>? {
        guard let value = entry(name)?.value else { return nil }
        if value == .null { return .removed }
        guard let data = try? JSONEncoder().encode(value), let decoded = try? JSONDecoder().decode(Value.self, from: data) else { return nil }
        return .value(decoded)
    }

    /// The JSON a correction is stored as.
    public static func json(_ value: some Encodable) -> JSONValue {
        (try? JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(value))) ?? .null
    }

    // MARK: The file

    private struct File: Codable {
        var schema: Int
        var id: String
        var fields: [String: Wire]
    }

    private struct Wire: Codable {
        var value: JSONValue
        var updated: String
    }

    private static let timeStyle = Date.ISO8601FormatStyle(includingFractionalSeconds: true)

    /// `nil` when the data doesn't read or is from a newer schema.
    static func decode(_ data: Data) -> Corrections? {
        guard let file = try? JSONDecoder().decode(File.self, from: data), file.schema <= currentSchema else { return nil }
        var entries: [String: Entry] = [:]
        for (name, wire) in file.fields {
            guard let updated = (try? timeStyle.parse(wire.updated)) ?? (try? Date.ISO8601FormatStyle().parse(wire.updated)) else { return nil }
            entries[name] = Entry(value: wire.value, updated: updated)
        }
        return Corrections(entries: entries)
    }

    static func isNewerSchema(_ data: Data) -> Bool {
        (try? JSONDecoder().decode(File.self, from: data)).map { $0.schema > currentSchema } ?? false
    }

    func encoded(for id: DocumentID) throws -> Data {
        let file = File(
            schema: Self.currentSchema, id: id.hex,
            fields: entries.mapValues { Wire(value: $0.value, updated: $0.updated.formatted(Self.timeStyle)) }
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(file)
    }
}

/// The fields a correction can change, as one value, so the details and a reader's answer follow the same rules.
public struct CorrectableFields: Equatable, Sendable {
    public var sender: String?
    public var amount: Amount?
    public var dueDate: Day?
    public var objectBy: Day?
    public var appointment: Appointment?
    public var toDo: String?
    public var payment: PaymentMark?
    public var paymentDetails: PaymentDetails?

    public init(
        sender: String?, amount: Amount?, dueDate: Day?, objectBy: Day?, appointment: Appointment?, toDo: String?,
        payment: PaymentMark?, paymentDetails: PaymentDetails?
    ) {
        self.sender = sender
        self.amount = amount
        self.dueDate = dueDate
        self.objectBy = objectBy
        self.appointment = appointment
        self.toDo = toDo
        self.payment = payment
        self.paymentDetails = paymentDetails
    }
}

extension Corrections {
    /// The corrections laid over what was read; a field with no correction stays as it was.
    /// - A corrected amount or sender writes a "Pay …" to-do again.
    /// - A corrected pay-by day drops the appointment, unless the appointment was corrected after it.
    /// - A corrected object-by day moves the reminder when that is the day the reminder is for; a letter with nothing
    ///   to pay and no due day is reminded of it (the reader's own rule); a corrected pay-by day leaves it alone.
    public func applied(to fields: CorrectableFields, today: Day) -> CorrectableFields {
        var result = fields
        if let sender = text(.sender) { result.sender = sender.value }
        if let amount = amount() { result.amount = amount.value }
        if let due = day(.dueDate) { result.dueDate = due.value }
        if let appointment = appointment(), let appointmentEntry = entry(.appointment) {
            let dueUpdated = entry(.dueDate)?.updated ?? .distantPast
            result.appointment = appointmentEntry.updated >= dueUpdated ? appointment.value : nil
        } else if entry(.dueDate) != nil {
            result.appointment = nil
        }
        if result.dueDate == nil { result.appointment = nil }
        if let objectBy = day(.objectBy) {
            result.objectBy = objectBy.value
            if entry(.dueDate) == nil, result.payment != .toPay {
                let new = objectBy.value.flatMap { $0 >= today ? $0 : nil }
                if let old = fields.objectBy, result.dueDate == old {
                    result.dueDate = new
                    if new != nil {
                        result.toDo = LetterObjection.toDo
                    } else {
                        if result.toDo == LetterObjection.toDo { result.toDo = nil }
                        result.appointment = nil
                    }
                } else if result.dueDate == nil, let new {
                    result.dueDate = new
                    result.toDo = LetterObjection.toDo
                }
            }
        }
        if entry(.sender) != nil || entry(.amount) != nil, let toDo = result.toDo, toDo.lowercased().hasPrefix("pay ") {
            result.toDo = PaymentMark.toDo(sender: result.sender, amount: result.amount)
        }
        if entry(.recipient) != nil || entry(.iban) != nil || entry(.reference) != nil {
            var details = result.paymentDetails ?? PaymentDetails()
            if let recipient = text(.recipient) { details.recipient = recipient.value }
            if let iban = text(.iban) {
                details.iban = iban.value
                details.bic = nil
                details.readingsDiffer = nil
            }
            if let reference = text(.reference) { details.reference = reference.value }
            result.paymentDetails = details
        }
        return result
    }

    public func applied(to details: DocumentDetails, today: Day) -> DocumentDetails {
        guard !isEmpty else { return details }
        let fields = applied(
            to: CorrectableFields(
                sender: details.sender, amount: details.amount, dueDate: details.dueDate, objectBy: details.objectBy,
                appointment: details.appointment, toDo: details.toDo, payment: details.payment, paymentDetails: details.paymentDetails
            ),
            today: today
        )
        var details = details
        details.sender = fields.sender
        details.amount = fields.amount
        details.dueDate = fields.dueDate
        details.objectBy = fields.objectBy
        details.appointment = fields.appointment
        details.toDo = fields.toDo
        details.paymentDetails = fields.paymentDetails
        return details
    }
}
