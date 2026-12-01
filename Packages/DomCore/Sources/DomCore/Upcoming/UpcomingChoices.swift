import Foundation

/// A calendar or reminder list, as the "Show in Upcoming" screen lists it.
public struct UpcomingCalendar: Hashable, Sendable, Identifiable {
    public enum Kind: String, Sendable {
        case events, reminders
    }

    public struct Color: Hashable, Sendable {
        public var red: Double
        public var green: Double
        public var blue: Double

        public init(red: Double, green: Double, blue: Double) {
            self.red = red
            self.green = green
            self.blue = blue
        }
    }

    public var kind: Kind
    public var title: String
    /// The account it belongs to, such as "iCloud" or an email address.
    public var account: String
    public var color: Color?
    public var isSubscribed: Bool
    public var isBirthdays: Bool

    public init(
        kind: Kind, title: String, account: String, color: Color? = nil, isSubscribed: Bool = false, isBirthdays: Bool = false
    ) {
        self.kind = kind
        self.title = title
        self.account = account
        self.color = color
        self.isSubscribed = isSubscribed
        self.isBirthdays = isBirthdays
    }

    /// Account and title: `calendarIdentifier` differs between the iPhone and the Mac, and the choice syncs to both.
    public var id: String { "\(kind.rawValue)/\(account)/\(title)" }

    /// Holidays, subscribed calendars and the Birthdays calendar (Contacts has the birthdays already).
    public var startsHidden: Bool {
        isSubscribed || isBirthdays || Self.holidayWords.contains { title.localizedCaseInsensitiveContains($0) }
    }

    private static let holidayWords = ["holiday", "feiertag", "празни"]
}

/// What Upcoming shows, saved in `.dom/upcoming.json` so every device shows the same.
/// Both hides and shows are kept, so the start-hidden rule applies only to calendars never decided.
public struct UpcomingChoices: Codable, Equatable, Sendable {
    public var schema = 1
    public private(set) var hidden: [String] = []
    public private(set) var shown: [String] = []
    public var birthdays = true

    public init() {}

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schema = try container.decodeIfPresent(Int.self, forKey: .schema) ?? 1
        hidden = try container.decodeIfPresent([String].self, forKey: .hidden) ?? []
        shown = try container.decodeIfPresent([String].self, forKey: .shown) ?? []
        birthdays = try container.decodeIfPresent(Bool.self, forKey: .birthdays) ?? true
    }

    /// The flavor's own list and calendar always show; the other flavor's never do.
    public func shows(_ calendar: UpcomingCalendar, domName: String, otherName: String) -> Bool {
        if calendar.title == otherName { return false }
        if calendar.title == domName { return true }
        if hidden.contains(calendar.id) { return false }
        if shown.contains(calendar.id) { return true }
        return !calendar.startsHidden
    }

    public mutating func set(_ calendar: UpcomingCalendar, shown isShown: Bool) {
        hidden.removeAll { $0 == calendar.id }
        shown.removeAll { $0 == calendar.id }
        if isShown {
            shown = (shown + [calendar.id]).sorted()
        } else {
            hidden = (hidden + [calendar.id]).sorted()
        }
    }

    /// Never chosen, or a file that can't be read: the defaults.
    public static func read(in folder: DomFolder) -> UpcomingChoices {
        let url = folder.upcomingChoicesURL
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return UpcomingChoices() }
        // When two devices saved at once, iCloud's pick stays.
        if let conflicts = NSFileVersion.unresolvedConflictVersionsOfItem(at: url) {
            for conflict in conflicts { conflict.isResolved = true }
        }
        return (try? JSONDecoder().decode(UpcomingChoices.self, from: Coordinated.read(url))) ?? UpcomingChoices()
    }

    public func write(in folder: DomFolder) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try FileManager.default.createDirectory(at: folder.dataFolder, withIntermediateDirectories: true)
        try Coordinated.replace(folder.upcomingChoicesURL, with: try encoder.encode(self))
    }
}
