import Foundation

/// Whether two topic names are about the same thing, so a new topic reuses a place that is there instead of
/// making a near copy ("Invoice" for "Invoices & Receipts", "Taxes" for "Tax").
public enum TopicMatch {
    /// The same words after folding case and accents, ignoring "and", "und" and "&", a plural "s" or "es"; or the
    /// words of one name all among the words of the other.
    public static func same(_ a: String, _ b: String) -> Bool {
        let a = words(a), b = words(b)
        guard !a.isEmpty, !b.isEmpty else { return false }
        let (small, large) = a.count <= b.count ? (a, b) : (b, a)
        return small.allSatisfy { word in large.contains { sameWord(word, $0) } }
    }

    private static func words(_ name: String) -> [String] {
        let folded = name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).replacingOccurrences(of: "ß", with: "ss")
        return folded.split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { !["and", "und"].contains($0) }
    }

    private static func sameWord(_ a: String, _ b: String) -> Bool {
        if a == b { return true }
        let (short, long) = a.count <= b.count ? (a, b) : (b, a)
        return short.count >= 3 && (long == short + "s" || long == short + "es")
    }
}
