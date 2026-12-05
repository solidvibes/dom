import Foundation

/// A personal detail the cleaner hides, and the word its placeholder carries.
public enum DetailKind: String, CaseIterable, Codable, Sendable {
    case name, address, iban, bic, taxID, taxNumber, number, phone, email, birthDate

    /// "TAX ID" in "[TAX ID 1]".
    public var word: String {
        switch self {
        case .name: "NAME"
        case .address: "ADDRESS"
        case .iban: "IBAN"
        case .bic: "BIC"
        case .taxID: "TAX ID"
        case .taxNumber: "TAX NUMBER"
        case .number: "NUMBER"
        case .phone: "PHONE"
        case .email: "EMAIL"
        case .birthDate: "BIRTH DATE"
        }
    }

    func counted(_ count: Int) -> String {
        let one: String
        let many: String
        switch self {
        case .name: (one, many) = ("name", "names")
        case .address: (one, many) = ("address", "addresses")
        case .iban: (one, many) = ("IBAN", "IBANs")
        case .bic: (one, many) = ("BIC", "BICs")
        case .taxID: (one, many) = ("tax ID", "tax IDs")
        case .taxNumber: (one, many) = ("tax number", "tax numbers")
        case .number: (one, many) = ("number", "numbers")
        case .phone: (one, many) = ("phone number", "phone numbers")
        case .email: (one, many) = ("email", "emails")
        case .birthDate: (one, many) = ("birth date", "birth dates")
        }
        return "\(count) \(count == 1 ? one : many)"
    }
}

/// What the cleaner knows about the owner. `names` and `addresses` are always hidden; `keep` (the letter's sender) is
/// never hidden by the name heuristics.
public struct KnownDetails: Codable, Equatable, Sendable {
    public var names: [String]
    public var addresses: [String]
    public var keep: [String]

    public init(names: [String] = [], addresses: [String] = [], keep: [String] = []) {
        self.names = names
        self.addresses = addresses
        self.keep = keep
    }
}

/// One hidden detail: `original` as printed in the letter, `placeholder` as written in the cleaned text.
public struct Swap: Codable, Equatable, Sendable {
    public var kind: DetailKind
    public var placeholder: String
    public var original: String

    public init(kind: DetailKind, placeholder: String, original: String) {
        self.kind = kind
        self.placeholder = placeholder
        self.original = original
    }
}

/// A letter's text with its personal details replaced by placeholders like `[IBAN 1]`. Only `text` ever leaves the
/// device; `swaps` stay to put the details back into the answer.
public struct CleanedLetter: Equatable, Sendable {
    public let text: String
    public let swaps: [Swap]

    public init(text: String, swaps: [Swap]) {
        self.text = text
        self.swaps = swaps
    }

    private static let placeholder = try! NSRegularExpression(pattern: "\\[([A-Z ]+) (\\d+)\\]")

    /// Puts the originals back in one pass: a placeholder this letter doesn't know stays as written, and an original
    /// that itself looks like a placeholder is never replaced again.
    public func restore(_ answer: String) -> String {
        let originals = Dictionary(swaps.map { ($0.placeholder, $0.original) }, uniquingKeysWith: { first, _ in first })
        var output = ""
        var position = answer.startIndex
        for match in Self.placeholder.matches(in: answer, range: NSRange(answer.startIndex..., in: answer)) {
            guard let range = Range(match.range, in: answer), let original = originals[String(answer[range])] else { continue }
            output += answer[position..<range.lowerBound]
            output += original
            position = range.upperBound
        }
        output += answer[position...]
        return output
    }

    /// The kinds hidden, with counts: "2 names, 1 address, 1 IBAN". Empty when nothing was hidden.
    public var summary: String {
        DetailKind.allCases.compactMap { kind in
            let count = swaps.count(where: { $0.kind == kind })
            return count == 0 ? nil : kind.counted(count)
        }.joined(separator: ", ")
    }
}

