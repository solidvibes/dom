import DomCore
import Foundation

/// A model answer that passed every check.
public struct ReadResult: Equatable, Sendable {
    public var sender: String
    public var senderFull: String?
    /// Who the letter is addressed to, as written.
    public var addressee: String? = nil
    public var type: String
    public var subject: String?
    public var documentDate: Day
    public var amount: Amount?
    public var dueDate: Day?
    public var toDo: String?
    /// A place from the list, or one new topic (or employer) inside a top folder; never a new-topic choice itself.
    public var suggestedFolder: String?
    /// The company's label until the number step or the card step gives the fixed ones.
    public var labels: [String]
    /// To pay, paid, or `nil` for no payment.
    public var payment: PaymentMark?
    /// The id of the rule that set `suggestedFolder`, or `nil` when the model's pick stands.
    public var suggestedByRule: String? = nil
    /// The number step's answer: the link, or the question to ask.
    public var accountNumber: AccountNumber? = nil
    /// IBAN, recipient and reference printed in the letter.
    public var paymentDetails: PaymentDetails? = nil
    /// Both times printed next to the due date.
    public var appointment: Appointment? = nil
    /// The id of the rule that filed the letter as-is, without the model (`AsIsReading`).
    public var readByRule: String? = nil
    /// A rule on the letter's way says no reminder: a first read sets `reminderOff`.
    public var reminderOff = false
    /// The last day to object; only an online read has it.
    public var objectBy: Day? = nil
    /// What the letter says and wants; only an online read has it.
    public var summary: String? = nil
}

public struct ModelAnswerError: Error, Equatable, CustomStringConvertible {
    /// Plain words, sent back to the model on the retry. Never logged.
    public let problem: String

    public var description: String { problem }
}

/// Checks the model's JSON where it enters: everything from a letter is untrusted.
public enum ModelAnswer {
    static let fieldNames = [
        "sender", "senderFull", "addressee", "type", "subject", "documentDate", "amount", "dueDate", "dueWithin", "toDo", "suggestedFolder",
        "newSubfolder", "payment",
    ]
    /// Asked for, but an answer without them still counts (`appointment`).
    static let appointmentNames = ["appointmentStart", "appointmentEnd"]
    /// Asked only of an online reader (`ReadingRequest.readsEverything`); an answer without them still counts.
    static let everythingNames = ["summary", "objectBy", "objectWithin", "payTo", "iban", "bic", "reference", "directDebit"]
    static let maxSummary = 200
    static let paymentValues = ["toPay", "paid", "none"]
    static let earliestDay = Day(year: 1950, month: 1, day: 1)!
    static let maxAmount = 10_000_000.0
    static let maxPeriodCount = 999

