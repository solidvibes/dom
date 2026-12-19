import Foundation
import OSLog

public enum DocumentState: String, Codable, Sendable {
    case reading, ready, needsLook, filed
}

public enum NeedsLookReason: String, Codable, Sendable {
    case unsupported, unreadable, locked, modelAnswer, modelTimeout
}

/// Why Dom Sorter couldn't read a letter again: no text in it, no usable answer, the model took too long, or for 15
/// minutes the file wasn't where its details say or didn't finish downloading from iCloud.
public enum ReadAgainFailure: String, Codable, Sendable {
    case noText, noAnswer, tooSlow, notFound, notDownloaded
}

/// Steps of the finish that already succeeded; each is done once.
public struct Done: Codable, Equatable, Sendable {
    public var renamed = false
    public var tagged = false
    public var reminder = false
    public var event = false

    public init(renamed: Bool = false, tagged: Bool = false, reminder: Bool = false, event: Bool = false) {
        self.renamed = renamed
        self.tagged = tagged
        self.reminder = reminder
        self.event = event
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        renamed = try container.decodeIfPresent(Bool.self, forKey: .renamed) ?? false
        tagged = try container.decodeIfPresent(Bool.self, forKey: .tagged) ?? false
        reminder = try container.decodeIfPresent(Bool.self, forKey: .reminder) ?? false
        event = try container.decodeIfPresent(Bool.self, forKey: .event) ?? false
    }
}

/// Whether a letter addressed to someone else is the owner's: asked ("Not for you?"), not his, or his. Not set means his.
public enum ForYou: String, Codable, Sendable {
    case asking, no, yes

    /// Asking or not his: the reader makes no reminder or event and reads it for no card.
    public var holds: Bool { self != .yes }
}

/// An appointment on the letter's due date, from its start to its end time as printed. Start is before end; a value
/// that isn't reads as none.
public struct Appointment: Codable, Equatable, Sendable {
    public let start: TimeOfDay
    public let end: TimeOfDay

    public init?(start: TimeOfDay, end: TimeOfDay) {
        guard start < end else { return nil }
        self.start = start
        self.end = end
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard let appointment = Appointment(
            start: try container.decode(TimeOfDay.self, forKey: .start), end: try container.decode(TimeOfDay.self, forKey: .end)
        ) else {
            throw DecodingError.dataCorrupted(.init(codingPath: [CodingKeys.end], debugDescription: "The end is not after the start"))
        }
        self = appointment
    }

    enum CodingKeys: String, CodingKey, CaseIterable {
        case start, end
    }

    /// "8:00–12:00"
    public var text: String { "\(start.shown)–\(end.shown)" }
}

/// Money in minor units (cents) and an ISO 4217 code.
public struct Amount: Codable, Hashable, Sendable {
    public var minor: Int64
    public var currency: String

    public init(minor: Int64, currency: String) {
        self.minor = minor
        self.currency = currency
    }
}

/// The photo a PDF was made from, kept in `.dom/originals/`.
public struct OriginalImage: Codable, Equatable, Sendable {
    /// Path relative to `.dom/`, e.g. `originals/<id>.heic`.
    public var file: String
    public var sha256: DocumentID

    public init(file: String, sha256: DocumentID) {
        self.file = file
        self.sha256 = sha256
    }
}

/// The device that read a letter or claimed it.
public enum ReadPlace: String, Codable, Sendable {
    case iPhone, mac
}

public struct ReadWith: Codable, Equatable, Sendable {
    public var model: String
    public var ocr: Bool
    /// Where it was read; `nil` for letters read before it was written, or a place this build doesn't know.
    public var place: ReadPlace?

    public init(model: String, ocr: Bool, place: ReadPlace? = nil) {
        self.model = model
        self.ocr = ocr
        self.place = place
    }

    private enum CodingKeys: String, CodingKey {
        case model, ocr, place
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        model = try values.decode(String.self, forKey: .model)
        ocr = try values.decode(Bool.self, forKey: .ocr)
        place = try? values.decodeIfPresent(ReadPlace.self, forKey: .place)
    }
}

/// A reminder or calendar event, by its `calendarItemExternalIdentifier`.
public struct ExternalItem: Codable, Equatable, Sendable {
    public var externalID: String

    public init(externalID: String) {
        self.externalID = externalID
    }
}