/// Takes the personal details out of a letter's saved text with fixed rules, no model. A false hide costs a bit of
/// clarity; a false keep leaks, so the rules lean towards hiding.
public enum LetterCleaner {
    public static func clean(_ text: String, known: KnownDetails) -> CleanedLetter {
        var ranges = Ranges(text)
        let keep = known.keep.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { $0.count >= 3 }
        emails(text, &ranges)
        ibans(text, &ranges)
        bics(text, &ranges)
        birthDates(text, &ranges)
        labelledNumbers(text, &ranges)
        shapes(text, &ranges)
        phones(text, &ranges)
        knownDetails(text, known, &ranges)
        namesByContext(text, keep: keep, &ranges)
        addresses(text, keep: keep, &ranges)
        catchAll(text, &ranges)
        repeats(text, &ranges)
        return ranges.cleaned()
    }

    // MARK: 1. Email

    private static let email = expression("(?<![\\p{L}\\p{N}._%+-])[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(?:\\.[A-Za-z0-9-]+)*\\.[A-Za-z]{2,}(?![\\p{L}\\p{N}])")

    private static func emails(_ text: String, _ ranges: inout Ranges) {
        for match in matches(email, text) { ranges.add(match.range, .email) }
    }

    // MARK: 2. IBAN

    /// Groups split by up to two spaces, a tab or a hyphen, as OCR and some letters print them ("DE89  3704", "DE 89-3704").
    private static let ibanCandidate = expression("(?<![A-Za-z0-9])[A-Z]{2} ?[0-9]{2}(?:[ \\t-]{0,2}[A-Z0-9]){11,30}(?![a-z0-9])", caseSensitive: true)
    private static let ibanSeparators: Set<UInt16> = [0x20, 0x09, 0x2D]

    /// Whether or not the checksum holds: an OCR slip must not leak it. A known country's IBAN ends at its length, so
    /// a capitalised word after it stays; a longer run with no separator at that length (a Zählpunkt) is not an IBAN.
    private static func ibans(_ text: String, _ ranges: inout Ranges) {
        let string = text as NSString
        for match in matches(ibanCandidate, text) {
            let candidate = string.substring(with: match.range)
            guard let length = LetterPayment.ibanLengths[String(candidate.prefix(2))] else {
                ranges.add(match.range, .iban)
                continue
            }
            var seen = 0
            var end = 0
            for (offset, unit) in candidate.utf16.enumerated() where !ibanSeparators.contains(unit) {
                seen += 1
                end = offset + 1
                if seen == length { break }
            }
            if seen == length, end < match.range.length, !ibanSeparators.contains(string.character(at: match.range.location + end)) { continue }
            ranges.add(seen == length ? NSRange(location: match.range.location, length: end) : match.range, .iban)
        }
    }

    // MARK: 3. BIC

    private static let bic = expression("(?<![A-Za-z])(?i:BIC|SWIFT(?:-?[ \\t]?(?:BIC|Code))?)[ \\t]*:?[ \\t]*([A-Z]{6}[A-Z0-9]{2}(?:[A-Z0-9]{3})?)(?![A-Za-z0-9])", caseSensitive: true)

    private static func bics(_ text: String, _ ranges: inout Ranges) {
        for match in matches(bic, text) { ranges.add(match.range(at: 1), .bic) }
    }

    // MARK: 4. Birth date

    private static let months = "Jan|Feb|Mär|Maer|Mar|Apr|Mai|May|Jun|Jul|Aug|Sep|Okt|Oct|Nov|Dez|Dec"
    private static let date = [
        "\\d{1,2}\\.[ ]?\\d{1,2}\\.[ ]?(?:\\d{4}|\\d{2})",
        "\\d{4}-\\d{2}-\\d{2}",
        "\\d{1,2}/\\d{1,2}/(?:\\d{4}|\\d{2})",
        "\\d{1,2}\\.?[ ](?:\(months))\\p{L}*\\.?[ ]\\d{4}",
        "(?:\(months))\\p{L}*\\.?[ ]\\d{1,2},?[ ]\\d{4}",
    ].joined(separator: "|")
    private static let birthLabels = [
        "Geburtsdatum", "Geb\\.?[- ]?Datum", "geboren[ \\t]+am", "geboren", "geb\\.[ \\t]*am", "geb\\.", "Geburtstag",
        "Date[ \\t]+of[ \\t]+birth", "DOB", "born[ \\t]+on", "born",
    ].joined(separator: "|")
    private static let birthDate = expression("(?:(?<![\\p{L}])(?:\(birthLabels))[ \\t]*:?[ \\t]*|\\*[ \\t]?)((?:\(date)))(?![\\p{N}])")

