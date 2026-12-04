import Foundation

/// Where a letter with a linked number goes and what it is labelled, pure.
public enum NumberPlacement {
    /// The topic folder a section's letters go to; `nil` for a section without one (it uses the base folder).
    public static func topic(forSection key: String) -> String? {
        switch key {
        case "insurance", "homeContents", "extraHealth", "liability", "legal", "breakdown", "health": "Insurance"
        case "electricity", "heating": "Energy"
        case "internet", "phone": "Internet & Phone"
        case "financing": "Purchase & Leasing"
        default: nil
        }
    }

    /// The letter's company for labels: the known company's short name, else its sender.
    public static func company(sender: String?, full: String?) -> String? {
        KnownCompanies.match(sender: sender, full: full)?.short ?? sender
    }

    /// What a number's section company is compared with: the known company's short name and the sender.
    public static func companies(sender: String?, full: String?) -> [String] {
        [KnownCompanies.match(sender: sender, full: full)?.short, sender].compactMap(\.self)
    }

    /// The card's folder, then the section's topic inside it. An employer card's base is the folder under Work
    /// named like the card, else Work. The topic is left out when it was removed in Settings,
    /// when the section has none, or when the path would pass 3 levels. Spelled as on disk or on the list.
    public static func folder(card: Card, slot: String, placement: FolderPlacement) -> FolderPath? {
        guard var base = FolderPath(path: card.topFolder) else { return nil }
        if card.kind == .employer,
           let employer = placement.folderPaths.compactMap(FolderPath.init(path:)).first(where: {
               $0.depth == 2 && $0.top == card.topFolder && $0.name.caseInsensitiveCompare(card.title) == .orderedSame
           }) {
            base = employer
        }
        guard let key = card.slot(slot)?.section?.key, let topic = topic(forSection: key), base.depth < FolderPath.maxDepth else { return base }
        let listed = placement.topics.topics(in: base)?.first { $0.caseInsensitiveCompare(topic) == .orderedSame }
        guard let candidate = base.appending(listed ?? topic)?.matched(in: placement.folderPaths) else { return base }
        return placement.topics.isRemoved(candidate) ? base : candidate
    }

    /// `[section name, thing, company]`, each cleaned by `LabelRules`, duplicates dropped. The section name is the
    /// card's heading as written; the thing is the card's title up to the first ` · `, none for the Me card.
    public static func labels(card: Card, slot: String, company: String?, folders: [String]) -> [String] {
        let names = [card.slot(slot)?.heading, thing(of: card), company]
        return LabelRules.cleaned(names.compactMap(\.self), folders: folders)
    }

    /// The card's title up to the first ` · `; none for the Me card.
    public static func thing(of card: Card) -> String? {
        card.kind == .person && card.title.caseInsensitiveCompare(CardKind.meTitle) == .orderedSame ? nil : card.shortTitle
    }
}
