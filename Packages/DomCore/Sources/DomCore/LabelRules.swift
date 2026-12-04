import Foundation

/// Labels find a letter across folders: a company, a person or a topic such as Payroll. Up to 3 per letter.
/// A label never equals Inbox or a top folder and never holds `›`, so it can't pass for a suggestion tag.
public enum LabelRules {
    public static let maxCount = 3
    public static let maxLength = 30
    public static let maxWords = 4

    /// The label cleaned like a file name with `›` removed; `nil` when empty, longer than 30 characters,
    /// more than 4 words, or equal to a name it may never take (`folders` are the folder paths in use).
    public static func clean(_ label: String, folders: [String]) -> String? {
        let cleaned = FileNamer.clean(label.replacingOccurrences(of: "›", with: "")).trimmingCharacters(in: .whitespaces)
        guard !cleaned.isEmpty, cleaned.count <= maxLength,
              cleaned.split(whereSeparator: \.isWhitespace).count <= maxWords,
              !forbidden(folders).contains(where: { $0.caseInsensitiveCompare(cleaned) == .orderedSame })
        else { return nil }
        return cleaned
    }

    /// Each label cleaned, broken ones dropped, duplicates (ignoring case) dropped, a label already in use
    /// spelled as in use, then the first 3.
    public static func cleaned(_ labels: [String], folders: [String], inUse: [String] = []) -> [String] {
        var result: [String] = []
        for label in labels {
            guard var name = clean(label, folders: folders) else { continue }
            if let existing = inUse.first(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) {
                name = existing
            }
            guard !result.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) else { continue }
            result.append(name)
            if result.count == maxCount { break }
        }
        return result
    }

    private static func forbidden(_ folders: [String]) -> [String] {
        [DomFolder.inboxName] + folders.compactMap { $0.components(separatedBy: FolderPath.separator).first }
    }
}
