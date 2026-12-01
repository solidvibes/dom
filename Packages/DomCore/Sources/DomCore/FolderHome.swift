import Foundation

/// What a folder holds now, worked out from its letters' facts: tiles grouped by thing, the deadlines coming up and
/// the replacements to check. A top folder includes its subfolders; a subfolder only its own tree.
public struct FolderHome: Equatable, Sendable {
    public struct Row: Equatable, Sendable {
        public let label: String
        public let value: FactValue
    }

    /// Where the letter behind a tile comes from: "From Kestrel · Insurance policy, Nov 2026 · replaces 2025".
    public struct Source: Equatable, Sendable {
        public let sender: String?
        public let type: String?
        public let date: Day
        /// The date of the letter this one replaces.
        public let replaces: Day?
    }

    public struct Tile: Identifiable, Equatable, Sendable {
        public let id: DocumentID
        public let kind: FactKind
        /// "Car insurance", else the kind's label.
        public let heading: String
        /// The insurer, landlord, plate or what.
        public let provider: String?
        /// Up to 3 rows from the kind's table, then the deadline row ("Cancel by", "Next due", "Expires").
        public let rows: [Row]
        public let extra: [ExtraFact]
        public let source: Source
    }

    public struct Group: Identifiable, Equatable, Sendable {
        /// The normalised thing; empty for letters without one.
        public let id: String
        /// The thing as the newest letter spells it, else the folder's name.
        public let title: String
        /// "Work › Norvik GmbH" when every letter sits in one subfolder that is not a topic.
        public let subfolder: String?
        public let tiles: [Tile]
    }

    public struct ComingUp: Identifiable, Equatable, Sendable {
        public let id: DocumentID
        public let deadline: Deadline
    }

    /// A suggestion still to answer: does `letter` replace `old`?
    public struct ToCheck: Identifiable, Equatable, Sendable {
        public let letter: DocumentDetails
        public let old: DocumentDetails

        public var id: DocumentID { letter.id }
    }

    public let path: String
    public let groups: [Group]
    public let comingUp: [ComingUp]
    public let toCheck: [ToCheck]
    /// Read folder again asks for these: every letter in the tree, but none still being read for the first time or
    /// with a full Read again waiting.
    public let lettersToReadAgain: [DocumentID]
    /// Letters in the tree Dom Sorter still has to read again for facts.
    public let readingAgain: Int

    /// How many letters the tiles come from.
    public var letterCount: Int { groups.reduce(0) { $0 + $1.tiles.count } }
    public var isEmpty: Bool { groups.isEmpty && toCheck.isEmpty }

    /// `items` is every item in the library (Inbox included, for replacements).
    public init(path: String, items: [LibraryItem], topics: TopicList, today: Day) {
        self.path = path
        let library = Replacement.library(items)
        let tree = library.filter { $0.folder == path || $0.folder.hasPrefix(path + FolderPath.separator) }
        let current = tree.filter { Replacement.isCurrent($0, among: library) }

        let folderName = FolderPath(path: path)?.name ?? path
        var byThing: [String: [DocumentDetails]] = [:]
        for details in current {
            byThing[Replacement.normalised(details.facts?.thing), default: []].append(details)
        }
        groups = byThing
            .map { id, letters in
                let newest = letters.max { $0.letterDay < $1.letterDay }!
                let tiles = letters
                    .sorted { a, b in
                        let (ka, kb) = (Self.kindOrder(a), Self.kindOrder(b))
                        return ka != kb ? ka < kb : a.letterDay > b.letterDay
                    }
                    .map { Self.tile($0, library: library, today: today) }
                return Group(
                    id: id,
                    title: id.isEmpty ? folderName : newest.facts?.thing ?? folderName,
                    subfolder: Self.subfolder(of: letters, below: path, topics: topics),
                    tiles: tiles
                )
            }
            .sorted { a, b in
                a.id.isEmpty != b.id.isEmpty ? a.id.isEmpty : a.title.localizedStandardCompare(b.title) == .orderedAscending
            }

        comingUp = current
            .compactMap { details in details.facts.flatMap { Deadline.next(for: $0, today: today) }.map { ComingUp(id: details.id, deadline: $0) } }
            .sorted { ($0.deadline.day, $0.deadline.title) < ($1.deadline.day, $1.deadline.title) }

        toCheck = tree
            .compactMap { letter in Replacement.suggestion(for: letter, among: library).map { ToCheck(letter: letter, old: $0) } }
            .sorted { $0.letter.letterDay > $1.letter.letterDay }

        lettersToReadAgain = tree
            .filter { $0.state != .reading && $0.readAgain == nil }
            .map(\.id)
        readingAgain = tree.count { $0.readFactsAgain != nil }
    }

    private static func kindOrder(_ details: DocumentDetails) -> Int {
        details.facts.flatMap { FactKind.allCases.firstIndex(of: $0.kind) } ?? 0
    }

    static func tile(_ details: DocumentDetails, library: [DocumentDetails], today: Day) -> Tile {
        let facts = details.facts!
        var rows = facts.kind.fields
            .filter(\.onTile)
            .compactMap { field in facts[field.key].map { Row(label: field.label, value: $0) } }
            .prefix(3)
            .map(\.self)
        if let deadline = Deadline.next(for: facts, today: today) {
            rows.append(Row(label: deadlineLabel(facts.kind), value: .day(deadline.day)))
        }
        let replaced = details.replaces.flatMap { id in library.first { $0.id == id } }
        return Tile(
            id: details.id,
            kind: facts.kind,
            heading: facts.heading,
            provider: facts.provider,
            rows: rows,
            extra: facts.extra,
            source: Source(sender: details.sender, type: details.type, date: details.letterDay, replaces: replaced?.letterDay)
        )
    }

    private static func deadlineLabel(_ kind: FactKind) -> String {
        switch kind {
        case .checkDue: "Next due"
        case .expires: "Expires"
        case .insurance, .contract, .lease, .vehicle: "Cancel by"
        }
    }

    /// The display path of the one subfolder below `path` holding every letter, when it is not a topic (an
    /// employer under Work, an old sender folder, a folder made in Finder). Topic subfolders get none.
    static func subfolder(of letters: [DocumentDetails], below path: String, topics: TopicList) -> String? {
        guard let parent = FolderPath(path: path) else { return nil }
        let children = Set(letters.map { details -> String? in
            guard details.folder.hasPrefix(path + FolderPath.separator) else { return nil }
            return FolderPath(path: details.folder)?.components[parent.depth]
        })
        guard children.count == 1, let child = children.first!, let subfolder = parent.appending(child) else { return nil }
        let isTopic = topics.topics(in: parent)?.contains { $0.caseInsensitiveCompare(child) == .orderedSame } ?? false
        return isTopic ? nil : subfolder.display
    }
}
