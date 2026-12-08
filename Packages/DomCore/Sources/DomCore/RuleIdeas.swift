import Foundation

/// A door Dom offers because the owner's folders already show it: "From Kestrel → Car", with how many letters agree.
/// A sender whose letters split across top folders can give "From Kestrel + type Invoice" ideas instead.
public struct RuleIdea: Equatable, Hashable, Sendable, Identifiable {
    public let kind: SortingRule.Kind
    /// The sender or addressee, spelled as most of the letters spell it.
    public let name: String
    /// Only for a sender + type idea: the type, spelled as most of its letters spell it.
    public let type: String?
    /// The deepest folder all its letters share.
    public let folder: FolderPath
    public let count: Int

    public init(kind: SortingRule.Kind, name: String, type: String? = nil, folder: FolderPath, count: Int) {
        self.kind = kind
        self.name = name
        self.type = type
        self.folder = folder
        self.count = count
    }

    public var id: String { Self.key(kind: kind, name: name, type: type, folder: folder) }

    /// The suggested door; accepted, it becomes the owner's.
    public var rule: SortingRule {
        let when = switch kind {
        case .from: SortingRule.Conditions(sender: name, type: type)
        case .to: SortingRule.Conditions(addressee: name)
        }
        return SortingRule(folder: folder, when: when, source: .idea)
    }

    /// The same idea whatever the case or accents: `from\tkestrel\tcar insurance`, and a fourth part for a sender +
    /// type idea (`…\tinvoice`), so a No thanks from before still matches its idea.
    public static func key(kind: SortingRule.Kind, name: String, type: String? = nil, folder: FolderPath) -> String {
        ([kind.rawValue, SortingRule.words(name).joined(separator: " "), SortingRule.words(folder.path).joined(separator: " ")]
            + (type.map { [SortingRule.words($0).joined(separator: " ")] } ?? []))
            .joined(separator: "\t")
    }
}

/// A filed letter as rule ideas see it: where it is, who it is from and to, and its type.
public struct FiledLetter: Sendable {
    public var folder: String
    public var sender: String?
    public var senderFull: String?
    public var addressee: String?
    public var type: String?

    public init(folder: String, sender: String?, senderFull: String? = nil, addressee: String? = nil, type: String? = nil) {
        self.folder = folder
        self.sender = sender
        self.senderFull = senderFull
        self.addressee = addressee
        self.type = type
    }
}

/// Finds doors the folders already show. A sender (From) or addressee (To) becomes an idea when at least `minimum`
/// filed letters have it and all of them sit inside one top folder; the idea points at their deepest shared folder. A
/// sender whose letters split across top folders gives a sender + type idea for each type whose letters do sit inside
/// one. Left out: names no door could fit, the most common addressee (the owner), letters a door of the same shape
/// already fits, and ideas the owner declined.
public enum RuleIdeas {
    public static let minimum = 2

    public static func find(items: [LibraryItem], rules: SortingRules, declined: Set<String>) -> [RuleIdea] {
        let filed = items.compactMap { item -> FiledLetter? in
            guard item.status == .filed, let details = item.details else { return nil }
            return FiledLetter(
                folder: item.folder, sender: details.sender, senderFull: details.senderFull, addressee: details.addressee, type: details.type
            )
        }
        return find(filed, rules: rules, declined: declined)
    }

    public static func find(_ letters: [FiledLetter], rules: SortingRules, declined: Set<String>) -> [RuleIdea] {
        let owners = mostCommon(letters.compactMap(\.addressee))
        let from = ideas(.from, letters, name: \.sender, rules: rules)
        let to = ideas(.to, letters, name: \.addressee, rules: rules).filter { !owners.contains(SortingRule.words($0.name)) }
        return (from + to + senderAndType(letters, rules: rules))
            .filter { !declined.contains($0.id) }
            .sorted { ($0.count, $1.name.lowercased(), $1.type?.lowercased() ?? "") > ($1.count, $0.name.lowercased(), $0.type?.lowercased() ?? "") }
    }

    private static func groups(_ letters: [FiledLetter], by name: KeyPath<FiledLetter, String?>) -> [[FiledLetter]] {
        var groups: [[String]: [FiledLetter]] = [:]
        for letter in letters {
            guard let value = letter[keyPath: name] else { continue }
            let words = SortingRule.words(value)
            guard words.joined().count >= 2 else { continue }
            groups[words, default: []].append(letter)
        }
        return Array(groups.values)
    }

    private static func ideas(
        _ kind: SortingRule.Kind, _ letters: [FiledLetter], name: KeyPath<FiledLetter, String?>, rules: SortingRules
    ) -> [RuleIdea] {
        let sameKind = rules.rules.filter { $0.fromOrTo?.kind == kind }
        return groups(letters, by: name).compactMap { group -> RuleIdea? in
            guard group.count >= minimum,
                  let folder = sharedFolder(group.map(\.folder)),
                  let spelling = spelling(group.compactMap { $0[keyPath: name] })
            else { return nil }
            let covered = group.contains { letter in
                sameKind.contains { rule in
                    kind == .from ? rule.fits(letter.sender) || rule.fits(letter.senderFull) : rule.fits(letter.addressee)
                }
            }
            guard !covered else { return nil }
            return RuleIdea(kind: kind, name: SortingRule.cleanName(spelling), folder: folder, count: group.count)
        }
    }

