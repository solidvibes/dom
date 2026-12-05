import Foundation

/// Extra words, English and German, that lead to a topic in suggestions. Full-text search never uses them.
public enum SearchSynonyms {
    private static let table: [String: [String]] = [
        "insurance": ["Versicherung", "Police", "policy"],
        "rent": ["Miete"],
        "tax": ["Steuer", "Finanzamt"],
        "payroll": ["Gehalt", "Lohn", "Gehaltsabrechnung", "payslip", "salary"],
        "energy": ["Strom", "Gas", "Energie", "electricity"],
        "pension": ["Rente"],
        "contract": ["Vertrag"],
        "repairs & service": ["Werkstatt", "Reparatur", "Inspektion"],
        "fines": ["Bußgeld", "Strafzettel"],
        "internet & phone": ["Handy", "Telefon", "Mobilfunk"],
    ]

    /// Whether `word` starts a word of the topic's name or of one of its synonyms, ignoring case, accents and width.
    public static func matches(word: String, canonical: String) -> Bool {
        let word = fold(word)
        guard !word.isEmpty else { return false }
        let extra = table[canonical.lowercased()] ?? []
        return ([canonical] + extra).contains { name in words(of: name).contains { $0.hasPrefix(word) } }
    }

    static func words(of text: String) -> [String] {
        fold(text).components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
    }

    static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }
}
