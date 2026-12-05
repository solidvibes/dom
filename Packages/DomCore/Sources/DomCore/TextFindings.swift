import Foundation

/// What a letter's saved texts say with no model: payment details, a labelled total and pay-by date, and the last
/// day to object to a decision. Pure, the same on every device; computed from the texts, never stored.
/// The own text wins; Vision's reading only fills what the text lacks; runner-ups only fix an IBAN.
public struct TextFindings: Equatable, Sendable {
    public var payment: PaymentDetails?
    /// The labelled amount due.
    public var total: Amount?
    /// The labelled day to pay by.
    public var payBy: Day?
    /// The scan day plus the letter's time to object; `nil` when past, or when a total or pay-by day is found.
    public var objectBy: Day?

    /// How far ahead a pay-by day may be, as for the model's due date.
    static let latestYears = 5
    /// How long before the reader saw it (or before today, on the iPhone) a file's creation day still counts as the scan day.
    static let recentDays = 14

    /// The recipient is only a labelled one: the sender is not known before the model reads the letter.
    public static func find(text: String, second: SecondReading?, scanDay: Day?, today: Day) -> TextFindings {
        let vision = second?.vision ?? ""
        let total = total(in: text) ?? total(in: vision)
        let payBy = (payBy(in: text) ?? payBy(in: vision)).flatMap { $0 <= today.adding(years: latestYears) ? $0 : nil }
        var objectBy: Day?
        if total == nil, payBy == nil, let scanDay,
           let period = LetterObjection.period(in: text) ?? LetterObjection.period(in: vision) {
            let due = scanDay.adding(period)
            objectBy = due >= today ? due : nil
        }
        return TextFindings(
            payment: LetterPayment.find(in: text, second: second, sender: nil), total: total, payBy: payBy, objectBy: objectBy
        )
    }

    /// The reader's scan day: the file's creation day when it is not before the letter's date nor more than 14 days
    /// before the reader first saw the file (`addedAt`), else `addedAt`'s day. An old file copied into Inbox keeps
    /// its old creation date, so it gets `addedAt`.
    public static func scanDay(fileCreated: Date?, letterDate: Day?, addedAt: Date, calendar: Calendar = .current) -> Day {
        let added = Day(date: addedAt, calendar: calendar)
        guard let fileCreated else { return added }
        let created = Day(date: fileCreated, calendar: calendar)
        guard created <= added, created >= added.adding(days: -recentDays) else { return added }
        if let letterDate, created < letterDate { return added }
        return created
    }

    /// The iPhone's scan day: the file's creation day when it is within 14 days before today, else `nil`.
    public static func scanDay(fileCreated: Date?, today: Day, calendar: Calendar = .current) -> Day? {
        guard let fileCreated else { return nil }
        let created = Day(date: fileCreated, calendar: calendar)
        return created <= today && created >= today.adding(days: -recentDays) ? created : nil
    }

    /// Whether the own text or Vision's reading prints the amount. Never the runner-ups: they can't confirm a value.
    public static func mentions(minor: Int64, in text: String, second: SecondReading?) -> Bool {
        LetterAmounts.mentions(minor: minor, in: text) || second.map { LetterAmounts.mentions(minor: minor, in: $0.vision) } == true
    }

    /// Whether the own text or Vision's reading prints the day. Never the runner-ups.
    public static func mentions(_ day: Day, in text: String, second: SecondReading?) -> Bool {
        LetterDates.mentions(day, in: text) || second.map { LetterDates.mentions(day, in: $0.vision) } == true
    }

    /// Whether the own text or Vision's reading prints both times next to the day (`LetterTimes`). Never the runner-ups.
    public static func mentions(start: TimeOfDay, end: TimeOfDay, near day: Day, in text: String, second: SecondReading?) -> Bool {
        LetterTimes.mentions(start: start, end: end, near: day, in: text)
            || second.map { LetterTimes.mentions(start: start, end: end, near: day, in: $0.vision) } == true
    }

    // MARK: Labelled values

    // The patterns are literals in this file, so these never fail.
    private static let totalLabel = try! NSRegularExpression(
        pattern: "(?<!\\p{L})(?:Rechnungsbetrag|Gesamtbetrag|Zahlbetrag|zu\\s+zahlen|offener\\s+Betrag|Amount\\s+due|Total\\s+due|Balance\\s+due)(?!\\p{L})\\s*:?",
        options: [.caseInsensitive]
    )
    private static let payByLabel = try! NSRegularExpression(
        pattern: "(?<!\\p{L})(?:zahlbar\\s+bis|f(?:ä|ae|a)llig\\s+am|Zahlungsziel|Payable\\s+by|Due\\s+date|Please\\s+pay\\s+by)(?!\\p{L})\\s*:?",
        options: [.caseInsensitive]
    )
    private static let currencyMarker = LetterCurrency.symbols.map { NSRegularExpression.escapedPattern(for: $0.0) }.joined(separator: "|")
        + "|(?<![A-Za-z])[A-Z]{3}(?![A-Za-z])|(?<![A-Za-z])Euro(?![A-Za-z])"
    /// A number not part of a date or a longer number, with the currency marker right before or after it.
    private static let amount = try! NSRegularExpression(
        pattern: "(?:(\(currencyMarker))[ \\u00a0\\u202f]?)?(?<![0-9.,'])([0-9]{1,3}(?:[.,' \\u00a0\\u202f][0-9]{3})+|[0-9]+)([.,][0-9]{2})?(?![0-9]|[.,][0-9])(?:[ \\u00a0\\u202f]?(\(currencyMarker)))?"
    )

    /// The value after the first label whose value reads: the rest of the line, or the next line when the label ends it.
    private static func labelled<Value>(_ label: NSRegularExpression, in text: String, read: (String) -> Value?) -> Value? {
        let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
        for (index, line) in lines.enumerated() {
            guard let match = label.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
                  let range = Range(match.range, in: line) else { continue }
            var rest = String(line[range.upperBound...]).trimmingCharacters(in: .whitespaces)
            if rest.isEmpty, index + 1 < lines.count { rest = lines[index + 1].trimmingCharacters(in: .whitespaces) }
            if let value = read(rest) { return value }
        }
        return nil
    }

    /// The first amount after a total's label that has cents or a known currency marker; its currency is the marker's,
    /// else the one the text writes by that amount. `nil` when no currency is printed.
    static func total(in text: String) -> Amount? {
        labelled(totalLabel, in: text) { rest in
            let rest = rest as NSString
            for match in amount.matches(in: rest as String, range: NSRange(location: 0, length: rest.length)) {
                let marker = [1, 4].lazy.map { match.range(at: $0) }.first { $0.location != NSNotFound }.map(rest.substring(with:))
                    .flatMap { $0.lowercased() == "euro" ? "EUR" : LetterCurrency.currency($0) }
                guard marker != nil || match.range(at: 3).location != NSNotFound else { continue }
                let number = match.range(at: 2), cents = match.range(at: 3)
                let end = NSMaxRange(cents.location == NSNotFound ? number : cents)
                let written = rest.substring(with: NSRange(location: number.location, length: end - number.location))
                guard let minor = LetterCurrency.minor(written.filter { !$0.isWhitespace }), minor > 0 else { return nil }
                let currency = marker ?? LetterCurrency.detect(in: text, minor: minor)
                return currency.map { Amount(minor: minor, currency: $0) }
            }
            return nil
        }
    }

    static func payBy(in text: String) -> Day? {
        labelled(payByLabel, in: text, read: LetterDates.day(in:))
    }
}
