import Foundation

/// `paymentDetails` in the details: how to pay a bill, read from its text with no model. Dom only shows them; it never
/// pays. A field that doesn't read counts as not set.
public struct PaymentDetails: Codable, Equatable, Sendable {
    /// Without spaces, checksum checked.
    public var iban: String?
    public var bic: String?
    /// The labelled account holder, else the sender.
    public var recipient: String?
    /// Verwendungszweck, Kassenzeichen or Rechnungsnummer, in that order.
    public var reference: String?
    /// The letter says it is taken by direct debit: nothing to transfer. Written only when true.
    public var directDebit: Bool?
    /// The own text and Vision's reading each hold a valid IBAN, and they differ: the owner checks it against the
    /// letter. Written only when true.
    public var readingsDiffer: Bool?

    public init(
        iban: String? = nil, bic: String? = nil, recipient: String? = nil, reference: String? = nil, directDebit: Bool? = nil,
        readingsDiffer: Bool? = nil
    ) {
        self.iban = iban
        self.bic = bic
        self.recipient = recipient
        self.reference = reference
        self.directDebit = directDebit
        self.readingsDiffer = readingsDiffer
    }

    enum CodingKeys: String, CodingKey, CaseIterable {
        case iban, bic, recipient, reference, directDebit, readingsDiffer
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        iban = try? container.decodeIfPresent(String.self, forKey: .iban)
        bic = try? container.decodeIfPresent(String.self, forKey: .bic)
        recipient = try? container.decodeIfPresent(String.self, forKey: .recipient)
        reference = try? container.decodeIfPresent(String.self, forKey: .reference)
        directDebit = try? container.decodeIfPresent(Bool.self, forKey: .directDebit)
        readingsDiffer = try? container.decodeIfPresent(Bool.self, forKey: .readingsDiffer)
    }

    /// "DE89 3704 0044 0532 0130 00".
    public static func grouped(_ iban: String) -> String {
        stride(from: 0, to: iban.count, by: 4).map { start in
            let from = iban.index(iban.startIndex, offsetBy: start)
            return String(iban[from..<(iban.index(from, offsetBy: 4, limitedBy: iban.endIndex) ?? iban.endIndex)])
        }.joined(separator: " ")
    }
}

/// Payment details on a letter, pure: an IBAN only when its checksum holds, the rest only where the letter labels it.
public enum LetterPayment {
    /// `nil` when the letter has neither a valid IBAN nor says it is paid by direct debit. `sender` is the recipient
    /// when the letter labels none.
    public static func find(in text: String, sender: String?) -> PaymentDetails? {
        find(in: text, second: nil, sender: sender)
    }

    /// The own text wins; Vision's reading only fills a value the text lacks; a runner-up only gives an IBAN when
    /// neither reading has a valid one. Direct debit is read from the own text only.
    public static func find(in text: String, second: SecondReading?, sender: String?) -> PaymentDetails? {
        let lines = lines(of: text)
        let vision = Self.lines(of: second?.vision ?? "")
        let directDebit = isDirectDebit(text)
        let textIBAN = ibans(in: lines).first
        // A misread label on the owner's own account line ("lhre IBAN") must not make it the account to pay.
        let own = Set(lines.filter { matches(ownAccount, $0) }.flatMap(ibans(on:)))
        let visionIBANs = ibans(in: vision).filter { !own.contains($0) }
        let iban = textIBAN ?? visionIBANs.first ?? ibans(in: second?.runnerUps ?? []).first { !own.contains($0) }
        guard iban != nil || directDebit else { return nil }
        let readingsDiffer = textIBAN.map { !visionIBANs.isEmpty && !visionIBANs.contains($0) } ?? false
        return PaymentDetails(
            iban: iban,
            bic: iban == nil ? nil : bic(in: lines) ?? bic(in: vision),
            recipient: (labelled(recipientLabels, in: lines, read: freeText) ?? labelled(recipientLabels, in: vision, read: freeText) ?? sender)
                .map { String($0.prefix(GiroCode.maxName)) },
            reference: reference(in: lines) ?? reference(in: vision),
            directDebit: directDebit ? true : nil,
            readingsDiffer: readingsDiffer ? true : nil
        )
    }

    /// The valid IBANs the own text and Vision's reading print, never on the owner's own account line and never from
    /// the runner-ups: what an online AI's IBAN is checked against.
    public static func printedIBANs(in text: String, second: SecondReading?) -> (text: [String], vision: [String]) {
        let lines = lines(of: text)
        let own = Set(lines.filter { matches(ownAccount, $0) }.flatMap(ibans(on:)))
        return (ibans(in: lines), ibans(in: Self.lines(of: second?.vision ?? "")).filter { !own.contains($0) })
    }

    /// Eight or eleven characters: bank, country, place, and an optional branch.
    public static func isBIC(_ value: String) -> Bool {
        matches(bicShape, value)
    }

