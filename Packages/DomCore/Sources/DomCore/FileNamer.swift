import Foundation

/// `YYYY-MM-DD · Sender · Type · Subject.pdf`
public enum FileNamer {
    public static let maxBytes = 200
    static let separator = " · "
    static let suffix = ".pdf"

    public static func name(date: Day, sender: String, type: String, subject: String?) -> String {
        let senderPart = clean(sender)
        var parts = [senderPart.isEmpty ? "Unknown" : senderPart, clean(type), clean(subject ?? "")]
        // Shorten the subject first, then the sender, then the type.
        for index in [2, 0, 1] {
            while byteCount(date, parts) > maxBytes, !parts[index].isEmpty {
                parts[index] = String(parts[index].dropLast()).trimmingCharacters(in: .whitespaces)
            }
        }
        return join(date, parts)
    }

    /// Direction overrides could make a name read differently in Finder than it is.
    static let bidiControls = CharacterSet(charactersIn: "\u{202A}"..."\u{202E}")
        .union(CharacterSet(charactersIn: "\u{2066}"..."\u{2069}"))

    /// Removes characters that break paths or the name's own separator, direction overrides and leading dots;
    /// collapses whitespace.
    public static func clean(_ part: String) -> String {
        let removed: Set<Character> = ["/", ":", "\\", "·"]
        let kept = part.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) && !bidiControls.contains($0) }
        let text = String(String.UnicodeScalarView(kept)).filter { !removed.contains($0) }
        let collapsed = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return String(collapsed.drop { $0 == "." || $0 == " " })
    }

    private static func join(_ date: Day, _ parts: [String]) -> String {
        ([date.description] + parts.filter { !$0.isEmpty }).joined(separator: separator) + suffix
    }

    private static func byteCount(_ date: Day, _ parts: [String]) -> Int {
        join(date, parts).utf8.count
    }
}
