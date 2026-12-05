import Foundation

/// Whether a letter is addressed to someone other than the owner, so the reader holds its to-dos and card facts until
/// the owner answers "Not for you?". Conservative: with no addressee or none of the owner's names known, it is never
/// someone else's; residents' and household notices, companies and To rule names count as the owner's.
public enum AddresseeCheck {
    static let householdWords: Set<String> = [
        "bewohner", "hausbewohner", "mieter", "familie", "eheleute", "residents", "resident", "occupant", "occupants", "household",
    ]
    static let titles: Set<String> = ["herr", "herrn", "frau", "dr", "prof", "dipl", "ing", "mr", "mrs", "ms"]

    /// `names` are the owner's (`Profile.names`); `rules` the owner's sorting rules.
    public static func isSomeoneElse(addressee: String?, names: [String], rules: SortingRules) -> Bool {
        guard let addressee else { return false }
        let words = Profile.words(addressee)
        let yours = names.map(Self.nameWords).filter { $0.joined().count >= 2 }
        guard !words.isEmpty, !yours.isEmpty else { return false }
        if isHousehold(words) || LegalForm.has(addressee) { return false }
        if rules.rules.contains(where: { $0.kind == .to && $0.fits(addressee) }) { return false }
        let named = words.filter { !titles.contains($0) }
        guard !named.isEmpty else { return false }
        return !yours.contains { fits($0, in: named) }
    }

    /// First name first, also for a name written "Example, Alex".
    private static func nameWords(_ name: String) -> [String] {
        let parts = name.split(separator: ",", maxSplits: 1)
        let ordered = parts.count == 2 ? "\(parts[1]) \(parts[0])" : name
        return Profile.words(ordered).filter { !titles.contains($0) }
    }

    /// "An alle Bewohner", "Familie Muster", "Herrn Alex und Frau Jamie Example".
    private static func isHousehold(_ words: [String]) -> Bool {
        if words.contains(where: householdWords.contains) { return true }
        if zip(words, words.dropFirst()).contains(where: { $0 == ("alle", "haushalte") }) { return true }
        return words.contains("und") && words.contains("frau") && (words.contains("herr") || words.contains("herrn"))
    }

    /// A one-word name is a whole word of the addressee. A longer one fits when one of its later words (a last name,
    /// either part of a double one) is in the addressee and another word there fits its first name: the same, an
    /// initial, or one the start of the other ("Alexander" and "Alex"). In any order, so "Example, Alex" fits. Your last
    /// name alone ("Herrn Example") fits too.
    private static func fits(_ name: [String], in words: [String]) -> Bool {
        guard let first = name.first else { return false }
        guard name.count > 1 else { return words.contains(first) }
        let lasts = Set(name.dropFirst())
        if words.allSatisfy(lasts.contains) { return true }
        return words.indices.contains { last in
            lasts.contains(words[last]) && words.indices.contains { other in
                other != last && (words[other].hasPrefix(first) || first.hasPrefix(words[other]))
            }
        }
    }
}
