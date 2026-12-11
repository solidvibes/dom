import Foundation

/// The Mac's sorting scheme, pure: the doors laid out by the folders they lead to, level by level, in the order the
/// walk tries them, with each door's count and flags and every flag to check. The view only draws it.
public struct DoorScheme: Equatable, Sendable {
    /// One door: the owner's, a card's or a suggested one.
    public struct Block: Equatable, Sendable, Identifiable {
        public let door: SortingRule
        /// 1-based, in the order the level shows its doors.
        public let position: Int
        /// The letters it lets in, or for a suggested door the letters that agree; `nil` until counted.
        public let count: Int?
        public let flags: [DoorCheck.Flag]

        public var id: String { door.id }
        public var isSuggested: Bool { door.source == .idea }
    }

    /// A folder at a level with its doors (none: it lets letters through to the doors inside it) and the level inside.
    public struct Branch: Equatable, Sendable, Identifiable {
        public let folder: FolderPath
        public let doors: [Block]
        /// `nil` when no folder inside it has a door.
        public let inside: Level?
        /// Not on disk and not a topic on the list.
        public let isGone: Bool
        /// It has folders inside (on disk or on the list) that a new door can lead to.
        public let canAdd: Bool

        public var id: String { DoorScheme.key(folder) }
    }

    /// The folders one level inside `parent` (the top folders for `nil`).
    public struct Level: Equatable, Sendable {
        public let parent: FolderPath?
        /// 1 for the top folders.
        public let depth: Int
        /// Folders with a door at or below them, the one whose first door the walk tries first at the top.
        public let branches: [Branch]
        /// Folders with no door at or below them, by name; the scheme folds them into "6 more folders".
        public let folded: [Branch]
        public let doorCount: Int
    }

    /// A flag to check, on the door it belongs to. An overlap is listed once, on the door that loses it.
    public struct Thing: Equatable, Sendable, Identifiable {
        public let door: SortingRule
        public let flag: DoorCheck.Flag
        public let id: String

        public var message: String { flag.message(for: door) }
    }

    public let root: Level
    public let things: [Thing]

    /// `doors`: the owner's and the card doors. `folders` as on disk (`DomFolder.folderPaths()`), `unmade` the topics on
    /// the list not made yet (`FolderPlacement.unmadeTopics()`), `results` from `DoorCheck.checkAll()`.
    public init(doors: [SortingRule], ideas: [RuleIdea], folders: [String], unmade: Set<String>, results: [String: DoorCheck.Result]) {
        let blocks = doors + ideas.map { idea in
            var door = idea.rule
            door.id = "idea:\(idea.id)"
            return door
        }
        let agree = Dictionary(ideas.map { ("idea:\($0.id)", $0.count) }) { first, _ in first }
        let builder = Builder(doors: blocks, folders: folders, unmade: unmade, results: results, agree: agree)
        root = builder.level(inside: nil)
        var things: [Thing] = []
        func collect(_ level: Level) {
            for branch in level.branches {
                for block in branch.doors {
                    for (index, flag) in block.flags.enumerated() {
                        if case .overlap(_, _, wins: true) = flag { continue }
                        things.append(Thing(door: block.door, flag: flag, id: "\(block.id)#\(index)"))
                    }
                }
                branch.inside.map(collect)
            }
        }
        collect(root)
        self.things = things
    }

    /// No door at all, the owner's, a card's or suggested.
    public var isEmpty: Bool { root.branches.isEmpty }

    /// The block for a door id, anywhere in the scheme.
    public func block(id: String) -> Block? {
        func find(_ level: Level) -> Block? {
            for branch in level.branches {
                if let block = branch.doors.first(where: { $0.id == id }) { return block }
                if let block = branch.inside.flatMap(find) { return block }
            }
            return nil
        }
        return find(root)
    }

    static func key(_ folder: FolderPath) -> String {
        folder.path.lowercased()
    }

