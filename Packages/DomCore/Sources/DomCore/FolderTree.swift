import Foundation

/// The folders a letter can go into, as a tree the picker opens in place. Pure: it decides nothing on disk.
public struct FolderTree: Sendable {
    public struct Node: Equatable, Identifiable, Sendable {
        public let path: FolderPath
        /// On disk. A list topic not made yet, or a folder typed in the picker, is made when a letter is filed into it.
        public let isMade: Bool
        /// Letters in it and in the folders below.
        public let count: Int
        public let hasChildren: Bool

        public var id: String { path.path }

        /// A new folder can go inside: on disk and not yet 3 levels deep.
        public var canHoldNew: Bool { isMade && path.depth < FolderPath.maxDepth }
    }

    public enum Row: Equatable, Identifiable, Sendable {
        case folder(Node, isOpen: Bool, isExpandable: Bool)
        /// "New folder in Car", the last row of an open folder.
        case newFolder(in: FolderPath)

        public var id: String {
            switch self {
            case .folder(let node, _, _): node.id
            case .newFolder(let parent): parent.path + "/\u{0}new"
            }
        }
    }

    /// Every folder, each followed by its subfolders.
    public let nodes: [Node]
    private let children: [String: [Node]]

    /// `folders` as on disk, `unmade` the paths not made yet, `itemFolders` the folder of each letter.
    public init(folders: [String], unmade: Set<String>, itemFolders: [String]) {
        var counts: [String: Int] = [:]
        for folder in itemFolders {
            let parts = folder.components(separatedBy: FolderPath.separator)
            for depth in 1...max(1, parts.count) {
                counts[parts.prefix(depth).joined(separator: FolderPath.separator), default: 0] += 1
            }
        }
        let entries = (folders.map { ($0, true) } + unmade.subtracting(folders).map { ($0, false) })
            .compactMap { entry in FolderPath(path: entry.0).map { (path: $0, isMade: entry.1) } }
            .sorted { lhs, rhs in
                for (l, r) in zip(lhs.path.components, rhs.path.components) where l != r {
                    return l.localizedStandardCompare(r) == .orderedAscending
                }
                return lhs.path.depth < rhs.path.depth
            }
        let parents = Set(entries.map { $0.path.components.dropLast().joined(separator: FolderPath.separator) })
        nodes = entries.map {
            Node(path: $0.path, isMade: $0.isMade, count: counts[$0.path.path] ?? 0, hasChildren: parents.contains($0.path.path))
        }
        children = Dictionary(grouping: nodes) { $0.path.components.dropLast().joined(separator: FolderPath.separator) }
    }

    /// The visible rows when the folders in `open` are open. With `allowsNew`, an open folder that can hold one
    /// ends with its New folder row, and is expandable even when empty.
    public func rows(open: Set<String>, allowsNew: Bool) -> [Row] {
        var rows: [Row] = []
        func add(_ level: [Node]) {
            for node in level {
                let isExpandable = node.hasChildren || (allowsNew && node.canHoldNew)
                let isOpen = isExpandable && open.contains(node.id)
                rows.append(.folder(node, isOpen: isOpen, isExpandable: isExpandable))
                guard isOpen else { continue }
                add(children[node.id] ?? [])
                if allowsNew, node.canHoldNew { rows.append(.newFolder(in: node.path)) }
            }
        }
        add(children[""] ?? [])
        return rows
    }

    /// The folders one level inside `parent` (the top folders for `nil`), on disk and on the list.
    public func children(of parent: FolderPath?) -> [Node] {
        let key = parent?.path.lowercased() ?? ""
        return nodes.filter { node in
            node.path.depth == (parent?.depth ?? 0) + 1 && node.path.components.dropLast().joined(separator: FolderPath.separator).lowercased() == key
        }
    }

    /// The folders to start open so these paths show: every folder above each of them.
    public static func ancestors(of paths: [FolderPath]) -> Set<String> {
        Set(paths.flatMap { path in (1..<max(1, path.depth)).map { path.prefix($0).path } })
    }

    /// Every folder whose full path has all the words typed, in tree order.
    public func found(_ query: String) -> [Node] {
        let words = Self.words(query)
        guard !words.isEmpty else { return [] }
        return nodes.filter { node in
            let path = Self.words(node.path.path).joined(separator: " ")
            return words.allSatisfy { path.contains($0) }
        }
    }

    /// Case and accents folded; anything not a letter or digit splits words.
    public static func words(_ text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
    }
}
