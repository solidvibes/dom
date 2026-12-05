import Foundation

/// Whether an amount is printed in a letter's text, so an amount the model made up never reaches the owner:
/// "1.234,56", "1234,56", "1,234.56", "389,00 EUR". A whole amount also counts written "€ 389", "389 €" or "389,-";
/// a bare "389" doesn't, as it may be any number.
public enum LetterAmounts {
    private static let number = try! NSRegularExpression(
        pattern: #"(?<![0-9.,'])([0-9]{1,3}(?:[.,' \u00a0\u202f][0-9]{3})+|[0-9]+)([.,][0-9]{2})?(?![0-9])"#
    )
    private static let marker = LetterCurrency.symbols.map { NSRegularExpression.escapedPattern(for: $0.0) }.joined(separator: "|")
        + "|[A-Z]{3}|Euro"
    private static let after = try! NSRegularExpression(pattern: #"^[ \u00a0\u202f]?(,-|\.-|,–|\.–|"# + marker + ")")
    private static let before = try! NSRegularExpression(pattern: "(" + marker + #")[ \u00a0\u202f]?$"#)

    public static func mentions(minor: Int64, in text: String) -> Bool {
        let text = text as NSString
        return number.matches(in: text as String, range: NSRange(location: 0, length: text.length)).contains { match in
            let written = text.substring(with: match.range).filter { !$0.isWhitespace }
            guard LetterCurrency.minor(written) == minor else { return false }
            if match.range(at: 2).location != NSNotFound { return true }
            let rest = text.substring(from: match.range.upperBound).prefix(6)
            let lead = text.substring(to: match.range.location).suffix(6)
            return has(after, in: String(rest)) || has(before, in: String(lead))
        }
    }

    private static func has(_ pattern: NSRegularExpression, in text: String) -> Bool {
        pattern.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }
}