public enum PaperCopyStatus: String, Codable, Sendable {
    case none, toPutAway, kept
}

/// Where the paper letter is: none, still to put away, or kept at a place such as "Blue binder".
public struct PaperCopy: Codable, Equatable, Sendable {
    public var status: PaperCopyStatus
    public var place: String?

    /// The place is trimmed and kept only for `.kept`.
    public init(status: PaperCopyStatus, place: String? = nil) {
        self.status = status
        let trimmed = place?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.place = status == .kept && !trimmed.isEmpty ? trimmed : nil
    }

    enum CodingKeys: String, CodingKey, CaseIterable {
        case status, place
    }
}

/// The payment mark: the owner has to pay this letter, or it says it is paid. Not set means no payment.
public enum PaymentMark: String, Codable, Sendable {
    case toPay, paid

    /// The to-do a letter to pay gets when it has none: "Pay Lichtwerke €84.20".
    public static func toDo(sender: String?, amount: Amount?) -> String {
        ["Pay", sender ?? "this letter", amount.map(\.text)].compactMap(\.self).joined(separator: " ")
    }
}

extension Amount {
    /// "€84.20", in English.
    public var text: String {
        (Decimal(minor) / 100).formatted(.currency(code: currency).locale(Locale(identifier: "en")))
    }
}

/// `.dom/<id>.json`, schema 1. See docs/how-it-works/dom-folder.md.
public struct DocumentDetails: Codable, Equatable, Sendable {
    public static let currentSchema = 1

    public var schema = DocumentDetails.currentSchema
    public var id: DocumentID
    public var state: DocumentState
    public var needsLookReason: NeedsLookReason?
    public var done = Done()
    public var folder: String
    public var fileName: String
    public var fileSize: Int64
    public var originalFileName: String
    public var originalImage: OriginalImage?
    public var pageCount: Int?
    public var addedAt: Date
    public var readAt: Date?
    public var readWith: ReadWith?
    public var sender: String?
    public var senderFull: String?
    /// Who the letter is addressed to, from the address block, as the model read it.
    public var addressee: String?
    public var type: String?
    public var subject: String?
    public var documentDate: Day?
    public var amount: Amount?
    public var dueDate: Day?
    public var toDo: String?
    public var suggestedFolder: String?
    /// The id of the rule that set `suggestedFolder`; removed when no rule did.
    public var suggestedByRule: String?
    /// The id of the rule that filed the letter as-is: named by the rule, not read by the model. Removed by a model read.
    public var readByRule: String?
    public var reminder: ExternalItem?
    public var calendarEvent: ExternalItem?
    public var paperCopy: PaperCopy?
    /// Calendar events the owner linked this document to, by `calendarItemExternalIdentifier`.
    public var linkedEvents: [String]?
    /// The owner turned the reminder off: an edit never brings it back. Written only when true.
    public var reminderOff: Bool?
    /// The owner turned the calendar event off: an edit never brings it back. Written only when true.
    public var eventOff: Bool?
    /// Up to 3 labels for finding the letter across folders, all from Dom Sorter; the owner can remove them.
    public var labels: [String]?
    /// Labels the Mac wrote as Finder tags, so Dom only ever removes tags it added itself. Written by the Mac only.
    public var labelTags: [String]?
    /// When the owner asked Dom Sorter to read the letter again; cleared when it has.
    public var readAgain: Date?
    /// When Dom Sorter last read the letter again, so a filed letter can offer its new suggested folder.
    public var rereadAt: Date?
    /// Why the last read again failed; cleared by a new request or a read that works.
    public var readAgainFailed: ReadAgainFailure?
    /// To pay, paid, or not set (no payment).
    public var payment: PaymentMark?
    /// The owner set the payment mark, so Read again leaves it. Written only when true.
    public var paymentByOwner: Bool?
    /// What the letter kept track of before cards; read only, for Read folder again.
    public var facts: Facts?
    /// The owner fixed those facts on the letter before cards; Read folder again uses them instead of the model's.
    public var factsEdited: Bool?
    /// The one deadline reminder Dom Sorter made. Written by Dom Sorter only.
    public var deadlineReminder: DeadlineReminder?
    /// When the reader last read the filed letter for cards, also when nothing was found.
    public var cardsRead: Date?
    /// When the owner asked, with Read folder again, for the letter to be read for cards; cleared by the reader.
    public var readCardsAgain: Date?
    /// "New car: …?", waiting for the owner, or for a card that comes to match it.
    public var cardQuestion: CardQuestion?
    /// The account number that decides where the letter goes: its link to a card section, the guess while the
    /// owner is asked, or that he said none of the sections.
    public var accountNumber: AccountNumber?
    /// The `asked` time of the filing request the reader carried out (or couldn't), so it is acted on once.
    /// Written by the reader only.
    public var fileRequestDone: Date?
    /// IBAN, recipient and reference read from the letter's text; written on every read.
    public var paymentDetails: PaymentDetails?
    /// "Not for you?": set to `asking` by the reader for a letter addressed to someone else, answered in the apps.
    public var forYou: ForYou?
    /// The start and end time printed next to the due date; written by the reader, cleared when the due date is edited.
    public var appointment: Appointment?
    /// The last day to object, printed or counted by Dom from the scan day; only an online AI's read writes it.
    public var objectBy: Day?
    /// What the letter says and wants, one or two short sentences; only an online AI's read writes it.
    public var summary: String?