    private struct Builder {
        let doors: [SortingRule]
        let results: [String: DoorCheck.Result]
        /// A suggested door's letters that agree, by id.
        let agree: [String: Int]
        /// Every folder the scheme can show, by key: on disk, on the list, or a door's folder and those above it.
        let known: [String: FolderPath]
        /// On disk or on the list.
        let places: Set<String>

        init(doors: [SortingRule], folders: [String], unmade: Set<String>, results: [String: DoorCheck.Result], agree: [String: Int]) {
            self.doors = doors
            self.results = results
            self.agree = agree
            let real = (folders + unmade).compactMap(FolderPath.init(path:))
            places = Set(real.map(DoorScheme.key))
            var known: [String: FolderPath] = [:]
            for folder in real { known[DoorScheme.key(folder)] = folder }
            for door in doors {
                let folder = door.folder.matched(in: folders)
                for depth in 1...folder.depth where known[DoorScheme.key(folder.prefix(depth))] == nil {
                    known[DoorScheme.key(folder.prefix(depth))] = folder.prefix(depth)
                }
            }
            self.known = known
        }

        func level(inside parent: FolderPath?) -> Level {
            let depth = (parent?.depth ?? 0) + 1
            let kids = children(of: parent, among: Array(known.values))
            var shown: [(branch: (FolderPath, [SortingRule], Bool), first: SortingRule)] = []
            var folded: [Branch] = []
            for kid in kids {
                let own = doors.filter { DoorScheme.key($0.folder) == DoorScheme.key(kid) }.sorted(by: Self.order)
                let below = doors.contains { $0.folder.depth > kid.depth && kid.contains($0.folder) }
                if let first = own.first ?? (below ? firstInside(kid) : nil) {
                    shown.append(((kid, own, below), first))
                } else {
                    folded.append(branch(kid, blocks: [], inside: nil))
                }
            }
            shown.sort { Self.order($0.first, $1.first) }
            var position = 0
            let branches = shown.map { entry -> Branch in
                let (folder, own, below) = entry.branch
                let blocks = own.map { door -> Block in
                    position += 1
                    if door.source == .idea { return Block(door: door, position: position, count: agree[door.id], flags: []) }
                    let result = results[door.id]
                    return Block(door: door, position: position, count: result?.count, flags: result?.flags ?? [])
                }
                return branch(folder, blocks: blocks, inside: below ? level(inside: folder) : nil)
            }
            return Level(parent: parent, depth: depth, branches: branches, folded: folded.sorted { Self.byName($0.folder, $1.folder) }, doorCount: position)
        }

        private func branch(_ folder: FolderPath, blocks: [Block], inside: Level?) -> Branch {
            let canAdd = folder.depth < FolderPath.maxDepth
                && !children(of: folder, among: known.values.filter { places.contains(DoorScheme.key($0)) }).isEmpty
            return Branch(folder: folder, doors: blocks, inside: inside, isGone: !places.contains(DoorScheme.key(folder)), canAdd: canAdd)
        }

        /// The door the walk tries first among those that let a letter into a folder with no door: the first of the
        /// doors one level inside it, through folders with no door.
        private func firstInside(_ folder: FolderPath) -> SortingRule? {
            children(of: folder, among: Array(known.values)).compactMap { kid in
                doors.filter { DoorScheme.key($0.folder) == DoorScheme.key(kid) }.sorted(by: Self.order).first ?? firstInside(kid)
            }
            .sorted(by: Self.order)
            .first
        }

        private func children(of parent: FolderPath?, among folders: [FolderPath]) -> [FolderPath] {
            folders.filter { $0.depth == (parent?.depth ?? 0) + 1 && (parent?.contains($0) ?? true) }.sorted(by: Self.byName)
        }

        /// The walk's rank, suggested doors after real ones.
        static func order(_ a: SortingRule, _ b: SortingRule) -> Bool {
            let aIdea = a.source == .idea, bIdea = b.source == .idea
            return aIdea != bIdea ? !aIdea : SortingRule.ranks(a, before: b)
        }

        static func byName(_ a: FolderPath, _ b: FolderPath) -> Bool {
            a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }
}