    /// For a sender whose letters sit in more than one top folder: per type, an idea when its letters share one.
    /// Covered when a From door or a door on sender and type already fits one of them.
    private static func senderAndType(_ letters: [FiledLetter], rules: SortingRules) -> [RuleIdea] {
        let doors = rules.rules.filter { rule in
            rule.fromOrTo?.kind == .from || (rule.when.count == 2 && rule.when.sender != nil && rule.when.type != nil)
        }
        return groups(letters, by: \.sender).flatMap { sender -> [RuleIdea] in
            guard sender.count >= minimum, sharedFolder(sender.map(\.folder)) == nil,
                  let name = spelling(sender.compactMap(\.sender))
            else { return [] }
            return groups(sender, by: \.type).compactMap { group -> RuleIdea? in
                guard group.count >= minimum,
                      let folder = sharedFolder(group.map(\.folder)),
                      let type = spelling(group.compactMap(\.type))
                else { return nil }
                let covered = group.contains { letter in
                    let answer = DoorWalk.Answer(sender: letter.sender, senderFull: letter.senderFull, type: letter.type)
                    return doors.contains { $0.fit(text: "", number: nil, answer: answer) == .yes }
                }
                guard !covered else { return nil }
                return RuleIdea(
                    kind: .from, name: SortingRule.cleanName(name), type: SortingRule.cleanName(type), folder: folder, count: group.count
                )
            }
        }
    }

    /// The spelling most letters use; the first in name order on a tie.
    private static func spelling(_ names: [String]) -> String? {
        var counts: [String: Int] = [:]
        for name in names { counts[name, default: 0] += 1 }
        return counts.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.first?.key
    }

    /// The deepest folder every path is in or below; `nil` when they don't share a top folder.
    static func sharedFolder(_ paths: [String]) -> FolderPath? {
        let folders = paths.compactMap(FolderPath.init(path:))
        guard let first = folders.first, folders.count == paths.count else { return nil }
        var depth = first.depth
        for folder in folders.dropFirst() {
            depth = min(depth, folder.depth)
            while depth > 0, !zip(first.components.prefix(depth), folder.components.prefix(depth))
                .allSatisfy({ $0.caseInsensitiveCompare($1) == .orderedSame }) {
                depth -= 1
            }
        }
        return depth > 0 ? first.prefix(depth) : nil
    }

    /// The names (as folded words) that appear most often; all of them on a tie: the owner's, in filed letters.
    static func mostCommon(_ names: [String]) -> Set<[String]> {
        var counts: [[String]: Int] = [:]
        for name in names {
            let words = SortingRule.words(name)
            guard !words.isEmpty else { continue }
            counts[words, default: 0] += 1
        }
        guard let top = counts.values.max() else { return [] }
        return Set(counts.filter { $0.value == top }.keys)
    }
}

/// The rule ideas the owner said No thanks (or Just this once) to, in `.dom/rule-ideas.json`, shared by the iPhone
/// and the Mac. Conflict versions merge as a union, so a decline is never lost.
public struct RuleIdeaChoices: Codable, Equatable, Sendable {
    public var schema = 1
    public private(set) var declined: [String] = []

    public init() {}

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schema = try container.decodeIfPresent(Int.self, forKey: .schema) ?? 1
        declined = try container.decodeIfPresent([String].self, forKey: .declined) ?? []
    }

    public mutating func decline(_ key: String) {
        declined = Array(Set(declined + [key])).sorted()
    }

    /// None yet, or a file that can't be read: nothing declined. Conflict versions are merged in and resolved.
    public static func read(in folder: DomFolder) -> RuleIdeaChoices {
        let url = folder.ruleIdeasURL
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return RuleIdeaChoices() }
        var choices = (try? JSONDecoder().decode(RuleIdeaChoices.self, from: Coordinated.read(url))) ?? RuleIdeaChoices()
        if let conflicts = NSFileVersion.unresolvedConflictVersionsOfItem(at: url), !conflicts.isEmpty {
            for conflict in conflicts {
                if let other = try? JSONDecoder().decode(RuleIdeaChoices.self, from: Data(contentsOf: conflict.url)) {
                    for key in other.declined { choices.decline(key) }
                }
            }
            if (try? choices.write(in: folder)) != nil {
                for conflict in conflicts { conflict.isResolved = true }
            }
        }
        return choices
    }

    public func write(in folder: DomFolder) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try FileManager.default.createDirectory(at: folder.dataFolder, withIntermediateDirectories: true)
        try Coordinated.replace(folder.ruleIdeasURL, with: try encoder.encode(self))
    }

    /// Reads, adds the decline and writes, so a decline from another device since the last read stays.
    public static func decline(_ key: String, in folder: DomFolder) throws {
        var choices = read(in: folder)
        choices.decline(key)
        try choices.write(in: folder)
    }
}
