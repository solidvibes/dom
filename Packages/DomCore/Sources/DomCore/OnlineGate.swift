import Foundation

/// Decides, without a model, whether a letter's text may go to an online AI: the folder it is in, then the folder
/// the doors lead to for certain, then health and identity words anywhere in the text. Wide on purpose: a payslip
/// that mentions the Krankenkasse is read locally too.
public enum OnlineGate {
    public enum Verdict: Equatable, Sendable {
        case allowed
        case local(Reason)
    }

    public enum Reason: String, Sendable {
        case folder, health, mePapers
    }

    public static let healthFolder = "Health"

    public static let healthStems = [
        "arzt", "ärzt", "klinik", "krankenhaus", "befund", "diagnos", "therap", "rezept", "apothek", "pflege", "reha", "impf",
        "labor", "praxis", "patient", "behandlung", "heilmittel", "krankenkasse", "krankenversicherung", "gesundheitskarte",
        "doctor", "clinic", "hospital", "prescription",
    ]

    public static let mePapersStems = [
        "reisepass", "personalausweis", "aufenthalt", "niederlassungserlaubnis", "ausländerbehörde", "visum",
        "meldebescheinigung", "anmeldung", "geburtsurkunde", "führerschein", "einbürgerung", "staatsangehörigkeit",
        "passport", "id card", "residence permit", "birth certificate", "driving licence",
    ]

    /// `knownFolder`: where a filed letter is (Read again). `certainFolder`: the certain walk's folder. Health words
    /// count whenever Health is on `excluded`, even when that folder was renamed or removed.
    public static func check(
        knownFolder: FolderPath?, certainFolder: FolderPath?, text: String, excluded: [String], mePapers: Bool
    ) -> Verdict {
        func isExcluded(_ name: String) -> Bool {
            excluded.contains { $0.caseInsensitiveCompare(name) == .orderedSame }
        }
        for folder in [knownFolder, certainFolder] {
            if let top = folder?.components.first, isExcluded(top) { return .local(.folder) }
        }
        let text = folded(text)
        if isExcluded(healthFolder), foldedHealthStems.contains(where: text.contains) { return .local(.health) }
        if mePapers, foldedMePapersStems.contains(where: text.contains) { return .local(.mePapers) }
        return .allowed
    }

    private static let foldedHealthStems = healthStems.map(folded)
    private static let foldedMePapersStems = mePapersStems.map(folded)

    /// Lower case, umlauts and ß spelled out (`ä` → `ae`, so "Aerztin" and "Ärztin" match alike), words split across a
    /// line by a hyphen joined, every run of white space one space.
    static func folded(_ text: String) -> String {
        var result = ""
        result.reserveCapacity(text.utf8.count)
        for character in text.precomposedStringWithCanonicalMapping.lowercased()
            .replacingOccurrences(of: "\u{AD}", with: "")
            .replacingOccurrences(of: #"-[ \t]*\r?\n\s*"#, with: "", options: .regularExpression)
        {
            switch character {
            case "ä": result += "ae"
            case "ö": result += "oe"
            case "ü": result += "ue"
            case "ß": result += "ss"
            case _ where character.isWhitespace: if !result.hasSuffix(" ") { result += " " }
            default: result.append(character)
            }
        }
        return result
    }
}
