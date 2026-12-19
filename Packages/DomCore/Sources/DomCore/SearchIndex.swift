import Foundation

/// Where a search found a document.
public enum SearchMatch: Equatable, Sendable {
    case name
    /// A token with no words typed: every letter it stands for.
    case scope
    case detail(DetailField, String)
    /// A short piece of the document's text around the match.
    case text(String)

    public enum DetailField: Equatable, Sendable {
        case sender, senderFull, type, subject, summary, toDo, paperCopyPlace, label
    }
}

public struct SearchHit: Identifiable, Equatable, Sendable {
    public let item: LibraryItem
    public let match: SearchMatch

    public var id: String { item.id }
}

/// Searches file names, details and the text Dom Sorter wrote to `.dom/text/<id>.txt`, in memory on this device.
/// An update re-reads only text files whose modification date changed; placeholders start downloading.
public struct SearchIndex: Sendable {
    private struct Text: Sendable {
        let modified: Date
        let text: String
    }

    private var items: [LibraryItem] = []
    private var folderPaths: [String] = []
    private var texts: [DocumentID: Text] = [:]

    public init() {}

    public mutating func update(_ library: Library) {
        items = library.items
        folderPaths = library.folderPaths
        var fresh: [DocumentID: Text] = [:]
        for id in items.compactMap(\.details?.id) {
            let url = library.folder.textURL(for: id)
            let placeholder = url.deletingLastPathComponent().appending(path: ".\(url.lastPathComponent).icloud")
            if FileManager.default.fileExists(atPath: placeholder.path(percentEncoded: false)) {
                try? FileManager.default.startDownloadingUbiquitousItem(at: url)
                continue
            }
            guard let modified = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate else { continue }
            if let cached = texts[id], cached.modified == modified {
                fresh[id] = cached
            } else if let data = try? Coordinated.read(url) {
                fresh[id] = Text(modified: modified, text: String(decoding: data, as: UTF8.self))
            }
        }
        texts = fresh
    }

    /// The saved text read in, for counting what the rules fit.
    public func text(for id: DocumentID) -> String? {
        texts[id]?.text
    }

    /// How many saved texts are read in: it grows as iCloud downloads them.
    public var textCount: Int { texts.count }

    /// Every word must be found somewhere in the document; the match shown is the first place the first word is,
    /// in the order name, details, text. Name matches come first, then details, then text; newest first within each.
    /// A token first limits the letters; the words then narrow inside it, and with no words every letter of the token shows.
    public func search(_ query: String, token: SearchToken? = nil, topics: TopicList = .starter, profile: Profile? = nil) -> [SearchHit] {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        let scoped = token.map { $0.items(in: items, folderPaths: folderPaths, topics: topics, profile: profile) } ?? items
        guard let first = words.first else {
            return token == nil ? [] : sorted(scoped.map { SearchHit(item: $0, match: .scope) })
        }
        let hits = scoped.compactMap { item -> SearchHit? in
            let fields = Self.fields(of: item.details)
            let text = item.details.flatMap { texts[$0.id]?.text }
            let all = ([item.fileName] + fields.map(\.1) + [text].compactMap { $0 }).joined(separator: "\n")
            guard words.allSatisfy({ Self.find($0, in: all) != nil }) else { return nil }
            if Self.find(first, in: item.fileName) != nil { return SearchHit(item: item, match: .name) }
            if let (field, value) = fields.first(where: { Self.find(first, in: $0.1) != nil }) {
                return SearchHit(item: item, match: .detail(field, value))
            }
            guard let text, let range = Self.find(first, in: text) else { return nil }
            return SearchHit(item: item, match: .text(Self.snippet(text, around: range)))
        }
        return sorted(hits)
    }

    private func sorted(_ hits: [SearchHit]) -> [SearchHit] {
        hits.sorted { lhs, rhs in
            let (l, r) = (Self.rank(lhs.match), Self.rank(rhs.match))
            if l != r { return l < r }
            switch (lhs.item.day, rhs.item.day) {
            case let (l?, r?) where l != r: return l > r
            case (_?, nil): return true
            case (nil, _?): return false
            default: break
            }
            return lhs.item.fileName.localizedStandardCompare(rhs.item.fileName) == .orderedAscending
        }
    }

    private static func fields(of details: DocumentDetails?) -> [(SearchMatch.DetailField, String)] {
        guard let details else { return [] }
        let all: [(SearchMatch.DetailField, String?)] = [
            (.sender, details.sender), (.senderFull, details.senderFull), (.type, details.type), (.subject, details.subject),
            (.summary, details.summary), (.toDo, details.toDo), (.paperCopyPlace, details.paperCopy?.place),
        ]
        return all.compactMap { field, value in value.map { (field, $0) } } + (details.labels ?? []).map { (.label, $0) }
    }

    private static func find(_ word: String, in text: String) -> Range<String.Index>? {
        text.range(of: word, options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive])
    }

    private static let snippetRadius = 40

    /// About 40 characters on each side, on one line, with "…" where it was cut.
    static func snippet(_ text: String, around range: Range<String.Index>) -> String {
        let start = text.index(range.lowerBound, offsetBy: -snippetRadius, limitedBy: text.startIndex) ?? text.startIndex
        let end = text.index(range.upperBound, offsetBy: snippetRadius, limitedBy: text.endIndex) ?? text.endIndex
        let piece = text[start..<end].split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return (start > text.startIndex ? "…" : "") + piece + (end < text.endIndex ? "…" : "")
    }

    private static func rank(_ match: SearchMatch) -> Int {
        switch match {
        case .name, .scope: 0
        case .detail: 1
        case .text: 2
        }
    }
}