    public init(
        id: DocumentID,
        state: DocumentState,
        folder: String,
        fileName: String,
        fileSize: Int64,
        originalFileName: String,
        addedAt: Date
    ) {
        self.id = id
        self.state = state
        self.folder = folder
        self.fileName = fileName
        self.fileSize = fileSize
        self.originalFileName = originalFileName
        self.addedAt = addedAt
    }

    /// Required fields and `done` are strict. An optional field Dom can't read becomes `nil` (logged by name), so one
    /// odd field never makes the whole letter unreadable; a write keeps it in the file as it was.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // Errors carry the field's name (never its value), so a log can say which field it was.
        func required<T: Decodable>(_ key: CodingKeys) throws -> T {
            do {
                return try container.decode(T.self, forKey: key)
            } catch DecodingError.keyNotFound(let key, let context) {
                throw DecodingError.keyNotFound(key, context)
            } catch {
                throw DecodingError.dataCorrupted(.init(codingPath: [key], debugDescription: "Unreadable field", underlyingError: error))
            }
        }
        schema = try required(.schema)
        id = try required(.id)
        state = try required(.state)
        folder = try required(.folder)
        fileName = try required(.fileName)
        fileSize = try required(.fileSize)
        originalFileName = try required(.originalFileName)
        addedAt = try required(.addedAt)
        // Read as "nothing done", the steps done once (rename, reminder, event) would run again.
        done = try container.contains(.done) ? required(.done) : Done()

