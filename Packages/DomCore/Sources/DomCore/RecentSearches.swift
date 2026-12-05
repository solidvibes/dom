import Foundation

/// One remembered search: words, a token, or a token with words. Stored as `text:<words>`, `topic:<name>`,
/// `sender:<name>` or `topic:<name>|<words>`.
public struct RecentSearch: Hashable, Sendable {
    public let token: SearchToken?
    public let words: String

    /// `nil` for a search with neither a token nor words.
    public init?(token: SearchToken?, words: String) {
        let words = words.split(whereSeparator: \.isWhitespace).joined(separator: " ").replacingOccurrences(of: "|", with: " ")
        guard token != nil || !words.isEmpty else { return nil }
        self.token = token
        self.words = words
    }

    public init?(stored: String) {
        if stored.hasPrefix("text:") {
            self.init(token: nil, words: String(stored.dropFirst("text:".count)))
            return
        }
        let parts = stored.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false)
        guard let token = SearchToken(stored: String(parts[0])) else { return nil }
        self.init(token: token, words: parts.count > 1 ? String(parts[1]) : "")
    }

    public var stored: String {
        guard let token else { return "text:\(words)" }
        return words.isEmpty ? token.stored : "\(token.stored)|\(words)"
    }
}

/// The last 8 searches on this device, newest first; the same search once, ignoring case.
public struct RecentSearches: Equatable, Sendable {
    public static let count = 8

    public private(set) var searches: [RecentSearch]

    public init(stored: [String] = []) {
        searches = []
        for entry in stored.reversed() {
            if let search = RecentSearch(stored: entry) { remember(search) }
        }
    }

    public var stored: [String] { searches.map(\.stored) }

    public mutating func remember(_ search: RecentSearch) {
        searches = Array(([search] + searches.filter { !$0.isSame(as: search) }).prefix(Self.count))
    }

    public mutating func remove(_ search: RecentSearch) {
        searches.removeAll { $0.isSame(as: search) }
    }

    public mutating func clear() {
        searches = []
    }

    /// Without the searches whose token matches nothing any more.
    public func pruned(keeping isUseful: (SearchToken) -> Bool) -> RecentSearches {
        var pruned = self
        pruned.searches = searches.filter { $0.token.map(isUseful) ?? true }
        return pruned
    }
}

extension RecentSearch {
    fileprivate func isSame(as other: RecentSearch) -> Bool {
        stored.caseInsensitiveCompare(other.stored) == .orderedSame
    }
}
