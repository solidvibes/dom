import Foundation

#if os(macOS)
/// A letter's labels as Finder tags. Dom adds a tag only when the file doesn't have it yet and records it in
/// `labelTags`; it removes only tags it recorded, so the owner's own tags are never touched.
public enum LabelTags {
    /// Brings the file's tags in line with `details.labels`. Returns the new `labelTags`, empty when Dom wrote none.
    public static func mirror(_ details: DocumentDetails, at url: URL) throws -> [String] {
        let labels = details.labels ?? []
        let written = details.labelTags ?? []
        let tags = try SuggestionTag.tags(of: url)
        let removed = Set(written).subtracting(labels)
        var newTags = tags.filter { !removed.contains($0) }
        var newWritten = written.filter { labels.contains($0) }
        // A tag the file has in another case ("payroll") is the owner's: not added again, not claimed.
        for label in labels where !newTags.contains(where: { $0.caseInsensitiveCompare(label) == .orderedSame }) {
            newTags.append(label)
            if !newWritten.contains(label) { newWritten.append(label) }
        }
        if newTags != tags {
            try (url as NSURL).setResourceValue(newTags, forKey: .tagNamesKey)
        }
        return newWritten
    }
}
#endif