    /// - Parameters:
    ///   - places: the places the model was offered (`ReadingRequest.places`).
    ///   - topicAreas: the top folders that list topics (`ReadingRequest.topicAreas`); only they take a new topic.
    ///   - employerArea: the area whose folders are employers (`Work`).
    ///   - folders: folder paths from disk, without Inbox.
    ///   - labels: labels already in use; the company's label takes their spelling.
    ///   - fallbackDate: used when the document has no date (the file's creation date).
    ///   - scanDay: the day the letter came into Dom for its checked date (`TextFindings.scanDay`); a time to object
    ///     counts from it.
    ///   - text: the letter's text; the currency printed by the amount wins over the model's.
    ///   - second: the letter's second reading; its Vision lines also confirm a value, its runner-ups only fix an IBAN.
    ///   - localCurrency: used when neither the text nor the model names a currency.
    ///   - isRetry: the model was already asked again; a type that is a folder's name then takes the subject's place.
    ///   - readsEverything: an online reader's answer (`ReadingRequest.readsEverything`): its extra fields are checked
    ///     against the letter, a missing or failing one is left empty (never asked again), the letter's date counts
    ///     only when printed, and Dom's own labelled values fill no gaps.
    public static func validate(
        _ json: String, places: [String], topicAreas: Set<String>, employerArea: String, folders: [String], labels inUse: [String] = [],
        today: Day, fallbackDate: Day, scanDay: (_ letterDate: Day) -> Day, text letter: String, second: SecondReading? = nil,
        localCurrency: String = Locale.current.currency?.identifier ?? "USD", isRetry: Bool = false, readsEverything: Bool = false
    ) throws -> ReadResult {
        guard let fields = try? JSONDecoder().decode([String: JSONValue].self, from: Data(json.utf8)) else {
            throw ModelAnswerError(problem: "the answer is not a JSON object")
        }
        for name in fieldNames where fields[name] == nil {
            throw ModelAnswerError(problem: "the field \(name) is missing")
        }
        let latestDay = today.adding(years: 5)

        func text(_ name: String, cap: Int) throws -> String? {
            switch fields[name] {
            case .string(let value):
                let cleaned = clean(value)
                return cleaned.isEmpty ? nil : String(cleaned.prefix(cap)).trimmingCharacters(in: .whitespaces)
            case .null, nil:
                return nil
            default:
                throw ModelAnswerError(problem: "\(name) must be text or null")
            }
        }

        func day(_ name: String) throws -> Day? {
            guard let value = try text(name, cap: 10) else { return nil }
            guard let day = Day(string: value) else {
                throw ModelAnswerError(problem: "\(name) must be a date written YYYY-MM-DD")
            }
            guard day >= earliestDay, day <= latestDay else {
                throw ModelAnswerError(problem: "\(name) must be between \(earliestDay) and \(latestDay)")
            }
            return day
        }

        guard let sender = try text("sender", cap: 40) else { throw ModelAnswerError(problem: "sender is empty") }
        guard var type = try text("type", cap: 30) else { throw ModelAnswerError(problem: "type is empty") }
        var subject = try text("subject", cap: 60)
        if isFolderName(type, places: places) {
            guard isRetry, let fallback = subject, !isFolderName(fallback, places: places) else {
                throw ModelAnswerError(problem: "type must say what the document is (for example \"Tax assessment\"), not a folder's name")
            }
            type = String(fallback.prefix(30)).trimmingCharacters(in: .whitespaces)
            subject = nil
        }
        let senderFull = try text("senderFull", cap: 80)
        let addressee = try text("addressee", cap: 80)
        let suggestedFolder = folder(
            try text("suggestedFolder", cap: 200), newSubfolder: try text("newSubfolder", cap: 200),
            senders: [sender, senderFull].compactMap { $0 }, addressee: addressee, places: places, topicAreas: topicAreas,
            employerArea: employerArea, folders: folders
        )
        let amount = try amount(fields["amount"], letter: letter, second: second, localCurrency: localCurrency)
        var modelDate = try day("documentDate")
        if readsEverything, let date = modelDate, !TextFindings.mentions(date, in: letter, second: second) { modelDate = nil }
        let documentDate = modelDate ?? fallbackDate
        let isOld = OldPaper.isOld(OldPaper.letterDate(model: modelDate, text: letter, second: second, fallback: fallbackDate), today: today)
        // A due date only when the letter prints it, or prints a time to act counted from its date.
        var dueDate = try day("dueDate").flatMap { TextFindings.mentions($0, in: letter, second: second) ? $0 : nil }
        if let period = try period(fields["dueWithin"]),
           LetterDates.mentions(period, in: letter) || second.map({ LetterDates.mentions(period, in: $0.vision) }) == true {
            let due = documentDate.adding(period)
            guard due <= latestDay else { throw ModelAnswerError(problem: "dueWithin must end by \(latestDay)") }
            dueDate = due
        }
        var result = ReadResult(
            sender: sender,
            senderFull: senderFull,
            addressee: addressee,
            type: type,
            subject: subject,
            documentDate: documentDate,
            amount: amount?.value,
            dueDate: dueDate,
            toDo: try text("toDo", cap: 80).flatMap { says(nothingToDo: $0) ? nil : withoutDate($0) },
            suggestedFolder: suggestedFolder,
            labels: LabelRules.cleaned([KnownCompanies.match(sender: sender, full: senderFull)?.short ?? sender], folders: folders, inUse: inUse),
            payment: try payment(fields["payment"]),
            paymentDetails: readsEverything
                ? paymentDetails(fields, letter: letter, second: second)
                : LetterPayment.find(in: letter, second: second, sender: senderFull ?? sender)
        )
        let amountDropped = amount == nil && fields["amount"] != .null
        if amount?.corrected == true || amountDropped, let toDo = result.toDo, toDo.lowercased().hasPrefix("pay ") {
            result.toDo = PaymentMark.toDo(sender: sender, amount: result.amount)
        }
        applyPaymentRules(&result, employerArea: employerArea)
        if readsEverything {
            if case .string(let summary) = fields["summary"], !clean(summary).isEmpty {
                result.summary = String(clean(summary).prefix(maxSummary)).trimmingCharacters(in: .whitespaces)
            }
            result.objectBy = objectBy(fields, isOld: isOld, scanDay: scanDay(documentDate), latestDay: latestDay, letter: letter, second: second)
            // One reminder per letter: a decision with nothing to pay is reminded of its last day to object.
            if result.payment != .toPay, result.dueDate == nil, let objectBy = result.objectBy, objectBy >= today {
                result.dueDate = objectBy
                result.toDo = LetterObjection.toDo
            }
        }
        // A bill to pay without a checked due date or amount takes the letter's labelled one; the model's checked value wins.
        if !readsEverything, result.payment == .toPay {
            let findings = TextFindings.find(text: letter, second: second, scanDay: nil, today: today)
            if result.dueDate == nil, let payBy = findings.payBy, payBy >= earliestDay {
                result.dueDate = payBy
            }
            if result.amount == nil, let total = findings.total {
                result.amount = total
                if let toDo = result.toDo, toDo.lowercased().hasPrefix("pay ") {
                    result.toDo = PaymentMark.toDo(sender: sender, amount: total)
                }
            }
        }
        // A decision's time to object counts from the scan day, not the letter's date; a bill to pay keeps its to-do.
        // An old paper has none: the time isn't printed against a day, so it would make a stale to-do.
        if !readsEverything, !isOld, result.payment != .toPay,
           let period = LetterObjection.period(in: letter) ?? second.flatMap({ LetterObjection.period(in: $0.vision) }) {
            let deadline = scanDay(documentDate).adding(period)
            if deadline >= today, deadline <= latestDay {
                result.dueDate = deadline
                result.toDo = LetterObjection.toDo
            }
        }
        result.appointment = appointment(fields, on: result.dueDate, letter: letter, second: second)
        if isOld { forgetStale(&result, today: today) }
        return result
    }