    private static func birthDates(_ text: String, _ ranges: inout Ranges) {
        for match in matches(birthDate, text) { ranges.add(match.range(at: 1), .birthDate) }
    }

    // MARK: 5. Labelled numbers

    private static let taxIDLabels = ["Steuer-ID", "Steuer-Identifikationsnummer", "IdNr.", "Identifikationsnummer", "Tax ID"]
    private static let taxNumberLabels = ["Steuernummer", "Steuernr.", "St.-Nr.", "Tax number"]
    private static let numberLabels = [
        "Kundennummer", "Kd.-Nr.", "Kunden-Nr.", "Vertragsnummer", "Vertragsnr.", "Vertragskonto", "Versicherungsnummer",
        "Versicherungsnr.", "Versicherungs-Nr.", "Vers.-Nr.", "Versicherungsschein-Nr.", "Versicherungsscheinnummer", "Policennummer",
        "Mitgliedsnummer", "Mitgliedsnr.", "Mitglieds-Nr.", "Personalnummer", "Personal-Nr.", "Kassenzeichen", "Buchungszeichen", "Patientennummer", "Fallnummer", "Kartennummer", "Versichertennummer", "Rentenversicherungsnummer", "Sozialversicherungsnummer",
        "Beitragsnummer", "Aktenzeichen", "Az.", "Geschäftszeichen", "Gesch.-Z.", "Unser Zeichen", "Ihr Zeichen",
        "Rechnungsnummer", "Rechnungsnr.", "Rechnungs-Nr.", "Kontonummer", "Konto-Nr.", "BLZ", "Mandatsreferenz",
        "Zählernummer", "Zählpunkt", "Personalausweis", "Ausweisnummer", "Reisepass", "Pass-Nr.", "Kfz-Kennzeichen",
        "Kennzeichen", "amtl. Kennzeichen", "Customer number", "Account number", "Invoice number", "Policy number", "Reference",
    ]
    private static let labelKinds: [(NSRegularExpression, DetailKind)] = [
        (labelExpression(taxIDLabels), .taxID), (labelExpression(taxNumberLabels), .taxNumber), (labelExpression(numberLabels), .number),
    ]
    private static let anyLabel = labelExpression(taxIDLabels + taxNumberLabels + numberLabels)

    /// After a label, the rest of the value with no validity check: up to two spaces in a row, a tab, ", ", "; ", the next
    /// label or the line end, without the words after it that hold no digit; the next line when the label ends its line.
    /// Only a value holding a digit, so a label in a sentence ("Ihre Kundennummer finden Sie oben") hides nothing.
    private static func labelledNumbers(_ text: String, _ ranges: inout Ranges) {
        let string = text as NSString
        for (label, kind) in labelKinds {
            for match in matches(label, text) {
                var start = match.range.location + match.range.length
                var line = string.lineRange(for: NSRange(location: start, length: 0))
                start = skip(string, from: start, upTo: line.upperBound, over: " \t:.#")
                var value = valueRange(string, from: start, line: line)
                if value.length == 0, line.upperBound < string.length {
                    line = string.lineRange(for: NSRange(location: line.upperBound, length: 0))
                    value = valueRange(string, from: skip(string, from: line.location, upTo: line.upperBound, over: " \t"), line: line)
                }
                guard string.substring(with: value).contains(where: \.isNumber) else { continue }
                ranges.add(value, kind)
            }
        }
    }

