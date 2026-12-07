import Foundation

/// Where a letter goes by the doors, pure. It walks down from the top: at each level it goes into the folder whose door
/// fits first in rank order (`SortingRule.ranks`); a folder with no door lets the letter through to the doors inside it,
/// ranked by the inner door. Inside a folder only its subfolders' doors are tried, so a deeper door includes its
/// parents'. Where no door fits, the walk stops: the AI picks inside that folder.
public struct DoorWalk: Sendable {
    /// What the model read, for the walk after the model.
    public struct Answer: Equatable, Sendable {
        public var sender: String?
        public var senderFull: String?
        public var addressee: String?
        public var type: String?
        public var amount: Amount?
        public var payment: PaymentMark?
        /// The model's folder: followed one level wherever no door fits.
        public var folder: FolderPath?

        public init(
            sender: String? = nil, senderFull: String? = nil, addressee: String? = nil, type: String? = nil, amount: Amount? = nil,
            payment: PaymentMark? = nil, folder: FolderPath? = nil
        ) {
            self.sender = sender
            self.senderFull = senderFull
            self.addressee = addressee
            self.type = type
            self.amount = amount
            self.payment = payment
            self.folder = folder
        }
    }

    /// Where the walk got to and the doors it passed, top-down.
    public struct Path: Equatable, Sendable {
        /// `nil`: no door fits at the top.
        public var folder: FolderPath?
        public var doors: [SortingRule]
        /// `false` when a door it couldn't decide without the model ranked first at the level where it stopped.
        public var isCertain: Bool

        /// The passed doors' labels top-down, duplicates dropped, at most `LabelRules.maxCount`.
        public var labels: [String] {
            var labels: [String] = []
            for label in doors.flatMap(\.then.labels) where !labels.contains(where: { $0.caseInsensitiveCompare(label) == .orderedSame }) {
                labels.append(label)
            }
            return Array(labels.prefix(LabelRules.maxCount))
        }

        public var paid: Bool { doors.contains(where: \.then.paid) }
        public var reminderOff: Bool { doors.contains(where: \.then.reminderOff) }

        /// The last door's file as-is, only when the walk is certain and that door has a words or number condition.
        public var asIs: SortingRule.Actions.AsIs? {
            guard isCertain, let last = doors.last, last.when.words != nil || last.when.number != nil else { return nil }
            return last.then.asIs
        }

        /// The last card door passed: the letter links its number.
        public var cardDoor: SortingRule? { doors.last(where: \.isCardDoor) }
    }

    public enum Mode: Sendable {
        /// Only what is certain: a door that needs the model, ranked first, stops the walk.
        case certain
        /// The iPhone's first guess: a sender or addressee printed in the head counts as fitting.
        case guess
    }

    /// Owner's and card doors whose top folder is on disk.
    public let doors: [SortingRule]

    public init(rules: SortingRules, cardDoors: [SortingRule] = [], folders: [String]) {
        doors = (rules.rules + cardDoors).filter { $0.isTopOnDisk(folders) }
    }

    /// Before the model, on the letter's text. `number` is the known number the letter labels.
    public func walk(text: String, number: NumberSlot?, mode: Mode = .certain) -> Path {
        walk(pick: nil) { $0.fit(text: text, number: number, guess: mode == .guess) }
    }

    /// After the model: every door is decided, and where no door fits the model's folder is followed one level, unless
    /// that folder has doors of its own (none of which fit), so a deeper door always includes its parents'.
    public func walk(text: String, number: NumberSlot?, answer: Answer) -> Path {
        walk(pick: answer.folder) { $0.fit(text: text, number: number, answer: answer) }
    }

    private func walk(pick: FolderPath?, fit: (SortingRule) -> SortingRule.Fit) -> Path {
        var path = Path(folder: nil, doors: [], isCertain: true)
        while (path.folder?.depth ?? 0) < FolderPath.maxDepth {
            let depth = (path.folder?.depth ?? 0) + 1
            let open = candidates(inside: path.folder, fit: fit).sorted { SortingRule.ranks($0.door, before: $1.door) }
            if let first = open.first {
                if first.fit == .unknown {
                    path.isCertain = false
                    return path
                }
                path.folder = first.door.folder.prefix(depth)
                if first.door.folder.depth == depth { path.doors.append(first.door) }
            } else if let pick, pick.depth >= depth, path.folder.map({ $0.contains(pick) }) ?? true, !hasOwnDoor(pick.prefix(depth)) {
                path.folder = pick.prefix(depth)
            } else {
                return path
            }
        }
        return path
    }

    /// A folder with doors of its own lets a letter in only through one of them, also when the model picks it.
    private func hasOwnDoor(_ folder: FolderPath) -> Bool {
        doors.contains { $0.folder.depth == folder.depth && Self.key($0.folder) == Self.key(folder) }
    }

    /// The doors that let the letter into the folders one level inside `folder` (the top level for `nil`) and don't
    /// fit `no`: a folder's own doors, or for a folder with no door, the doors that let it into the folders inside it.
    private func candidates(inside folder: FolderPath?, fit: (SortingRule) -> SortingRule.Fit) -> [(door: SortingRule, fit: SortingRule.Fit)] {
        let depth = (folder?.depth ?? 0) + 1
        let below = doors.filter { door in door.folder.depth >= depth && (folder?.contains(door.folder) ?? true) }
        var children: [String: FolderPath] = [:]
        for door in below {
            let child = door.folder.prefix(depth)
            children[Self.key(child)] = children[Self.key(child)] ?? child
        }
        return children.values.flatMap { child -> [(door: SortingRule, fit: SortingRule.Fit)] in
            let own = below.filter { $0.folder.depth == depth && Self.key($0.folder) == Self.key(child) }
            if own.isEmpty { return candidates(inside: child, fit: fit) }
            return own.compactMap { door in
                let found = fit(door)
                return found == .no ? nil : (door, found)
            }
        }
    }

    private static func key(_ folder: FolderPath) -> String {
        folder.path.lowercased()
    }
}