    /// An old paper keeps its to-do, To pay mark and appointment only for a printed deadline still ahead. The due
    /// date stays in the details; Paid stays. Runs last: nothing after it gives a "Pay …" to-do back.
    static func forgetStale(_ result: inout ReadResult, today: Day) {
        guard !OldPaper.keepsDeadline(result.dueDate, today: today) else { return }
        result.toDo = nil
        result.objectBy = nil
        result.appointment = nil
        if result.payment == .toPay { result.payment = nil }
    }

    /// Both times only when the letter prints them on the due date's line or sentence; anything else is no appointment,
    /// never a reason to ask again.
    private static func appointment(_ fields: [String: JSONValue], on day: Day?, letter: String, second: SecondReading?) -> Appointment? {
        func time(_ name: String) -> TimeOfDay? {
            guard case .string(let value) = fields[name] else { return nil }
            return TimeOfDay(string: value.trimmingCharacters(in: .whitespaces))
        }
        guard let day, let start = time("appointmentStart"), let end = time("appointmentEnd"),
              let appointment = Appointment(start: start, end: end),
              TextFindings.mentions(start: start, end: end, near: day, in: letter, second: second)
        else { return nil }
        return appointment
    }

    /// A printed last day to object, or a printed time to object counted from the scan day; none for an old paper,
    /// whose time isn't printed against a day. A value that doesn't check out is left out, never asked again.
    private static func objectBy(
        _ fields: [String: JSONValue], isOld: Bool, scanDay: Day, latestDay: Day, letter: String, second: SecondReading?
    ) -> Day? {
        if case .string(let value) = fields["objectBy"], let day = Day(string: value.trimmingCharacters(in: .whitespaces)),
           day >= earliestDay, day <= latestDay, TextFindings.mentions(day, in: letter, second: second) {
            return day
        }
        guard !isOld, let period = try? period(fields["objectWithin"]),
              LetterDates.mentions(period, in: letter) || second.map({ LetterDates.mentions(period, in: $0.vision) }) == true
        else { return nil }
        let day = scanDay.adding(period)
        return day <= latestDay ? day : nil
    }

