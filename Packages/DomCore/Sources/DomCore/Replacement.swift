import Foundation

/// Which letter replaces which, worked out from facts each time (only the owner's answers are stored).
/// `library` is every letter's details, Inbox included, with `folder` where the file is now.
public enum Replacement {
    struct Key: Hashable {
        let kind: FactKind
        let thing: String
        let provider: String
    }

    /// Every letter's details with `folder` where the file is now, Inbox included.
    public static func library(_ items: [LibraryItem]) -> [DocumentDetails] {
        items.compactMap { item in
            item.details.map { details -> DocumentDetails in
                var details = details
                details.folder = item.folder
                return details
            }
        }
    }

    /// Lowercased letters and digits only, so "K-AB 1234" and "m ab1234" are the same.
    static func normalised(_ text: String?) -> String {
        String((text ?? "").lowercased().unicodeScalars.filter(CharacterSet.alphanumerics.contains).map(Character.init))
    }

    /// Kind + thing + provider; `nil` without a provider.
    static func key(_ facts: Facts) -> Key? {
        let provider = normalised(facts.provider)
        guard !provider.isEmpty else { return nil }
        return Key(kind: facts.kind, thing: normalised(facts.thing), provider: provider)
    }

    /// The older letter this one may replace: same kind, thing and provider, an older document date, not replaced
    /// by anyone and not kept beside this one. The fields that break a tie (`covers`, a policy number) pick between
    /// several; then the newest. `nil` once this letter has `replaces`.
    public static func suggestion(for details: DocumentDetails, among library: [DocumentDetails]) -> DocumentDetails? {
        guard details.replaces == nil, let facts = details.facts, let key = key(facts) else { return nil }
        let replaced = Set(library.compactMap(\.replaces))
        let candidates = library.filter { other in
            guard other.id != details.id, let otherFacts = other.facts, Self.key(otherFacts) == key,
                  other.letterDay < details.letterDay, !replaced.contains(other.id)
            else { return false }
            return !(details.keepsBoth ?? []).contains(other.id) && !(other.keepsBoth ?? []).contains(details.id)
        }
        return candidates.max { a, b in
            (tieBreak(facts, a.facts!), a.letterDay) < (tieBreak(facts, b.facts!), b.letterDay)
        }
    }

    /// How many of the kind's tie-break fields are set on both and the same.
    private static func tieBreak(_ facts: Facts, _ other: Facts) -> Int {
        facts.kind.tieBreakKeys.count { key in
            let value = normalised(facts.text(key))
            return !value.isEmpty && value == normalised(other.text(key))
        }
    }

    /// The letter that replaces this one: its `replaces` names this ID and it is out of Inbox, so an old tile
    /// never goes before the new letter is filed.
    public static func replacedBy(_ id: DocumentID, among library: [DocumentDetails]) -> DocumentDetails? {
        library
            .filter { $0.replaces == id && $0.folder != DomFolder.inboxName }
            .max { $0.letterDay < $1.letterDay }
    }

    /// Has facts and nothing replaces it.
    public static func isCurrent(_ details: DocumentDetails, among library: [DocumentDetails]) -> Bool {
        details.facts != nil && replacedBy(details.id, among: library) == nil
    }
}

extension DocumentDetails {
    /// The day the letter is about: its date, else the day Dom brought it in.
    public var letterDay: Day { documentDate ?? Day(date: addedAt) }
}