        var dropped: [String] = []
        func optional<T: Decodable>(_ key: CodingKeys) -> T? {
            do {
                return try container.decodeIfPresent(T.self, forKey: key)
            } catch {
                dropped.append(key.stringValue)
                return nil
            }
        }
        needsLookReason = optional(.needsLookReason)
        originalImage = optional(.originalImage)
        pageCount = optional(.pageCount)
        readAt = optional(.readAt)
        readWith = optional(.readWith)
        sender = optional(.sender)
        senderFull = optional(.senderFull)
        addressee = optional(.addressee)
        type = optional(.type)
        subject = optional(.subject)
        documentDate = optional(.documentDate)
        amount = optional(.amount)
        dueDate = optional(.dueDate)
        toDo = optional(.toDo)
        suggestedFolder = optional(.suggestedFolder)
        suggestedByRule = optional(.suggestedByRule)
        readByRule = optional(.readByRule)
        reminder = optional(.reminder)
        calendarEvent = optional(.calendarEvent)
        paperCopy = optional(.paperCopy)
        linkedEvents = optional(.linkedEvents)
        reminderOff = optional(.reminderOff)
        eventOff = optional(.eventOff)
        labels = optional(.labels)
        labelTags = optional(.labelTags)
        readAgain = optional(.readAgain)
        rereadAt = optional(.rereadAt)
        readAgainFailed = optional(.readAgainFailed)
        payment = optional(.payment)
        paymentByOwner = optional(.paymentByOwner)
        facts = optional(.facts)
        factsEdited = optional(.factsEdited)
        deadlineReminder = optional(.deadlineReminder)
        cardsRead = optional(.cardsRead)
        readCardsAgain = optional(.readCardsAgain)
        cardQuestion = optional(.cardQuestion)
        accountNumber = optional(.accountNumber)
        fileRequestDone = optional(.fileRequestDone)
        paymentDetails = optional(.paymentDetails)
        forYou = optional(.forYou)
        appointment = optional(.appointment)
        objectBy = optional(.objectBy)
        summary = optional(.summary)
        if !dropped.isEmpty {
            let short = id.short
            Self.log.notice("\(short, privacy: .public) details: left out \(dropped.joined(separator: " "), privacy: .public)")
        }
    }

    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "DomCore", category: "details")

    enum CodingKeys: String, CodingKey, CaseIterable {
        case schema, id, state, needsLookReason, done, folder, fileName, fileSize, originalFileName,
             originalImage, pageCount, addedAt, readAt, readWith, sender, senderFull, type, subject,
             documentDate, amount, dueDate, toDo, suggestedFolder, reminder, calendarEvent, paperCopy, linkedEvents,
             reminderOff, eventOff, labels, labelTags, readAgain, rereadAt,
             readAgainFailed, payment, paymentByOwner, facts, factsEdited,
             deadlineReminder, addressee, suggestedByRule, cardsRead, readCardsAgain, cardQuestion, accountNumber,
             fileRequestDone, paymentDetails, forYou, appointment, readByRule, objectBy, summary
    }

    static let knownKeys = Set(CodingKeys.allCases.map(\.stringValue))
    /// Objects with optional fields: these keys are Dom's own, so a missing one means cleared.
    static let knownNestedKeys: [String: Set<String>] = [
        CodingKeys.paperCopy.stringValue: Set(PaperCopy.CodingKeys.allCases.map(\.stringValue)),
        CodingKeys.facts.stringValue: Set(Facts.CodingKeys.allCases.map(\.stringValue)),
        CodingKeys.deadlineReminder.stringValue: Set(DeadlineReminder.CodingKeys.allCases.map(\.stringValue)),
        CodingKeys.cardQuestion.stringValue: Set(CardQuestion.CodingKeys.allCases.map(\.stringValue)),
        CodingKeys.accountNumber.stringValue: Set(AccountNumber.CodingKeys.allCases.map(\.stringValue)),
        CodingKeys.paymentDetails.stringValue: Set(PaymentDetails.CodingKeys.allCases.map(\.stringValue)),
        CodingKeys.appointment.stringValue: Set(Appointment.CodingKeys.allCases.map(\.stringValue)),
    ]
}

/// `accountNumber` in the details: `shown` is the number as printed on the letter. A field that doesn't read counts
/// as not set.
public struct AccountNumber: Codable, Equatable, Sendable {
    public var shown: String
    /// The card's number field the link is for.
    public var field: String?
    /// The link, known or answered: the card and its section.
    public var card: CardID?
    public var slot: String?
    /// Only while the owner is asked: the section Dom picked.
    public var guess: Guess?
    /// "None of these" or filed elsewhere: this number is never asked about again. Written only when true.
    public var ignored: Bool?

    public struct Guess: Codable, Equatable, Sendable {
        public var card: CardID
        public var slot: String

        public init(card: CardID, slot: String) {
            self.card = card
            self.slot = slot
        }
    }

    public init(shown: String, field: String? = nil, card: CardID? = nil, slot: String? = nil, guess: Guess? = nil, ignored: Bool? = nil) {
        self.shown = shown
        self.field = field
        self.card = card
        self.slot = slot
        self.guess = guess
        self.ignored = ignored
    }

    enum CodingKeys: String, CodingKey, CaseIterable {
        case shown, field, card, slot, guess, ignored
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        shown = try container.decode(String.self, forKey: .shown)
        field = try? container.decodeIfPresent(String.self, forKey: .field)
        card = try? container.decodeIfPresent(CardID.self, forKey: .card)
        slot = try? container.decodeIfPresent(String.self, forKey: .slot)
        guess = try? container.decodeIfPresent(Guess.self, forKey: .guess)
        ignored = try? container.decodeIfPresent(Bool.self, forKey: .ignored)
    }

    /// The owner has not answered yet: no link, not ignored.
    public var isOpen: Bool { card == nil && ignored != true }

    public var normalised: String { AccountNumbers.normalised(shown) }
}

extension DocumentDetails {
    /// Asking "Not for you?" or answered not his: no reminder, no event, no card.
    public var isHeld: Bool { forYou?.holds == true }
}