    /// How to pay, from an online answer: each field only when the letter prints it (own text or Vision's reading,
    /// never the runner-ups), else left empty. An IBAN that is missing or fails its checks is Dom's own reading's
    /// (`LetterPayment.find`, which may fix a one-character slip from the runner-ups), and only the IBAN.
    private static func paymentDetails(_ fields: [String: JSONValue], letter: String, second: SecondReading?) -> PaymentDetails? {
        func string(_ name: String, cap: Int) -> String? {
            guard case .string(let value) = fields[name] else { return nil }
            let cleaned = clean(value)
            return cleaned.isEmpty || cleaned.count > cap ? nil : cleaned
        }
        func cut(_ value: String) -> String { String(value.prefix(GiroCode.maxName)).trimmingCharacters(in: .whitespaces) }
        let printed = LetterPayment.printedIBANs(in: letter, second: second)
        let compact = { (text: String) in text.filter { !$0.isWhitespace } }
        let iban = string("iban", cap: 50).map { compact($0).uppercased() }.flatMap { iban in
            LetterPayment.isValidIBAN(iban) && (printed.text.contains(iban) || printed.vision.contains(iban)) ? iban : nil
        } ?? LetterPayment.find(in: letter, second: second, sender: nil)?.iban
        let texts = [letter, second?.vision].compactMap { $0 }
        let looseTexts = texts.map { compact($0).lowercased() }
        let bic = string("bic", cap: 20).map { compact($0).uppercased() }.flatMap { bic in
            LetterPayment.isBIC(bic) && texts.contains { compact($0).contains(bic) } ? bic : nil
        }
        let recipient = string("payTo", cap: .max).map(cut).flatMap { name in
            looseTexts.contains { $0.contains(compact(name).lowercased()) } ? name : nil
        }
        let reference = string("reference", cap: GiroCode.maxReference).flatMap { reference in
            let numbers = numbers(in: reference)
            return !numbers.isEmpty && numbers.allSatisfy { number in looseTexts.contains { $0.contains(number.lowercased()) } } ? reference : nil
        }
        let directDebit = fields["directDebit"] == .bool(true)
        let readingsDiffer = iban.map { iban in
            printed.text.contains(iban)
                ? !printed.vision.isEmpty && !printed.vision.contains(iban)
                : printed.vision.contains(iban) && !printed.text.isEmpty
        } ?? false
        guard iban != nil || bic != nil || recipient != nil || reference != nil || directDebit else { return nil }
        return PaymentDetails(
            iban: iban, bic: bic, recipient: recipient, reference: reference, directDebit: directDebit ? true : nil,
            readingsDiffer: readingsDiffer ? true : nil
        )
    }

    /// Every run of four or more digits, or letters and digits mixed, in a reference: there must be one, and each must
    /// be printed.
    private static func numbers(in reference: String) -> [String] {
        reference.split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { $0.count >= 4 && $0.contains(where: \.isNumber) }
    }

    /// The answer with another suggested folder (a rule's or a number's); the labels stay, and the payment rules are
    /// applied again for the new folder.
    public static func refiled(_ result: ReadResult, to folder: String, employerArea: String) -> ReadResult {
        var result = result
        result.suggestedFolder = folder
        applyPaymentRules(&result, employerArea: employerArea)
        return result
    }

    /// A payslip never has a payment mark; a "Pay …" to-do means to pay; to pay without a to-do gets one.
    private static func applyPaymentRules(_ result: inout ReadResult, employerArea: String) {
        if isPayroll(result.suggestedFolder, employerArea: employerArea) {
            result.payment = nil
        } else if result.payment == nil, let toDo = result.toDo, toDo.lowercased().hasPrefix("pay ") {
            result.payment = .toPay
        }
        if result.payment == .toPay, result.toDo == nil {
            result.toDo = PaymentMark.toDo(sender: result.sender, amount: result.amount)
        }
    }

    /// A to-do that only says there is nothing to do ("No action required", "None (paid)", "Nothing to do").
    private static func says(nothingToDo toDo: String) -> Bool {
        let lower = toDo.lowercased()
        if lower.hasPrefix("no action") || lower.hasPrefix("nothing to do") { return true }
        guard lower.hasPrefix("none") else { return false }
        return !(lower.dropFirst(4).first?.isLetter ?? false)
    }

