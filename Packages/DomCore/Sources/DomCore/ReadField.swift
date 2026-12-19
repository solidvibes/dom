import Foundation

/// A field of a letter the owner can correct under the scan ("What Dom read").
public enum ReadField: String, CaseIterable, Identifiable, Sendable {
    case sender, amount, payBy, payTo, iban, reference, objectBy, appointment

    public var id: String { rawValue }

    /// The name its correction is kept under.
    public var correction: Corrections.Name {
        switch self {
        case .sender: .sender
        case .amount: .amount
        case .payBy: .dueDate
        case .payTo: .recipient
        case .iban: .iban
        case .reference: .reference
        case .objectBy: .objectBy
        case .appointment: .appointment
        }
    }

    /// Whether Dom found a value.
    public func isFound(in details: DocumentDetails) -> Bool {
        switch self {
        case .sender: details.sender != nil
        case .amount: details.amount != nil
        case .payBy: details.dueDate != nil
        case .payTo: details.paymentDetails?.recipient != nil
        case .iban: details.paymentDetails?.iban != nil
        case .reference: details.paymentDetails?.reference != nil
        case .objectBy: details.objectBy != nil
        case .appointment: details.appointment != nil && details.dueDate != nil
        }
    }

    /// The rows a letter shows, in order. From, Amount and Pay by always; the payment rows once the letter is To pay;
    /// Object by once an online AI read the letter (a local read never finds one); Appointment once there is a day for
    /// it. A field with a value or a correction always shows.
    public static func shown(for details: DocumentDetails, corrections: Corrections, readOnline: Bool) -> [ReadField] {
        allCases.filter { field in
            if field.isFound(in: details) || corrections.entry(field.correction) != nil { return true }
            return switch field {
            case .payTo, .iban, .reference: details.payment == .toPay
            case .objectBy: readOnline
            case .appointment: details.dueDate != nil
            case .sender, .amount, .payBy: true
            }
        }
    }
}
