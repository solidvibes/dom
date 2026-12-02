import Foundation

/// Which documents belong to a calendar event or reminder. Dom keeps the link in the document's details
/// (`linkedEvents`) and in the `dom://document/<id>` link of the reminders and events it made.
public struct DocumentLinks {
    // Immutable value, never reassigned.
    nonisolated(unsafe) private static let link = #/dom://document/([0-9a-f]{64})/#
    private let store: DetailsStore

    public init(folder: DomFolder) {
        store = DetailsStore(folder: folder)
    }

    /// The document a reminder or event points to, from its notes or URL.
    public static func documentID(notes: String?, url: URL? = nil) -> DocumentID? {
        for text in [notes, url?.absoluteString] {
            if let hex = text?.firstMatch(of: link)?.1 { return DocumentID(hex: String(hex)) }
        }
        return nil
    }

    /// Documents linked to the event, or that Dom made the event for.
    public static func documents(forEvent externalID: String, in items: [LibraryItem]) -> [LibraryItem] {
        items.filter {
            $0.details?.linkedEvents?.contains(externalID) == true || $0.details?.calendarEvent?.externalID == externalID
        }
    }

    public func link(_ id: DocumentID, toEvent externalID: String) throws {
        guard var details = try store.read(id) else { return }
        var events = details.linkedEvents ?? []
        guard !events.contains(externalID) else { return }
        events.append(externalID)
        details.linkedEvents = events
        try store.write(details)
    }

    public func unlink(_ id: DocumentID, fromEvent externalID: String) throws {
        guard var details = try store.read(id), let events = details.linkedEvents, events.contains(externalID) else { return }
        let rest = events.filter { $0 != externalID }
        details.linkedEvents = rest.isEmpty ? nil : rest
        try store.write(details)
    }
}
