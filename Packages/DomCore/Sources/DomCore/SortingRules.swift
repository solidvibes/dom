import CryptoKit
import Foundation

/// One of the owner's rules: letters from (or to) a name go to a folder. A rule only sets the suggestion.
public struct SortingRule: Equatable, Hashable, Sendable, Identifiable {
    public enum Kind: String, Sendable, CaseIterable {
        case from, to
    }

    public static let maxNameLength = 60

    public var id: String
    public var kind: Kind
    /// Cleaned: control characters out, runs of whitespace one space, at most 60 characters.
    public var name: String
    public var folder: FolderPath

    public init(id: String = UUID().uuidString, kind: Kind, name: String, folder: FolderPath) {
        self.id = id
        self.kind = kind
        self.name = Self.cleanName(name)
        self.folder = folder
    }

    public static func cleanName(_ name: String) -> String {
        let scalars = name.unicodeScalars.map { CharacterSet.controlCharacters.contains($0) ? " " : $0 }
        let collapsed = String(String.UnicodeScalarView(scalars)).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return String(collapsed.prefix(maxNameLength)).trimmingCharacters(in: .whitespaces)
    }

    /// Whether the rule's words appear as a run of whole words in `text`, ignoring case and accents. One way only:
    /// "HKV" fits "HKV Versicherungen"; "HKV Versicherungen" doesn't fit "HKV". A name with fewer than 2 letters or
    /// digits never fits. A To rule's name loses a trailing legal form first: "Example Ventures UG" fits "Example
    /// Ventures". From rules stay exact.
    public func fits(_ text: String?) -> Bool {
        guard let text else { return false }
        let words = Self.words(kind == .to ? LegalForm.strip(name) : name)
        guard words.joined().count >= 2 else { return false }
        let target = Self.words(text)
        guard target.count >= words.count else { return false }
        return (0...(target.count - words.count)).contains { Array(target[$0..<($0 + words.count)]) == words }
    }

    /// Whether the rule's top folder is on disk; a rule whose top folder is gone is skipped.
    public func isTopOnDisk(_ folders: [String]) -> Bool {
        folders.compactMap(FolderPath.init(path:)).contains { $0.depth == 1 && $0.top.caseInsensitiveCompare(folder.top) == .orderedSame }
    }

    /// Case and accents folded; anything not a letter or digit splits words.
    static func words(_ text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
    }
}

/// The owner's rules, in order: the first that fits sets the suggestion.
public struct SortingRules: Equatable, Sendable {
    public var rules: [SortingRule]

    public init(rules: [SortingRule] = []) {
        self.rules = rules
    }

    /// The first rule that fits whose top folder is on disk. From rules look at the sender and the full sender,
    /// To rules at the addressee. `folders` come from `DomFolder.folderPaths()`.
    public func firstMatch(sender: String?, senderFull: String?, addressee: String?, folders: [String]) -> SortingRule? {
        rules.first { rule in
            guard rule.isTopOnDisk(folders) else { return false }
            switch rule.kind {
            case .from: return rule.fits(sender) || rule.fits(senderFull)
            case .to: return rule.fits(addressee)
            }
        }
    }

    /// Before the Mac reads a letter: the first rule whose name is in the letter's head (`LetterHead`) and whose top
    /// folder is on disk. From and To rules alike, since only the Mac's reading tells the sender from the addressee.
    public func firstMatch(letterHead: String, folders: [String]) -> SortingRule? {
        rules.first { $0.isTopOnDisk(folders) && $0.fits(letterHead) }
    }

    /// That sender's From rule: one whose name is the sender, ignoring case and accents.
    public func fromRule(forSender sender: String) -> SortingRule? {
        let words = SortingRule.words(sender)
        return rules.first { $0.kind == .from && SortingRule.words($0.name) == words }
    }

    public func rule(id: String) -> SortingRule? {
        rules.first { $0.id == id }
    }

    /// Bumped when what a rule fits changes, so Dom Sorter looks at ready Inbox letters once more.
    static let fitVersion = 2

    /// A short hash of the rules in order and the fit version: when it changes, Dom Sorter looks at ready Inbox
    /// letters again.
    public var fingerprint: String {
        let joined = (["fit\(Self.fitVersion)"] + rules.map { [$0.id, $0.kind.rawValue, $0.name, $0.folder.path].joined(separator: "\t") }).joined(separator: "\n")
        return SHA256.hash(data: Data(joined.utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
    }
}
