import Foundation

public struct SearchSuggestion: Identifiable, Hashable, Sendable {
    public enum Kind: Int, Sendable {
        case me, topic, folder, label, sender
    }

    public enum Action: Hashable, Sendable {
        case token(SearchToken)
        case folder(String)
        case label(String)
    }

    public let kind: Kind
    /// The topic, label, sender or Me group name; a folder's stored path.
    public let title: String
    /// The areas a topic's letters are in, in folder order.
    public let areas: [String]
    public let count: Int
    public let action: Action

    public var id: String { "\(kind):\(title)" }
}

/// What to offer while typing: topics, folders, labels and senders whose name starts with the last typed word.
public enum SearchSuggestions {
    public static let maxCount = 8
    public static let maxPerKind = 3

    /// Me suggestions match the whole query, the other kinds its last word.
    public static func suggest(query: String, library: Library, topics: TopicList, profile: Profile? = nil) -> [SearchSuggestion] {
        guard let word = query.split(whereSeparator: \.isWhitespace).last.map(String.init) else { return [] }
        let all = meSuggestions(query, profile) + topicSuggestions(word, library, topics) + folderSuggestions(word, library, topics)
            + labelSuggestions(word, library) + senderSuggestions(word, library)
        let ordered = Dictionary(grouping: all, by: \.kind).sorted { $0.key.rawValue < $1.key.rawValue }.flatMap { kind, group in
            if kind == .me { return Array(group.prefix(maxPerKind)) }
            let sorted = group.sorted { lhs, rhs in
                let (l, r) = (isExact(lhs, word), isExact(rhs, word))
                if l != r { return l }
                if lhs.count != rhs.count { return lhs.count > rhs.count }
                return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
            }
            return Array(sorted.prefix(maxPerKind))
        }
        return Array(ordered.prefix(maxCount))
    }

    /// Whether the token still stands for something: a letter, or for Me an entry.
    public static func hasLetters(_ token: SearchToken, library: Library, topics: TopicList, profile: Profile? = nil) -> Bool {
        if case .me(let kind) = token { return profile?.entries.contains { $0.kind == kind } ?? false }
        return !token.items(in: library.items, folderPaths: library.folderPaths, topics: topics).isEmpty
    }

    private static func meSuggestions(_ query: String, _ profile: Profile?) -> [SearchSuggestion] {
        guard let profile else { return [] }
        let found = profile.entries(matching: query)
        return ProfileEntry.Kind.allCases.compactMap { kind in
            let count = found.filter { $0.kind == kind }.count
            return count == 0 ? nil : SearchSuggestion(kind: .me, title: kind.groupName, areas: [], count: count, action: .token(.me(kind)))
        }
    }

    private static func isExact(_ suggestion: SearchSuggestion, _ word: String) -> Bool {
        let name = suggestion.kind == .folder ? FolderPath(path: suggestion.title)?.name ?? suggestion.title : suggestion.title
        return SearchSynonyms.fold(name) == SearchSynonyms.fold(word)
    }

    private static func topicSuggestions(_ word: String, _ library: Library, _ topics: TopicList) -> [SearchSuggestion] {
        let places = topics.topicPlaces(in: library.folderPaths)
        var names: [String] = []
        for place in places where !names.contains(where: { $0.caseInsensitiveCompare(place.name) == .orderedSame }) {
            names.append(place.name)
        }
        return names.compactMap { name in
            guard SearchSynonyms.matches(word: word, canonical: name) else { return nil }
            let own = places.filter { $0.name.caseInsensitiveCompare(name) == .orderedSame }
            var areas: [String] = []
            var count = 0
            for place in own {
                let found = library.items(under: place.path).count
                count += found
                if found > 0, !areas.contains(place.top) { areas.append(place.top) }
            }
            guard count > 0 else { return nil }
            return SearchSuggestion(kind: .topic, title: name, areas: areas, count: count, action: .token(.topic(name)))
        }
    }

    private static func folderSuggestions(_ word: String, _ library: Library, _ topics: TopicList) -> [SearchSuggestion] {
        let topicPaths = Set(topics.topicPlaces(in: library.folderPaths).map { $0.path.lowercased() })
        return library.folderPaths.compactMap { path in
            guard let folder = FolderPath(path: path), !topicPaths.contains(folder.path.lowercased()),
                  startsAWord(word, in: folder.name)
            else { return nil }
            return SearchSuggestion(
                kind: .folder, title: path, areas: [], count: library.items(under: path).count, action: .folder(path)
            )
        }
    }

    private static func labelSuggestions(_ word: String, _ library: Library) -> [SearchSuggestion] {
        library.labelsInUse.filter { startsAWord(word, in: $0.name) }.map {
            SearchSuggestion(kind: .label, title: $0.name, areas: [], count: $0.count, action: .label($0.name))
        }
    }

    private static func senderSuggestions(_ word: String, _ library: Library) -> [SearchSuggestion] {
        var counts: [(name: String, count: Int)] = []
        for sender in library.items.compactMap({ $0.details?.sender }) where !sender.isEmpty {
            if let index = counts.firstIndex(where: { $0.name.caseInsensitiveCompare(sender) == .orderedSame }) {
                counts[index].count += 1
            } else {
                counts.append((sender, 1))
            }
        }
        return counts.filter { startsAWord(word, in: $0.name) }.map {
            SearchSuggestion(kind: .sender, title: $0.name, areas: [], count: $0.count, action: .token(.sender($0.name)))
        }
    }

    private static func startsAWord(_ word: String, in name: String) -> Bool {
        let word = SearchSynonyms.fold(word)
        return SearchSynonyms.words(of: name).contains { $0.hasPrefix(word) }
    }
}
