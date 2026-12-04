import Foundation

/// What an account number is a number of. The order is the priority: the most specific kind first.
public enum AccountNumberKind: String, Codable, CaseIterable, Sendable {
    case pension, policy, member, contract, contribution, taxNumber, taxID, reference, customer

    /// The section number fields this kind may fill, the preferred one first.
    public var fields: [String] {
        switch self {
        case .pension: ["insuranceNumber"]
        case .policy: ["policyNumber"]
        case .member: ["memberNumber"]
        case .contract: ["contractNumber", "customerNumber"]
        case .contribution: ["contributionNumber"]
        case .taxNumber: ["taxNumber"]
        case .taxID: ["taxID"]
        case .reference: ["referenceNumber"]
        case .customer: ["customerNumber"]
        }
    }

    /// The kind a section number field holds.
    public init?(field: String) {
        guard let kind = Self.allCases.first(where: { $0.fields[0] == field }) else { return nil }
        self = kind
    }

    /// "New policy 40-112-993".
    public var noun: String {
        switch self {
        case .pension: "pension insurance"
        case .policy: "policy"
        case .member: "member"
        case .contract: "contract"
        case .contribution: "contribution"
        case .taxNumber: "tax"
        case .taxID: "tax ID"
        case .reference: "reference"
        case .customer: "customer"
        }
    }

    /// "policy", "customer number": how a number of this kind is named in a sentence.
    public var label: String {
        switch self {
        case .policy: "policy"
        case .taxID: "tax ID"
        default: "\(noun) number"
        }
    }

    /// What labels a number of this kind: German and English, as patterns.
    fileprivate var keywords: [String] {
        switch self {
        case .pension: ["Rentenversicherungsnummer", "RV-?\\s?Nummer", "Sozialversicherungsnummer", "Versicherungsnummer"]
        case .policy:
            [
                "Versicherungsschein-?\\s?Nr\\.?", "Versicherungsscheinnummer", "Vers\\.?-?\\s?Nr\\.?", "Versicherungsnummer",
                "Policennummer", "Police-?\\s?Nr\\.?", "Policy\\s+number",
            ]
        case .member: ["Mitgliedsnummer", "Versichertennummer", "Krankenversichertennummer", "Member\\s+number"]
        case .contract: ["Vertragsnummer", "Vertrags-?\\s?Nr\\.?", "Contract\\s+number"]
        case .contribution: ["Beitragsnummer"]
        case .taxNumber: ["Steuernummer", "Steuer-?\\s?Nr\\.?", "St\\.?-?\\s?Nr\\.?", "Tax\\s+number"]
        case .taxID:
            [
                "Steuer-?\\s?ID", "Steuerliche\\s+Identifikationsnummer", "Steuer-?Identifikationsnummer", "Identifikationsnummer",
                "Id-?\\s?Nr\\.?", "Tax\\s+ID",
            ]
        case .reference: ["Aktenzeichen", "Akten-?\\s?Zeichen", "Az\\b\\.?", "Geschaftszeichen", "Geschaeftszeichen", "Gesch\\.?-?\\s?Z\\.?"]
        case .customer: ["Kundennummer", "Kunden-?\\s?Nr\\.?", "Kd\\.?-?\\s?Nr\\.?", "Vertragskonto", "Customer\\s+number"]
        }
    }

    /// The only shape a number of this kind may have, when it has one the generic reading can't follow.
    fileprivate var shape: String? {
        switch self {
        case .pension: "\\d{2}\\s?\\d{6}\\s?[A-Z]\\s?\\d{3}"
        case .taxNumber: "\\d{2,3}[/ ]\\d{3}[/ ]\\d{4,5}|\\d{13}"
        case .taxID: "\\d{2}\\s?\\d{3}\\s?\\d{3}\\s?\\d{3}"
        default: nil
        }
    }

    /// The most specific kinds, which a shared customer number never hides.
    var isSpecific: Bool { self != .customer }
}

/// Account numbers on a letter, pure. A number is only read when the letter labels it with a keyword; the model
/// never reads one. Only the first 30 pages' text is ever given (what `TextReader` returns).
public enum AccountNumbers {
    /// A labelled number as printed and in its normalised form.
    public struct Found: Equatable, Sendable {
        public let shown: String
        public let normalised: String
        public let kind: AccountNumberKind
    }

    private static let maxGroups = 6
    private static let separators: Set<Character> = [" ", ".", "/", "-"]

    private static func expression(_ pattern: String) -> NSRegularExpression {
        // The patterns are literals in this file, so this never fails.
        try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
    }

    // Keywords are matched on text with accents stripped and ignoring case; each is a whole word.
    private static let keywords = AccountNumberKind.allCases.map { kind in
        (kind: kind, expression: expression("(?<![A-Za-z])(?:\(kind.keywords.joined(separator: "|")))"))
    }
    private static let shapes: [AccountNumberKind: NSRegularExpression] = Dictionary(
        uniqueKeysWithValues: AccountNumberKind.allCases.compactMap { kind in
            kind.shape.map { (kind, expression("^(?:\($0))(?![A-Za-z0-9])")) }
        }
    )
    private static let nrPrefix = expression("^(?:Nr|No)\\.?")
    private static let dateShapes = [expression("^\\d{1,2}[./-]\\d{1,2}[./-]\\d{2,4}$"), expression("^\\d{4}-\\d{2}-\\d{2}$")]

