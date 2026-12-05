import Foundation

/// A category picked in the search field: every letter of a topic (in any area), from one sender, or behind one group
/// of the Me profile. Stored as `topic:<name>`, `sender:<name>` or `me:<kind>`.
public enum SearchToken: Hashable, Identifiable, Sendable {
    case topic(String)
    case sender(String)
    case me(ProfileEntry.Kind)

    public var id: String { stored }

    public var name: String {
        switch self {
        case .topic(let name), .sender(let name): name
        case .me(let kind): kind.groupName
        }
    }

    public var stored: String {
        switch self {
        case .topic(let name): "topic:\(name)"
        case .sender(let name): "sender:\(name)"
        case .me(let kind): "me:\(kind.rawValue)"
        }
    }

    public init?(stored: String) {
        let parts = stored.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[1].isEmpty else { return nil }
        switch parts[0] {
        case "topic": self = .topic(String(parts[1]))
        case "sender": self = .sender(String(parts[1]))
        case "me":
            guard let kind = ProfileEntry.Kind(rawValue: String(parts[1])) else { return nil }
            self = .me(kind)
        default: return nil
        }
    }

    /// The letters this token stands for. A topic is every place from `TopicList.places(in:)` with that name, a
    /// subfolder of it included; a sender is `details.sender`, ignoring case; a Me group is every letter behind its entries.
    public func items(in items: [LibraryItem], folderPaths: [String], topics: TopicList, profile: Profile? = nil) -> [LibraryItem] {
        switch self {
        case .topic(let name):
            let places = topics.topicPlaces(in: folderPaths).filter { $0.name.caseInsensitiveCompare(name) == .orderedSame }.map(\.path)
            return items.filter { item in
                places.contains { item.folder.caseInsensitiveCompare($0) == .orderedSame || item.folder.lowercased().hasPrefix($0.lowercased() + FolderPath.separator) }
            }
        case .sender(let name):
            return items.filter { $0.details?.sender?.caseInsensitiveCompare(name) == .orderedSame }
        case .me(let kind):
            let letters = Set((profile?.entries ?? []).filter { $0.kind == kind }.flatMap(\.letters))
            return items.filter { $0.details.map { letters.contains($0.id) } ?? false }
        }
    }
}

extension TopicList {
    /// The places that are topics: depth 2 outside the employer area (`Car/Insurance`), depth 3 inside it
    /// (`Work/Norvik GmbH/Payroll`). Not an area, not an employer folder.
    public func topicPlaces(in folders: [String]) -> [FolderPath] {
        places(in: folders).filter { $0.depth > 1 && topics(in: $0.prefix($0.depth - 1)) != nil }
    }
}