    /// "Bank & Tax", "car/insurance" or "Car › Insurance": a top folder or a place, ignoring case and accents.
    private static func isFolderName(_ value: String, places: [String]) -> Bool {
        let fold = { (text: String) in
            text.replacingOccurrences(of: " › ", with: "/").folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        }
        let folded = fold(value)
        return places.contains { fold($0) == folded }
    }

    /// "Pay Lichtwerke €84.20 by December 1st" → "Pay Lichtwerke €84.20": the due date is shown from `dueDate`,
    /// which is checked against the letter; the to-do's own date is not.
    private static func withoutDate(_ toDo: String) -> String {
        guard let range = toDo.range(
            of: #"[\s,]+(by|before|until|till|no later than|on or before|due)\s+[^,]*[0-9][^,]*$"#,
            options: [.regularExpression, .caseInsensitive]
        ) else { return toDo }
        return String(toDo[..<range.lowerBound])
    }

    /// A payslip folder (`Work/<employer>/Payroll`): the salary is never a payment mark.
    private static func isPayroll(_ folder: String?, employerArea: String) -> Bool {
        guard let parts = folder?.components(separatedBy: "/"), parts.count == 3 else { return false }
        return parts[0].caseInsensitiveCompare(employerArea) == .orderedSame
            && parts[2].caseInsensitiveCompare("Payroll") == .orderedSame
    }