    private static func valueRange(_ string: NSString, from start: Int, line: NSRange) -> NSRange {
        var end = line.upperBound
        while end > start, let scalar = UnicodeScalar(string.character(at: end - 1)), CharacterSet.newlines.contains(scalar) { end -= 1 }
        let rest = NSRange(location: start, length: end - start)
        let gap = string.range(of: "  ", range: rest)
        if gap.location != NSNotFound { end = gap.location }
        for stop in ["\t", ", ", "; "] {
            let found = string.range(of: stop, range: NSRange(location: start, length: end - start))
            if found.location != NSNotFound { end = found.location }
        }
        if let next = anyLabel.firstMatch(in: string as String, range: NSRange(location: start, length: end - start)) {
            end = next.range.location
        }
        // Words after the number that hold no digit ("2 C 123/24 an") are the sentence, not the value.
        while end > start {
            while end > start, ".,;:) ".utf16.contains(string.character(at: end - 1)) { end -= 1 }
            let space = string.range(of: " ", options: .backwards, range: NSRange(location: start, length: end - start))
            guard space.location != NSNotFound else { break }
            let lastWord = string.substring(with: NSRange(location: space.upperBound, length: end - space.upperBound))
            if lastWord.contains(where: \.isNumber) { break }
            end = space.location
        }
        return NSRange(location: start, length: end - start)
    }

    private static func skip(_ string: NSString, from start: Int, upTo end: Int, over characters: String) -> Int {
        var position = start
        let set = Set(characters.utf16)
        while position < end, set.contains(string.character(at: position)) { position += 1 }
        return position
    }

    /// "Kd.-Nr." also reads "Kd-Nr", "Kd. Nr." and "KdNr"; "ä" also reads "ae" and "a".
    private static func labelExpression(_ labels: [String]) -> NSRegularExpression {
        let alternatives = labels.sorted { $0.count > $1.count }.map { label in
            label.map { character -> String in
                switch character {
                case ".", "-", " ": "[-. \\t]{0,2}"
                case "ä": "(?:ä|ae|a)"
                case "ö": "(?:ö|oe|o)"
                case "ü": "(?:ü|ue|u)"
                default: NSRegularExpression.escapedPattern(for: String(character))
                }
            }.joined()
        }
        return expression("(?<![\\p{L}\\p{N}])(?:\(alternatives.joined(separator: "|")))(?![\\p{L}])")
    }

    // MARK: 6. Shapes without a label

    private static let shapeExpressions = [
        // Car plate: M-AB 1234, M AB 1234E.
        "[A-ZÄÖÜ]{1,3}[- ][A-Z]{1,2} ?\\d{1,4}[EH]?",
        // Health insurance number (KVNR): A123456789.
        "[A-Z]\\d{9}",
        // Pension insurance number (RVNR): 12 150385 M 123.
        "\\d{2} ?\\d{6} ?[A-Z] ?\\d{3}",
        // Court case number: 123 Js 4567/24, 2 C 123/24.
        "\\d{1,4} (?:Js|Ds|C|O|F|K|M|IN) \\d+/\\d{2}",
    ].map { expression("(?<![\\p{L}\\p{N}])(?:\($0))(?![\\p{L}\\p{N}])", caseSensitive: true) }

    private static func shapes(_ text: String, _ ranges: inout Ranges) {
        for shape in shapeExpressions {
            for match in matches(shape, text) { ranges.add(match.range, .number) }
        }
    }

    // MARK: 7. Phone

    private static let labelledPhone = expression("(?<![\\p{L}])(?:Tel(?:efon)?(?:nummer|[.-]*Nr\\.?)?|Fax|Mobil(?:nummer)?|Handy|Phone)\\.?[ \\t]*:?[ \\t]*(\\+?\\(?\\d(?: ?[\\d()/-])*\\d)")
    private static let phoneShape = expression("(?<![\\p{L}\\p{N}+])(?:\\+\\d{1,3}|00\\d{2,3}|0\\d)(?: ?[\\d()-])*\\d(?![\\p{L}\\p{N}])", caseSensitive: true)

    private static func phones(_ text: String, _ ranges: inout Ranges) {
        let string = text as NSString
        for match in matches(labelledPhone, text) where digits(in: string.substring(with: match.range(at: 1))) >= 5 {
            ranges.add(match.range(at: 1), .phone)
        }
        for match in matches(phoneShape, text) where digits(in: string.substring(with: match.range)) >= 7 {
            ranges.add(match.range, .phone)
        }
    }

    // MARK: 8. Known names and addresses

    private static let particles: Set<String> = ["von", "van", "de", "zu", "der", "den", "vom", "zum"]