    private static let bicShape = expression("^[A-Z]{6}[A-Z0-9]{2}(?:[A-Z0-9]{3})?$", caseSensitive: true)

    private static func lines(of text: String) -> [String] {
        text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
    }

    // MARK: IBAN

    /// Lengths of the SEPA countries' IBANs; another country's IBAN is read at its longest valid length.
    static let ibanLengths: [String: Int] = [
        "AD": 24, "AT": 20, "BE": 16, "BG": 22, "CH": 21, "CY": 28, "CZ": 24, "DE": 22, "DK": 18, "EE": 20, "ES": 24, "FI": 18,
        "FR": 27, "GB": 22, "GI": 23, "GR": 27, "HR": 21, "HU": 28, "IE": 22, "IS": 26, "IT": 27, "LI": 21, "LT": 20, "LU": 20,
        "LV": 21, "MC": 27, "MT": 31, "NL": 18, "NO": 15, "PL": 28, "PT": 25, "RO": 24, "SE": 24, "SI": 19, "SK": 24, "SM": 27,
        "VA": 22,
    ]

    private static let ibanCandidate = expression("(?<![A-Za-z0-9])[A-Z]{2}[0-9]{2}(?: ?[A-Z0-9]){11,30}", caseSensitive: true)
    /// The owner's own account, printed on a direct debit or a refund, is not where to pay.
    private static let ownAccount = expression("\\b(Ihre?|Ihrem|your)\\s+(IBAN|Konto|Bankverbindung|account)")

    /// The IBANs with a valid checksum, in reading order, printed with or without spaces, on lines that aren't the
    /// owner's account.
    static func ibans(in lines: [String]) -> [String] {
        lines.filter { !matches(ownAccount, $0) }.flatMap(ibans(on:))
    }

    private static func ibans(on line: String) -> [String] {
        ibanCandidate.matches(in: line, range: NSRange(line.startIndex..., in: line)).compactMap { match -> String? in
            guard let range = Range(match.range, in: line) else { return nil }
            let compact = line[range].filter { $0 != " " }
            if let length = ibanLengths[String(compact.prefix(2))] {
                let iban = String(compact.prefix(length))
                return iban.count == length && isValidIBAN(iban) ? iban : nil
            }
            return stride(from: compact.count, through: 15, by: -1).lazy.map { String(compact.prefix($0)) }.first(where: isValidIBAN)
        }
    }

    /// ISO 13616: the first four characters moved to the end, letters as 10–35, the number mod 97 is 1.
    public static func isValidIBAN(_ iban: String) -> Bool {
        guard (15...34).contains(iban.count), iban.allSatisfy({ $0.isASCII && ($0.isUppercase || $0.isNumber) }),
              iban.prefix(2).allSatisfy(\.isLetter), iban.dropFirst(2).prefix(2).allSatisfy(\.isNumber) else { return false }
        var remainder = 0
        for character in iban.dropFirst(4) + iban.prefix(4) {
            let value = character.isNumber ? Int(String(character))! : Int(character.asciiValue! - 55)
            remainder = (remainder * (value < 10 ? 10 : 100) + value) % 97
        }
        return remainder == 1
    }

    // MARK: BIC

    private static let bicLabel = expression("(?<![A-Za-z])(?i:BIC|SWIFT(?:-?\\s?(?:BIC|Code))?)\\s*:?\\s*([A-Z]{6}[A-Z0-9]{2}(?:[A-Z0-9]{3})?)(?![A-Za-z0-9])", caseSensitive: true)

    static func bic(in lines: [String]) -> String? {
        for line in lines {
            if let match = bicLabel.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
               let range = Range(match.range(at: 1), in: line) {
                return String(line[range])
            }
        }
        return nil
    }

    // MARK: Labelled values

    private static let recipientLabels = "Zahlungsempf(?:ä|ae|a)nger|Empf(?:ä|ae|a)nger|Kontoinhaber(?:in)?|Beg(?:ü|ue|u)nstigter|Account\\s+holder|Beneficiary|Payee"
    private static let purposeLabels = "Verwendungszweck|Zahlungsreferenz|Payment\\s+reference"
    private static let referenceNumberLabels: [String] = [
        "Kassenzeichen",
        "Rechnungsnummer|Rechnungs-?\\s?Nr\\.?|Invoice\\s+(?:number|no\\.?)",
    ]
    /// A number: groups of letters and digits joined by one of ` ./-`, every group after a space holding a digit.
    private static let numberToken = expression("^[A-Za-z0-9]+(?:[./-][A-Za-z0-9]+)*(?: [0-9][A-Za-z0-9]*(?:[./-][A-Za-z0-9]+)*)*")

    /// Verwendungszweck as printed, else a Kassenzeichen, else a Rechnungsnummer. A Mandatsreferenz is never one.
    static func reference(in lines: [String]) -> String? {
        if let purpose = labelled(purposeLabels, in: lines, read: freeText) { return String(purpose.prefix(GiroCode.maxReference)) }
        for labels in referenceNumberLabels {
            if let number = labelled(labels, in: lines, colon: false, read: number) { return number }
        }
        return nil
    }

