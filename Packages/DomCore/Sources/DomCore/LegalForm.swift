import Foundation

/// The legal form at the end of a company's name: `UG (haftungsbeschränkt)`, `UG`, `GmbH`, `AG`, `e.K.`, `GbR`.
/// Stripped only from To rule names, so "Example Ventures UG" fits the addressee "Example Ventures".
public enum LegalForm {
    private static let trailing: NSRegularExpression = {
        let forms = [
            "UG\\s*\\(?\\s*haftungsbeschr[äa]nkt\\s*\\)?", "UG", "GmbH", "AG", "e\\.?\\s*K\\.?", "GbR",
        ]
        // The pattern is a literal in this file, so this never fails.
        return try! NSRegularExpression(pattern: "[\\s,]+(?:\(forms.joined(separator: "|")))\\s*$", options: [.caseInsensitive])
    }()

    /// The name without one trailing legal form; the name itself when it has none or would be left empty.
    public static func strip(_ name: String) -> String {
        stripped(name) ?? name
    }

    /// Whether the name ends in a legal form after at least one other word.
    public static func has(_ name: String) -> Bool {
        stripped(name) != nil
    }

    private static func stripped(_ name: String) -> String? {
        let range = NSRange(name.startIndex..., in: name)
        guard let match = trailing.firstMatch(in: name, range: range), let cut = Range(match.range, in: name) else { return nil }
        let rest = name[..<cut.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
        return rest.isEmpty ? nil : rest
    }
}