    /// Letters and digits only, lowercased: `40-112-993` → `40112993`, `KH 5521093` → `kh5521093`.
    public static func normalised(_ text: String) -> String {
        String(text.lowercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) })
    }

    /// 5 to 30 characters with at least 4 digits, and not shaped like a date.
    static func isValid(shown: String) -> Bool {
        let normalised = normalised(shown)
        guard (5...30).contains(normalised.count), normalised.filter(\.isNumber).count >= 4 else { return false }
        return !dateShapes.contains { $0.firstMatch(in: shown, range: NSRange(shown.startIndex..., in: shown)) != nil }
    }

    /// The labelled numbers, most specific kind first, then in reading order; a number printed twice counts once.
    public static func find(in text: String) -> [Found] {
        let lines = text.folding(options: .diacriticInsensitive, locale: nil)
            .split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        var found: [(position: Int, found: Found)] = []
        for (index, line) in lines.enumerated() {
            let whole = NSRange(line.startIndex..., in: line)
            for (kind, expression) in keywords {
                for match in expression.matches(in: String(line), range: whole) {
                    guard let range = Range(match.range, in: line) else { continue }
                    var rest = line[range.upperBound...]
                    if rest.allSatisfy({ $0.isWhitespace || $0 == ":" || $0 == "." }), index + 1 < lines.count { rest = lines[index + 1] }
                    // "Versicherungsnummer" labels a pension number too: one shaped like it is not a policy number.
                    if kind == .policy, let pension = shapes[.pension], shaped(after: rest, pension) != nil { continue }
                    let read = shapes[kind].map { shaped(after: rest, $0) } ?? token(after: rest)
                    guard let shown = read, isValid(shown: shown) else { continue }
                    found.append((index, Found(shown: shown, normalised: normalised(shown), kind: kind)))
                }
            }
        }
        var seen: Set<String> = []
        return found.enumerated()
            .sorted { ($0.element.found.kind.priority, $0.element.position, $0.offset) < ($1.element.found.kind.priority, $1.element.position, $1.offset) }
            .map(\.element.found)
            .filter { seen.insert($0.normalised).inserted }
    }

    /// The number right after a keyword when it has exactly the kind's shape; `nil` when it does not.
    private static func shaped(after rest: Substring, _ shape: NSRegularExpression) -> String? {
        var text = rest.drop { $0.isWhitespace || $0 == ":" || $0 == "." }
        if let prefix = nrPrefix.firstMatch(in: String(text), range: NSRange(text.startIndex..., in: text)), let range = Range(prefix.range, in: text) {
            text = text[range.upperBound...].drop { $0.isWhitespace || $0 == ":" || $0 == "." }
        }
        let string = String(text)
        guard let match = shape.firstMatch(in: string, range: NSRange(string.startIndex..., in: string)), let range = Range(match.range, in: string) else { return nil }
        return String(string[range])
    }

    /// The token right after a keyword: after `:`, `.`, `Nr.` and spaces. At most 6 groups of letters and digits
    /// joined by one of ` ./-`; every group holds a digit, except one leading group of at most 4 capital letters
    /// (`KH 5521093`). It ends at the first group that breaks this, at two spaces or at the line end.
    private static func token(after rest: Substring) -> String? {
        var text = rest.drop { $0.isWhitespace || $0 == ":" || $0 == "." }
        if let prefix = nrPrefix.firstMatch(in: String(text), range: NSRange(text.startIndex..., in: text)), let range = Range(prefix.range, in: text) {
            text = text[range.upperBound...].drop { $0.isWhitespace || $0 == ":" || $0 == "." }
        }
        var groups: [Substring] = []
        var index = text.startIndex
        while groups.count < maxGroups {
            let end = text[index...].firstIndex { !($0.isASCII && ($0.isLetter || $0.isNumber)) } ?? text.endIndex
            let group = text[index..<end]
            let leading = groups.isEmpty && group.count <= 4 && group.allSatisfy { $0.isASCII && $0.isUppercase }
            guard !group.isEmpty, group.contains(where: \.isNumber) || leading else { break }
            groups.append(group)
            guard end < text.endIndex, separators.contains(text[end]) else { break }
            let next = text.index(after: end)
            guard next < text.endIndex, text[next].isASCII, text[next].isLetter || text[next].isNumber else { break }
            index = next
        }
        guard let first = groups.first, let last = groups.last else { return nil }
        return String(text[first.startIndex..<last.endIndex])
    }

    /// The known numbers (normalised) found in the text however they are spaced: `40 112 993` and `40.112.993`
    /// match `40-112-993`; `140112993` and a number inside an IBAN do not.
    public static func matches(_ known: [String], in text: String) -> [String] {
        known.filter { number in
            let body = number.map { String($0) }.joined(separator: "[ ./-]?")
            let regex = expression("(?<![A-Za-z0-9])\(body)(?![A-Za-z0-9])")
            return regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
        }
    }
}

private extension AccountNumberKind {
    var priority: Int { Self.allCases.firstIndex(of: self)! }
}
