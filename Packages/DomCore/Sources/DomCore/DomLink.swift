import Foundation

/// `dom://document/<id>`: put into reminder and event notes, opens the letter in Dom. A deadline reminder carries
/// `dom://deadline/<id>` (an old letter's) or `dom://card/<card id>/<slot id>` (a card section's) in its notes
/// instead, so a letter's to-do lookup never finds it.
public enum DomLink {
    static let scheme = "dom"
    static let host = "document"
    static let deadlineHost = "deadline"
    static let cardHost = "card"

    public static func url(for id: DocumentID) -> URL {
        URL(string: "\(scheme)://\(host)/\(id.hex)")!
    }

    public static func id(from url: URL) -> DocumentID? {
        guard url.scheme == scheme, url.host() == host else { return nil }
        let path = url.path(percentEncoded: false)
        return DocumentID(hex: String(path.drop { $0 == "/" }))
    }

    /// Substring match: matches only `dom://document/<id>`.
    public static func notes(_ notes: String, contain id: DocumentID) -> Bool {
        notes.contains(url(for: id).absoluteString)
    }

    public static func deadlineURL(for id: DocumentID) -> URL {
        URL(string: "\(scheme)://\(deadlineHost)/\(id.hex)")!
    }

    /// `dom://card/<card id>/<slot id>`, the slot ID percent-encoded (`own·parking` → `own%C2%B7parking`).
    public static func cardURL(for id: CardID, slot: String) -> URL {
        let encoded = slot.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? slot
        return URL(string: "\(scheme)://\(cardHost)/\(id.hex)/\(encoded)")!
    }

    /// The card and slot of a card link; the slot is `nil` for `dom://card/<card id>`.
    public static func card(from url: URL) -> (id: CardID, slot: String?)? {
        guard url.scheme == scheme, url.host() == cardHost else { return nil }
        let parts = url.path(percentEncoded: true).split(separator: "/")
        guard (1...2).contains(parts.count), let id = CardID(hex: String(parts[0])) else { return nil }
        return (id, parts.count == 2 ? String(parts[1]).removingPercentEncoding : nil)
    }

    /// The first card link in a reminder's notes.
    public static func card(inNotes notes: String?) -> (id: CardID, slot: String?)? {
        guard let notes, let range = notes.range(of: "\(scheme)://\(cardHost)/") else { return nil }
        let link = notes[range.lowerBound...].prefix { !$0.isWhitespace }
        return URL(string: String(link)).flatMap(card(from:))
    }

    /// The link as a whole word: `dom://card/…/bank` never matches inside `dom://card/…/bank·de89…`.
    public static func notes(_ notes: String, containLink link: URL) -> Bool {
        let link = link.absoluteString
        var rest = notes[...]
        while let range = rest.range(of: link) {
            if range.upperBound == rest.endIndex || rest[range.upperBound].isWhitespace { return true }
            rest = rest[range.upperBound...]
        }
        return false
    }

    /// Notes of any deadline reminder Dom made, for an old letter or a card.
    public static func isDeadline(notes: String?) -> Bool {
        guard let notes else { return false }
        return notes.contains("\(scheme)://\(deadlineHost)/") || notes.contains("\(scheme)://\(cardHost)/")
    }

    /// The deadline reminder is Dom's for this link: the same link, or another section of the same card (a section
    /// renamed by its identity keeps its reminder).
    public static func ownsDeadline(notes: String?, link: URL) -> Bool {
        guard let notes else { return false }
        if Self.notes(notes, containLink: link) { return true }
        guard let card = card(from: link) else { return false }
        return notes.contains("\(scheme)://\(cardHost)/\(card.id.hex)/")
    }
}