    /// Control characters become spaces, runs of whitespace one space, trimmed.
    static func clean(_ value: String) -> String {
        let scalars = value.unicodeScalars.map { CharacterSet.controlCharacters.contains($0) ? " " : $0 }
        return String(String.UnicodeScalarView(scalars)).split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// "Within 30 days": counted from the letter's date in code, because local models get date sums wrong.
    private static func period(_ value: JSONValue?) throws -> FactPeriod? {
        guard case .object(let fields) = value else {
            if value == .null { return nil }
            throw ModelAnswerError(problem: "dueWithin must be an object with count and unit, or null")
        }
        guard case .integer(let count) = fields["count"], (1...Int64(maxPeriodCount)).contains(count) else {
            throw ModelAnswerError(problem: "dueWithin.count must be a whole number from 1 to \(maxPeriodCount)")
        }
        guard case .string(let raw) = fields["unit"], let unit = FactPeriod.Unit(rawValue: raw) else {
            throw ModelAnswerError(problem: "dueWithin.unit must be day, week, month or year")
        }
        return FactPeriod(count: Int(count), unit: unit)
    }

    private static func payment(_ value: JSONValue?) throws -> PaymentMark? {
        switch value {
        case .string("toPay"): .toPay
        case .string("paid"): .paid
        case .string("none"): nil
        default: throw ModelAnswerError(problem: "payment must be toPay, paid or none")
        }
    }

    /// The model's value with the currency printed by it in the letter, else the model's, else the local one; `nil`
    /// when neither the letter's text nor its Vision lines print the value. `corrected` when the letter overrules the
    /// model, so a "Pay …" to-do the model wrote with its currency is written again.
    private static func amount(
        _ value: JSONValue?, letter: String, second: SecondReading?, localCurrency: String
    ) throws -> (value: Amount, corrected: Bool)? {
        guard case .object(let fields) = value else {
            if value == .null { return nil }
            throw ModelAnswerError(problem: "amount must be an object with value and currency, or null")
        }
        let number: Double
        switch fields["value"] {
        case .integer(let value): number = Double(value)
        case .number(let value): number = value
        default: throw ModelAnswerError(problem: "amount.value must be a number")
        }
        guard number.isFinite, number >= 0, number < maxAmount else {
            throw ModelAnswerError(problem: "amount.value must be at least 0 and below 10000000")
        }
        let minor = Int64((number * 100).rounded())
        guard TextFindings.mentions(minor: minor, in: letter, second: second) else { return nil }
        var model: String?
        if case .string(let raw) = fields["currency"] {
            let trimmed = raw.trimmingCharacters(in: .whitespaces)
            model = LetterCurrency.currency(trimmed.uppercased()) ?? LetterCurrency.currency(trimmed)
        }
        let printed = LetterCurrency.detect(in: letter, minor: minor) ?? second.flatMap { LetterCurrency.detect(in: $0.vision, minor: minor) }
        let currency = printed ?? model ?? localCurrency
        return (Amount(minor: minor, currency: currency), printed != nil && model != nil && printed != model)
    }

    /// A listed place is used as it is. A new-topic or new-employer choice (`Car/+ new topic`,
    /// `Work/+ new employer`) becomes the area plus one cleaned new name: a leading area path is dropped; never
    /// Inbox or the area's own name; a name already listed takes the listed spelling; a topic is never like the
    /// sender or the addressee, a legal form, a known company or a top folder's name (`isUsableTopic`); one that
    /// `TopicMatch` finds like a place in the area (listed or hand-made) takes that place, else a name on disk in
    /// another case takes that spelling. For a new employer, an employer folder named after the sender is used. A
    /// choice without a usable name becomes its area. Anything else becomes Other.
    private static func folder(
        _ answer: String?, newSubfolder: String?, senders: [String], addressee: String?, places: [String], topicAreas: Set<String>,
        employerArea: String, folders: [String]
    ) -> String? {
        let fallback = places.contains("Other") ? "Other" : places.first
        guard let answer else { return fallback }
        if places.contains(answer) { return answer }
        let parts = answer.components(separatedBy: "/")
        guard parts.count == 2, places.contains(parts[0]), let area = FolderPath(path: parts[0]) else { return fallback }
        let isEmployerArea = area.path.caseInsensitiveCompare(employerArea) == .orderedSame
        let isNewEmployer = isEmployerArea && parts[1] == ReadingRequest.newEmployer
        let isNewTopic = !isEmployerArea && parts[1] == ReadingRequest.newTopic && topicAreas.contains(area.top.lowercased())
        guard isNewEmployer || isNewTopic else { return fallback }
        if isNewEmployer, let employer = places.first(where: { place in
            guard let path = FolderPath(path: place), path.depth == 2, path.top == area.top else { return false }
            return senders.contains { path.name.caseInsensitiveCompare($0) == .orderedSame }
        }) {
            return employer
        }
        let name = newSubfolder.map { name in
            name.range(of: area.path + "/", options: [.anchored, .caseInsensitive]).map { String(name[$0.upperBound...]) } ?? name
        }
        guard let name, !name.contains("/"), !name.contains("›"), !name.hasPrefix("+"),
              let cleaned = FolderPath.cleanName(name),
              cleaned.caseInsensitiveCompare(DomFolder.inboxName) != .orderedSame,
              cleaned.caseInsensitiveCompare(area.name) != .orderedSame,
              let path = area.appending(name)
        else { return area.path }
        if let listed = places.first(where: { $0.caseInsensitiveCompare(path.path) == .orderedSame }) { return listed }
        guard isNewEmployer || isUsableTopic(cleaned, senders: senders + [addressee].compactMap { $0 }, folders: folders) else { return area.path }
        if !isNewEmployer, let like = places.first(where: { place in
            guard let other = FolderPath(path: place), other.depth == 2, other.top == area.top else { return false }
            return TopicMatch.same(cleaned, other.name)
        }) {
            return like
        }
        return path.matched(in: folders).path
    }

    /// A new topic is a kind of thing: never the addressee or the sender, a name with a legal form, a known company,
    /// or exactly a top folder's name (ignoring case and accents).
    private static func isUsableTopic(_ name: String, senders: [String], folders: [String]) -> Bool {
        guard !senders.contains(where: { isLike(name, $0) }), !LegalForm.has(name),
              KnownCompanies.match(sender: name, full: nil) == nil else { return false }
        let fold = { (text: String) in text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) }
        return !folders.contains { !$0.contains("/") && fold($0) == fold(name) }
    }

    /// The same name ignoring case, or (both 4 characters or more) one containing the other.
    private static func isLike(_ name: String, _ sender: String) -> Bool {
        if name.caseInsensitiveCompare(sender) == .orderedSame { return true }
        guard name.count >= 4, sender.count >= 4 else { return false }
        return name.localizedCaseInsensitiveContains(sender) || sender.localizedCaseInsensitiveContains(name)
    }
}
