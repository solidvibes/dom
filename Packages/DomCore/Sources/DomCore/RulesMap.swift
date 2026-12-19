import CoreGraphics
import Foundation

/// The Mac's rules map, pure: every folder as a tree in the folder list's order, each with its doors in the order the
/// walk tries them (count and flags), its rule ideas and the folders inside, plus every flag to check. Folders not on
/// disk show only when a door leads into them or below them. The view only draws it.
public struct RulesMap: Equatable, Sendable {
    /// One door: the owner's or a card's.
    public struct Block: Equatable, Sendable, Identifiable {
        public let door: SortingRule
        /// The letters it lets in; `nil` until counted.
        public let count: Int?
        public let flags: [DoorCheck.Flag]

        public var id: String { door.id }
    }

    public struct Node: Equatable, Sendable, Identifiable {
        public let folder: FolderPath
        /// Not on disk and not a topic on the list.
        public let isGone: Bool
        /// A topic on the list not made yet.
        public let isUnmade: Bool
        public let doors: [Block]
        public let ideas: [RuleIdea]
        public let children: [Node]

        public var id: String { RulesMap.key(folder) }

        /// Up to 2 sentences joined with " · ", then "and 3 more"; "No rule · the AI decides" without a door.
        public var rulesLine: String {
            guard !doors.isEmpty else { return "No rule · the AI decides" }
            let shown = SortingRule.joined(doors.prefix(2).map(\.door))
            return doors.count > 2 ? "\(shown) · and \(doors.count - 2) more" : shown
        }

        /// The flags listed under Things to check for this folder's doors: an overlap only on the door that loses it.
        public var toCheck: Int {
            doors.reduce(0) { sum, block in
                sum + block.flags.filter { if case .overlap(_, _, wins: true) = $0 { false } else { true } }.count
            }
        }

        /// "Folder Insurance, in Car, 2 rules: Letters from HKV; Letters that mention 40112993"
        public var spokenLabel: String {
            let place = folder.depth > 1 ? ", in \(FolderPath.display(of: folder.prefix(folder.depth - 1).path))" : ""
            let state = isGone ? ", gone" : isUnmade ? ", not made yet" : ""
            let rules = switch doors.count {
            case 0: "no rule, the AI decides"
            case 1: "1 rule: \(doors[0].door.summary)"
            default: "\(doors.count) rules: \(doors.map(\.door.summary).joined(separator: "; "))"
            }
            return "Folder \(folder.name)\(place)\(state), \(rules)"
        }
    }

    /// A flag to check, on the door it belongs to. An overlap is listed once, on the door that loses it.
    public struct Thing: Equatable, Sendable, Identifiable {
        public let door: SortingRule
        public let flag: DoorCheck.Flag
        public let id: String

        public var message: String { flag.message(for: door) }
    }

    /// The top folders.
    public let nodes: [Node]
    public let things: [Thing]

    /// `doors`: the owner's and the card doors. `folders` as on disk (`DomFolder.folderPaths()`), `unmade` the topics on
    /// the list not made yet (`FolderPlacement.unmadeTopics()`), `itemFolders` the folder of each letter, `results` from
    /// `DoorCheck.checkAll()`.
    public init(
        doors: [SortingRule], ideas: [RuleIdea], folders: [String], unmade: Set<String>, itemFolders: [String],
        results: [String: DoorCheck.Result]
    ) {
        let onDisk = Set(folders.map { $0.lowercased() })
        let listed = Dictionary(unmade.map { ($0.lowercased(), $0) }) { first, _ in first }
        var byFolder: [String: [SortingRule]] = [:]
        var shown: [String: String] = [:]
        for door in doors {
            let folder = door.folder.matched(in: folders)
            byFolder[Self.key(folder), default: []].append(door)
            for depth in 1...folder.depth {
                let above = folder.prefix(depth)
                if !onDisk.contains(Self.key(above)), shown[Self.key(above)] == nil { shown[Self.key(above)] = listed[Self.key(above)] ?? above.path }
            }
        }
        let tree = FolderTree(folders: folders, unmade: Set(shown.values), itemFolders: itemFolders)
        let ideasByFolder = Dictionary(grouping: ideas) { Self.key($0.folder.matched(in: folders)) }

        func node(_ treeNode: FolderTree.Node) -> Node {
            let key = Self.key(treeNode.path)
            let blocks = (byFolder[key] ?? []).sorted(by: SortingRule.ranks).map { door in
                Block(door: door, count: results[door.id]?.count, flags: results[door.id]?.flags ?? [])
            }
            return Node(
                folder: treeNode.path, isGone: !treeNode.isMade && listed[key] == nil, isUnmade: !treeNode.isMade && listed[key] != nil,
                doors: blocks, ideas: ideasByFolder[key] ?? [], children: tree.children(of: treeNode.path).map(node)
            )
        }
        nodes = tree.children(of: nil).map(node)

        var things: [Thing] = []
        func collect(_ node: Node) {
            for block in node.doors {
                for (index, flag) in block.flags.enumerated() {
                    if case .overlap(_, _, wins: true) = flag { continue }
                    things.append(Thing(door: block.door, flag: flag, id: "\(block.id)#\(index)"))
                }
            }
            node.children.forEach(collect)
        }
        nodes.forEach(collect)
        self.things = things
    }

    /// No door on any folder.
    public var isEmpty: Bool {
        func hasDoor(_ node: Node) -> Bool { !node.doors.isEmpty || node.children.contains(where: hasDoor) }
        return !nodes.contains(where: hasDoor)
    }

    /// Every line to draw: from a folder's parent (`nil` for Inbox) to the folder, top down.
    public var links: [(from: String?, to: String)] {
        var links: [(from: String?, to: String)] = []
        func walk(_ level: [Node], from parent: String?) {
            for node in level {
                links.append((parent, node.id))
                walk(node.children, from: node.id)
            }
        }
        walk(nodes, from: nil)
        return links
    }

    /// An elbow line from a box to one of the boxes it leads to: out of the right edge, across at the middle of the gap,
    /// into the left edge. Both ends sit `inset` below the top of their box (or at the middle of a shorter one), so a
    /// line to the first box beside it runs straight.
    public static func elbow(from start: CGRect, to end: CGRect, inset: CGFloat = 22) -> [CGPoint] {
        let fromY = start.minY + min(inset, start.height / 2)
        let toY = end.minY + min(inset, end.height / 2)
        let midX = (start.maxX + end.minX) / 2
        return [CGPoint(x: start.maxX, y: fromY), CGPoint(x: midX, y: fromY), CGPoint(x: midX, y: toY), CGPoint(x: end.minX, y: toY)]
    }

    /// The node for a folder, ignoring case.
    public func node(for folder: FolderPath) -> Node? {
        func find(_ level: [Node]) -> Node? {
            for node in level {
                if node.id == Self.key(folder) { return node }
                if node.folder.contains(folder), let found = find(node.children) { return found }
            }
            return nil
        }
        return find(nodes)
    }

    /// The block for a door id, anywhere in the map.
    public func block(id: String) -> Block? {
        func find(_ level: [Node]) -> Block? {
            for node in level {
                if let block = node.doors.first(where: { $0.id == id }) ?? find(node.children) { return block }
            }
            return nil
        }
        return find(nodes)
    }

    /// The folders from the top down to `folder`, as the map spells them: the path from Inbox to highlight.
    public func path(to folder: FolderPath) -> [FolderPath] {
        (1...folder.depth).compactMap { node(for: folder.prefix($0))?.folder }
    }

    static func key(_ folder: FolderPath) -> String {
        folder.path.lowercased()
    }
}
