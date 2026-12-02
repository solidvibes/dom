import Contacts
import Foundation

/// A birthday from Contacts. Dom keeps no copy: it is read live and dropped.
public struct Birthday: Equatable, Sendable {
    public var contactID: String
    public var name: String
    public var month: Int
    public var day: Int
    /// `nil` when the contact has no year (or Contacts' placeholder year).
    public var year: Int?
    public var thumbnail: Data?

    public init(contactID: String, name: String, month: Int, day: Int, year: Int? = nil, thumbnail: Data? = nil) {
        self.contactID = contactID
        self.name = name
        self.month = month
        self.day = day
        self.year = year
        self.thumbnail = thumbnail
    }

    /// The first day on or after `today` this birthday falls on. A 29 February is kept on 28 February in other years.
    public func nextOccurrence(from today: Day) -> Day? {
        for year in today.year...(today.year + 1) {
            let occurrence = Day(year: year, month: month, day: day) ?? Day(year: year, month: month, day: day - 1)
            if let occurrence, occurrence >= today { return occurrence }
        }
        return nil
    }

    /// Every day in `range` this birthday falls on, one per year.
    public func occurrences(in range: ClosedRange<Day>) -> [Day] {
        (range.lowerBound.year...range.upperBound.year).compactMap { year in
            Day(year: year, month: month, day: day) ?? Day(year: year, month: month, day: day - 1)
        }
        .filter(range.contains)
    }

    /// The age turned on `occurrence`, when the year is known.
    public func turns(on occurrence: Day) -> Int? {
        year.map { occurrence.year - $0 }
    }

    public var initials: String {
        let letters = name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init)
        return letters.joined().uppercased()
    }
}

public enum ContactsAccess: Equatable, Sendable {
    case notAsked, denied
    /// Only the contacts the owner shared: their birthdays show, the others don't.
    case limited
    case full

    public var canRead: Bool { self == .limited || self == .full }
}

public protocol BirthdayReading: Sendable {
    var access: ContactsAccess { get }
    func birthdays() async throws -> [Birthday]
}

public final class BirthdaySource: BirthdayReading, Sendable {
    // Apple documents CNContactStore as thread-safe.
    nonisolated(unsafe) private let store = CNContactStore()

    public init() {}

    public var access: ContactsAccess {
        switch CNContactStore.authorizationStatus(for: .contacts) {
        case .authorized: .full
        case .limited: .limited
        case .notDetermined: .notAsked
        case .denied, .restricted: .denied
        @unknown default: .denied
        }
    }

    /// Shows the system prompt when not yet asked.
    public func requestAccess() async -> ContactsAccess {
        _ = try? await store.requestAccess(for: .contacts)
        return access
    }

    public func birthdays() async throws -> [Birthday] {
        guard access.canRead else { return [] }
        let store = store
        return try await Task.detached {
            let keys: [CNKeyDescriptor] = [
                CNContactFormatter.descriptorForRequiredKeys(for: .fullName),
                CNContactBirthdayKey as CNKeyDescriptor,
                CNContactThumbnailImageDataKey as CNKeyDescriptor,
            ]
            var found: [Birthday] = []
            try store.enumerateContacts(with: CNContactFetchRequest(keysToFetch: keys)) { contact, _ in
                guard let birthday = contact.birthday, let month = birthday.month, let day = birthday.day else { return }
                let name = CNContactFormatter.string(from: contact, style: .fullName) ?? ""
                guard !name.isEmpty else { return }
                // Contacts stores "no year" as 1604 in some places.
                let year = birthday.year.flatMap { $0 == 1604 || $0 == NSDateComponentUndefined ? nil : $0 }
                found.append(Birthday(
                    contactID: contact.identifier, name: name, month: month, day: day, year: year,
                    thumbnail: contact.thumbnailImageData
                ))
            }
            return found
        }.value
    }
}