    /// The value after the first label on a line: the rest of the line, or the next line when the label ends it.
    /// Free text needs a colon after the label, so a word in a sentence is never read as one.
    private static func labelled(_ labels: String, in lines: [String], colon: Bool = true, read: (String) -> String?) -> String? {
        let label = expression("(?<![\\p{L}])(?:\(labels))\(colon ? "\\s*:" : "\\s*:?")")
        for (index, line) in lines.enumerated() {
            guard let match = label.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
                  let range = Range(match.range, in: line) else { continue }
            var rest = String(line[range.upperBound...]).trimmingCharacters(in: .whitespaces)
            if rest.isEmpty, index + 1 < lines.count { rest = lines[index + 1].trimmingCharacters(in: .whitespaces) }
            if let value = read(rest) { return value }
        }
        return nil
    }

    private static func freeText(_ text: String) -> String? {
        let cleaned = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return cleaned.isEmpty ? nil : cleaned
    }

    private static func number(_ text: String) -> String? {
        let text = text.hasPrefix("Nr.") ? text.dropFirst(3).trimmingCharacters(in: .whitespaces) : text
        guard let match = numberToken.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range, in: text) else { return nil }
        let token = String(text[range])
        return token.contains(where: \.isNumber) ? String(token.prefix(GiroCode.maxReference)) : nil
    }

    // MARK: Direct debit

    /// Only a letter that says the amount is or was taken: an offer to pay by direct debit still gets the transfer details.
    private static let directDebit = expression([
        "\\b(wird|werden|wurde|wurden)\\b.{0,80}\\b(abgebucht|eingezogen)\\b",
        // The separable verb ends its clause: "ein Mandat" is not "ziehen wir … ein."
        "\\b(buchen\\s+wir|wir\\s+buchen)\\b.{0,80}\\bab\\s*([.,;]|$)",
        "\\b(ziehen\\s+wir|wir\\s+ziehen)\\b.{0,80}\\bein\\s*([.,;]|$)",
        "\\b(Abbuchung|Lastschrift|Einzug)\\s+(am|zum|erfolgt)\\b",
        "\\b(will\\s+be|has\\s+been|was)\\s+(debited|collected)\\b",
    ].joined(separator: "|"))

    /// "wird … abgebucht", "buchen wir … ab", "ziehen wir … ein", "Abbuchung am", "Lastschrift am", "will be debited".
    /// A clause with "wenn", "falls", "können" or "if" only offers it.
    static func isDirectDebit(_ text: String) -> Bool {
        text.split(whereSeparator: \.isNewline).contains { line in
            let line = String(line)
            return directDebit.matches(in: line, range: NSRange(line.startIndex..., in: line)).contains { match in
                guard let range = Range(match.range, in: line) else { return false }
                return !matches(offer, String(line[range.lowerBound...]))
            }
        }
    }

    private static let offer = expression("\\b(wenn|falls|sofern|k(ö|oe|o)nnen|m(ö|oe|o)chten|if|can)\\b")

    private static func matches(_ expression: NSRegularExpression, _ text: String) -> Bool {
        expression.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    /// Labels ignore case; an IBAN or a BIC is printed in capitals.
    private static func expression(_ pattern: String, caseSensitive: Bool = false) -> NSRegularExpression {
        // The patterns are literals in this file, so this never fails.
        try! NSRegularExpression(pattern: pattern, options: caseSensitive ? [] : [.caseInsensitive])
    }
}

/// The GiroCode (EPC069-12, version 002) a banking app scans to fill in a SEPA transfer, as text for a QR code with
/// error correction M. Dom only shows it; the owner checks and sends the transfer in the banking app.
public enum GiroCode {
    public static let maxName = 70
    public static let maxReference = 140
    static let maxAmount: Int64 = 99_999_999_999

    /// `nil` without an IBAN or a recipient, or for an amount that isn't in euros.
    public static func payload(_ details: PaymentDetails, amount: Amount?) -> String? {
        guard let iban = details.iban, let name = details.recipient.map(oneLine), !name.isEmpty else { return nil }
        if let amount, amount.currency != "EUR" { return nil }
        let euros = amount.flatMap { (1...maxAmount).contains($0.minor) ? String(format: "EUR%lld.%02lld", $0.minor / 100, $0.minor % 100) : nil }
        let fields = [
            "BCD", "002", "1", "SCT",
            details.bic ?? "",
            String(name.prefix(maxName)),
            iban,
            euros ?? "",
            "",
            "",
            String(oneLine(details.reference ?? "").prefix(maxReference)),
        ]
        var payload = fields.joined(separator: "\n")
        while payload.hasSuffix("\n") { payload.removeLast() }
        return payload
    }

    private static func oneLine(_ text: String) -> String {
        text.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
    }
}
