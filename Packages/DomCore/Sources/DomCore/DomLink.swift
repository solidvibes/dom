import Foundation

/// `dom://document/<id>`: put into reminder and event notes, opens the letter in Dom. A deadline reminder carries
/// `dom://deadline/<id>` in its notes instead, so a letter's to-do lookup never finds it.
public enum DomLink {
    static let scheme = "dom"
    static let host = "document"
    static let deadlineHost = "deadline"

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

    public static func deadlineNotes(_ notes: String, contain id: DocumentID) -> Bool {
        notes.contains(deadlineURL(for: id).absoluteString)
    }

    /// Notes of any deadline reminder Dom made.
    public static func isDeadline(notes: String?) -> Bool {
        notes?.contains("\(scheme)://\(deadlineHost)/") ?? false
    }
}