    private static func knownDetails(_ text: String, _ known: KnownDetails, _ ranges: inout Ranges) {
        // Addresses first: a known address holding the owner's surname ("10 Example Street") stays one address.
        let addresses = Set(known.addresses.flatMap(addressParts)).sorted { $0.count > $1.count }
        if !addresses.isEmpty {
            let pattern = expression("(?<![\\p{L}\\p{N}])(?:\(addresses.map(spelled).joined(separator: "|")))(?![\\p{L}\\p{N}])")
            for match in matches(pattern, text) { ranges.add(match.range, .address) }
        }
        let names = Set(known.names.flatMap(nameParts)).sorted { $0.count > $1.count }
        if !names.isEmpty {
            let pattern = expression("(?<![\\p{L}\\p{N}])(?:\(names.map(spelled).joined(separator: "|")))(?![\\p{L}\\p{N}])")
            for match in matches(pattern, text) { ranges.add(match.range, .name) }
        }
    }

    /// The whole name, each part of 3+ letters with its particles ("von Example" and "Example"), and each half of a
    /// hyphenated part.
    static func nameParts(_ name: String) -> [String] {
        let words = name.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return [] }
        var parts = [words.joined(separator: " ")]
        var pending: [String] = []
        for word in words {
            if particles.contains(word.lowercased()) {
                pending.append(word)
                continue
            }
            parts.append((pending + [word]).joined(separator: " "))
            parts.append(word)
            parts += word.split(separator: "-").map(String.init)
            pending = []
        }
        return parts.filter { $0.count(where: \.isLetter) >= 3 }
    }

    /// The whole address and each of its lines or comma-separated parts that holds a digit.
    private static func addressParts(_ address: String) -> [String] {
        let whole = address.split(whereSeparator: { $0.isWhitespace || $0 == "," }).joined(separator: " ")
        guard !whole.isEmpty else { return [] }
        let parts = address.split(whereSeparator: { $0.isNewline || $0 == "," })
            .map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
            .filter { $0.contains(where: \.isNumber) }
        return [whole] + parts
    }

    /// A pattern for a known value: any white space or comma between words, "ä"/"ae", "ö"/"oe", "ü"/"ue", "ß"/"ss" and
    /// "straße"/"str." both ways.
    private static func spelled(_ value: String) -> String {
        var pattern = ""
        let characters = Array(value.lowercased())
        var index = 0
        while index < characters.count {
            let character = characters[index]
            let pair = index + 1 < characters.count ? String(characters[index...index + 1]) : ""
            let rest = String(characters[index...])
            if rest.hasPrefix("straße") || rest.hasPrefix("strasse") {
                pattern += "(?:straße|strasse|str\\.)"
                index += rest.hasPrefix("straße") ? 6 : 7
                continue
            }
            if rest.hasPrefix("str.") {
                pattern += "(?:straße|strasse|str\\.)"
                index += 4
                continue
            }
            switch pair {
            case "ae", "oe", "ue":
                let umlaut = ["ae": "ä", "oe": "ö", "ue": "ü"][pair]!
                pattern += "(?:\(pair)|\(umlaut))"
                index += 2
                continue
            case "ss":
                pattern += "(?:ss|ß)"
                index += 2
                continue
            default: break
            }
            switch character {
            case "ä": pattern += "(?:ä|ae)"
            case "ö": pattern += "(?:ö|oe)"
            case "ü": pattern += "(?:ü|ue)"
            case "ß": pattern += "(?:ß|ss)"
            case ",": pattern += ",?"
            case _ where character.isWhitespace: pattern += "[,\\s]+"
            default: pattern += NSRegularExpression.escapedPattern(for: String(character))
            }
            index += 1
        }
        return pattern
    }

    // MARK: 9. Names by salutation or field

    private static let word = "\\p{Lu}[\\p{Ll}\\p{Lu}'’]*(?:-\\p{Lu}[\\p{Ll}\\p{Lu}'’]*)*"
    private static let particle = "(?:von|van|de|zu|der|den|vom|zum)"
    private static let title = "(?:(?:Dr|Prof)\\.[ \\t]*)*"
    private static let salutations = [
        "Sehr[ \\t]+geehrter?[ \\t]+(?:Frau|Herr)", "Frau", "Herrn?", "Guten[ \\t]+Tag", "Hallo", "Lieber?", "Hi", "Hello",
        "Dear(?:[ \\t]+(?:Mr|Mrs|Ms|Miss|Dr)\\.?)?", "Mrs?\\.", "Ms\\.", "z\\.[ \\t]?Hd\\.?", "Dr\\.",
    ].joined(separator: "|")
    private static let fields = [
        "Name", "Vorname", "Nachname", "Versicherungsnehmer(?:in)?", "Versicherte[ \\t]+Person", "Kontoinhaber(?:in)?", "Patient(?:in)?",
        "Antragsteller(?:in)?", "Kind", "Account[ \\t]+holder",
    ].joined(separator: "|")
    private static let bySalutation = expression(
        "(?<![\\p{L}])(?:\(salutations))(?![\\p{L}])(?:[ \\t]+|[ \\t]*\\n[ \\t]*)\(title)((?:\(particle)[ \\t]+){0,2}\(word)(?:[ \\t]+(?:\(particle)[ \\t]+){0,2}\(word)){0,2})",
        caseSensitive: true
    )
    private static let byField = expression(
        "(?<![\\p{L}])(?:\(fields))[ \\t]*:[ \\t]*\(title)((?:\(particle)[ \\t]+){0,2}\(word)(?:(?:[ \\t]+|,[ \\t]*)(?:\(particle)[ \\t]+){0,2}\(word)){0,2})",
        caseSensitive: true
    )
    /// Words that follow a salutation without being a name: "Liebe Kundin", "Sehr geehrte Damen", "Liebe Grüße".
    private static let notNames: Set<String> = [
        "Sie", "Ihr", "Ihre", "Ihnen", "Wir", "Ich", "Und", "Kunde", "Kundin", "Kunden", "Damen", "Herren", "Grüße", "Grüßen",
        "Gruß", "Mitglied", "Mitglieder", "Versicherte", "Versicherter", "Team", "Kollegin", "Kollege", "Kollegen", "Eltern",
        "Customer", "Customers", "Sir", "Madam", "Member", "Team", "All", "Friends", "Patient", "Patientin",
    ]

    private static func namesByContext(_ text: String, keep: [String], _ ranges: inout Ranges) {
        let string = text as NSString
        for expression in [bySalutation, byField] {
            for match in matches(expression, text) {
                guard let name = trimmedName(string, match.range(at: 1)) else { continue }
                let value = string.substring(with: name)
                if keep.contains(where: { $0.localizedCaseInsensitiveContains(value) || value.localizedCaseInsensitiveContains($0) }) { continue }
                ranges.add(name, .name)
            }
        }
    }

    /// Without the words after the name that aren't names; `nil` when the first word isn't one.
    private static func trimmedName(_ string: NSString, _ range: NSRange) -> NSRange? {
        let value = string.substring(with: range)
        var words: [Substring] = []
        for part in value.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "," }) {
            if notNames.contains(String(part)) { break }
            words.append(part)
        }
        guard let last = words.last(where: { !particles.contains($0.lowercased()) }) else { return nil }
        let end = value.distance(from: value.startIndex, to: last.endIndex)
        let length = (String(value.prefix(end)) as NSString).length
        return NSRange(location: range.location, length: length)
    }

    // MARK: 10. Addresses by shape

    private static let streetSuffix = "(?i:straße|strasse|str\\.|weg|platz|allee|gasse|ring|damm|ufer|chaussee|steig|pfad|hof|berg)"
    private static let street = expression(
        "(?<![\\p{L}\\p{N}])\\p{Lu}[\\p{L}-]*\(streetSuffix)(?:[ \\t]+|(?<=\\.))\\d{1,4}(?:[ \\t]?[a-zA-Z](?![\\p{L}]))?(?:[ \\t]?-[ \\t]?\\d{1,4}[a-z]?)?(?![\\p{N}])",
        caseSensitive: true
    )
    private static let streetWord = expression(
        "(?<![\\p{L}\\p{N}])\\p{Lu}[\\p{L}-]*[ \\t]+(?:Straße|Strasse|Str\\.|Weg|Platz|Allee|Gasse|Ring|Damm|Ufer|Chaussee)[ \\t]+\\d{1,4}(?:[ \\t]?[a-zA-Z](?![\\p{L}]))?(?:[ \\t]?-[ \\t]?\\d{1,4}[a-z]?)?(?![\\p{N}])",
        caseSensitive: true
    )
    /// "Am Example 12-14", "Unter den Example 3"; the number is never followed by a dot, so "Am 15. Mai" stays.
    private static let streetPrefix = expression(
        "(?<![\\p{L}\\p{N}])(?:Am|Im|An[ \\t]+der|An[ \\t]+den|Unter[ \\t]+den|Auf[ \\t]+dem|Zum|Zur)[ \\t]+\\p{Lu}[\\p{L}-]*[ \\t]+\\d{1,3}(?:[ \\t]?[a-z](?![\\p{L}]))?(?:[ \\t]?-[ \\t]?\\d{1,3}[a-z]?)?(?![\\p{N}]|\\.\\d)",
        caseSensitive: true
    )
    private static let postbox = expression("(?<![\\p{L}])Postfach[ \\t]+\\d(?:[ \\t]?\\d)*")
    private static let postcodeLine = expression("^[ \\t]*(?:D[- ]?)?\\d{5}[ \\t]+\\p{Lu}[\\p{L}.\\- ]*?[ \\t]*$", caseSensitive: true)

    private static func addresses(_ text: String, keep: [String], _ ranges: inout Ranges) {
        let string = text as NSString
        let lines = lineRanges(string)
        for index in lines.indices.prefix(15) where isPostcodeLine(string, lines[index]) {
            addressBlock(string, lines: lines, at: index, keep: keep, &ranges)
        }
        for expression in [street, streetWord, streetPrefix] {
            for match in matches(expression, text) {
                var range = match.range
                // Elsewhere a postcode line joins the street line right above it.
                let line = string.lineRange(for: range)
                let rest = string.substring(with: NSRange(location: range.upperBound, length: line.upperBound - range.upperBound))
                if rest.allSatisfy(\.isWhitespace), let next = lines.first(where: { $0.location == line.upperBound }), isPostcodeLine(string, next) {
                    range = NSRange(location: range.location, length: next.upperBound - range.location)
                }
                if !ranges.add(range, .address) { ranges.add(match.range, .address) }
            }
        }
        for match in matches(postbox, text) { ranges.add(match.range, .address) }
    }

    /// A postcode line near the top hides itself and the 1–3 non-empty lines above it as one address, stopping at an
    /// empty line or the sender. Lines already hidden (the owner's known name) split it: the rest that holds a digit
    /// is hidden in runs.
    private static func addressBlock(_ string: NSString, lines: [NSRange], at index: Int, keep: [String], _ ranges: inout Ranges) {
        var top = index
        while top > 0, index - top < 3 {
            let above = string.substring(with: lines[top - 1])
            if above.allSatisfy(\.isWhitespace) || keep.contains(where: { above.localizedCaseInsensitiveContains($0) }) { break }
            top -= 1
        }
        let block = NSRange(location: lines[top].location, length: lines[index].upperBound - lines[top].location)
        if ranges.add(block, .address) { return }
        var run: [NSRange] = []
        func flush() {
            guard let first = run.first, let last = run.last else { return }
            let range = NSRange(location: first.location, length: last.upperBound - first.location)
            if string.substring(with: range).contains(where: \.isNumber) { ranges.add(range, .address) }
            run = []
        }
        for line in lines[top...index] {
            if ranges.isFree(line) { run.append(line) } else { flush() }
        }
        flush()
    }

    private static func isPostcodeLine(_ string: NSString, _ line: NSRange) -> Bool {
        let value = string.substring(with: line)
        return postcodeLine.firstMatch(in: value, range: NSRange(location: 0, length: (value as NSString).length)) != nil
    }

    /// Each line without its line break.
    private static func lineRanges(_ string: NSString) -> [NSRange] {
        var lines: [NSRange] = []
        var start = 0
        while start < string.length {
            var lineEnd = 0
            var contentsEnd = 0
            string.getLineStart(nil, end: &lineEnd, contentsEnd: &contentsEnd, for: NSRange(location: start, length: 0))
            lines.append(NSRange(location: start, length: contentsEnd - start))
            start = lineEnd
        }
        return lines
    }

    // MARK: 11. Catch-all

    private static let token = expression("(?<![\\p{L}\\p{N}])[\\p{L}\\p{N}]+(?:[./,-][\\p{L}\\p{N}]+)*")
    private static let dateToken = expression("^(?:\\d{1,2}\\.\\d{1,2}\\.(?:\\d{4}|\\d{2})|\\d{4}-\\d{2}-\\d{2}|\\d{1,2}/\\d{1,2}/(?:\\d{4}|\\d{2})|\\d{1,2}[./]\\d{4})$")
    private static let amountToken = expression("^(?:\\d{1,3}(?:[., ]\\d{3})*[.,]\\d{2}|\\d+[.,]\\d{2})$")
    private static let currencyBefore = expression("(?:€|EUR|Euro)[ \\t]?$")
    private static let currencyAfter = expression("^[ \\t]?(?:€|EUR|Euro)")

    /// Any token of letters and digits (`.`, `/`, `-`, `,` and single spaces between digit groups inside) holding 6+
    /// digits that is neither a date nor an amount.
    private static func catchAll(_ text: String, _ ranges: inout Ranges) {
        let string = text as NSString
        var groups: [NSRange] = []
        func flush() {
            if let first = groups.first, let last = groups.last {
                let range = NSRange(location: first.location, length: last.upperBound - first.location)
                if digits(in: string.substring(with: range)) >= 6 { ranges.add(range, .number) }
            }
            groups = []
        }
        for match in matches(token, text) {
            let value = string.substring(with: match.range)
            let plain = value.contains(where: \.isNumber) && !isDateOrAmount(string, match.range)
            if let last = groups.last, plain, match.range.location == last.upperBound + 1,
               string.character(at: last.upperBound) == 0x20 {
                groups.append(match.range)
                continue
            }
            flush()
            if plain { groups.append(match.range) }
        }
        flush()
    }

    private static func isDateOrAmount(_ string: NSString, _ range: NSRange) -> Bool {
        let value = string.substring(with: range)
        let whole = NSRange(location: 0, length: (value as NSString).length)
        if dateToken.firstMatch(in: value, range: whole) != nil || amountToken.firstMatch(in: value, range: whole) != nil { return true }
        guard value.allSatisfy({ $0.isNumber || $0 == "." || $0 == "," }) else { return false }
        let before = string.substring(with: NSRange(location: max(0, range.location - 5), length: min(5, range.location)))
        let after = string.substring(with: NSRange(location: range.upperBound, length: min(5, string.length - range.upperBound)))
        return currencyBefore.firstMatch(in: before, range: NSRange(location: 0, length: (before as NSString).length)) != nil
            || currencyAfter.firstMatch(in: after, range: NSRange(location: 0, length: (after as NSString).length)) != nil
    }

    // MARK: Every other occurrence

    /// A hidden value printed again elsewhere gets the same placeholder there.
    private static func repeats(_ text: String, _ ranges: inout Ranges) {
        let found = ranges.hidden.map { (String(text[$0.range]), $0.kind) }
        var seen: Set<String> = []
        for (value, kind) in found where value.count >= 3 && seen.insert(kind.rawValue + "|" + Ranges.normalized(value)).inserted {
            let words = value.split(whereSeparator: \.isWhitespace).map { NSRegularExpression.escapedPattern(for: String($0)) }
            let pattern = expression("(?<![\\p{L}\\p{N}])\(words.joined(separator: "\\s+"))(?![\\p{L}\\p{N}])", caseSensitive: true)
            for match in matches(pattern, text) { ranges.add(match.range, kind) }
        }
    }

    // MARK: Helpers

    private static func digits(in value: String) -> Int {
        value.count(where: \.isNumber)
    }

    private static func matches(_ expression: NSRegularExpression, _ text: String) -> [NSTextCheckingResult] {
        expression.matches(in: text, range: NSRange(text.startIndex..., in: text))
    }

    private static func expression(_ pattern: String, caseSensitive: Bool = false) -> NSRegularExpression {
        // The patterns are built in this file from literals and escaped values, so this never fails.
        try! NSRegularExpression(pattern: pattern, options: caseSensitive ? [.anchorsMatchLines] : [.caseInsensitive, .anchorsMatchLines])
    }
}
