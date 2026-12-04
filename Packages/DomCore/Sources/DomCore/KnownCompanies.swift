import Foundation

/// A German company or office the built-in list knows: its brand as the short name, the phrases it goes by, and the
/// card sections it usually sends letters for.
public struct KnownCompany: Equatable, Sendable {
    /// "VHV", "HUK-COBURG", "TK", "Beitragsservice".
    public let short: String
    /// Folded lowercase phrases, matched as whole words.
    public let names: [String]
    /// Section keys.
    public let sends: [String]

    let phrases: [[String]]

    init(_ short: String, _ names: [String], sends: [String]) {
        self.short = short
        self.names = names
        self.sends = sends
        phrases = names.map(SortingRule.words)
    }

    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.short == rhs.short }

    /// Where the first of its phrases starts among the text's words.
    func position(in words: [String]) -> Int? {
        phrases.compactMap { phrase in
            guard !phrase.isEmpty, words.count >= phrase.count else { return nil }
            return (0...(words.count - phrase.count)).first { Array(words[$0..<($0 + phrase.count)]) == phrase }
        }.min()
    }
}

/// The built-in list of known German companies. It cleans names for labels and hints in the prompts; it never sets a
/// folder, a card or a section. Real public company names, no personal data.
public enum KnownCompanies {
    /// Hints in the prompts are capped at this many.
    public static let hintLimit = 3

    /// The company the sender names, from the short sender, else the full one.
    public static func match(sender: String?, full: String?) -> KnownCompany? {
        for name in [sender, full].compactMap(\.self) {
            let words = SortingRule.words(name)
            if let found = all.first(where: { $0.position(in: words) != nil }) { return found }
        }
        return nil
    }

    /// Up to `hintLimit` companies named in the text, in the order they first appear.
    public static func found(in text: String) -> [KnownCompany] {
        let words = SortingRule.words(text)
        return all
            .compactMap { company in company.position(in: words).map { (company, $0) } }
            .sorted { $0.1 < $1.1 }
            .prefix(hintLimit)
            .map(\.0)
    }

    /// "Known companies in this letter: VHV (usually insurance), Telekom (usually phone or internet)"; `nil` when none.
    public static func hint(in text: String) -> String? {
        let found = found(in: text)
        guard !found.isEmpty else { return nil }
        let parts = found.map { company -> String in
            let nouns = company.sends.compactMap { CardSections.section($0)?.noun }
            return nouns.isEmpty ? company.short : "\(company.short) (usually \(nouns.joined(separator: " or ")))"
        }
        return "Known companies in this letter: " + parts.joined(separator: ", ")
    }

    static let all: [KnownCompany] = insurers + healthInsurers + energy + telecom + offices + others

    private static let insurers = [
        KnownCompany("Allianz", ["allianz"], sends: ["insurance", "liability", "homeContents"]),
        KnownCompany("AXA", ["axa"], sends: ["insurance", "liability", "homeContents"]),
        KnownCompany("HUK-COBURG", ["huk coburg", "huk24", "huk"], sends: ["insurance", "liability", "homeContents"]),
        KnownCompany("VHV", ["vhv"], sends: ["insurance", "liability"]),
        KnownCompany("Generali", ["generali"], sends: ["insurance", "liability", "homeContents"]),
        KnownCompany("Zurich", ["zurich"], sends: ["insurance", "liability", "homeContents"]),
        KnownCompany("ERGO", ["ergo versicherung", "ergo direkt", "ergo group"], sends: ["insurance", "liability", "legal"]),
        KnownCompany("DEVK", ["devk"], sends: ["insurance", "liability", "homeContents"]),
        KnownCompany("Gothaer", ["gothaer"], sends: ["insurance", "liability", "homeContents"]),
        KnownCompany("Provinzial", ["provinzial"], sends: ["insurance", "homeContents", "liability"]),
        KnownCompany("R+V", ["r v versicherung", "r v"], sends: ["insurance", "liability", "homeContents"]),
        KnownCompany("Württembergische", ["wurttembergische"], sends: ["insurance", "homeContents", "liability"]),
        KnownCompany("Debeka", ["debeka"], sends: ["health", "insurance", "liability"]),
        KnownCompany("SIGNAL IDUNA", ["signal iduna"], sends: ["health", "insurance", "extraHealth"]),
        KnownCompany("LVM", ["lvm versicherung", "lvm"], sends: ["insurance", "homeContents", "liability"]),
        KnownCompany("Barmenia", ["barmenia"], sends: ["health", "extraHealth", "insurance"]),
        KnownCompany("Continentale", ["continentale"], sends: ["health", "extraHealth", "insurance"]),
        KnownCompany("Concordia", ["concordia"], sends: ["insurance", "homeContents", "liability"]),
        KnownCompany("Nürnberger", ["nurnberger versicherung", "nurnberger beamten"], sends: ["insurance", "liability"]),
        KnownCompany("HanseMerkur", ["hansemerkur", "hanse merkur"], sends: ["extraHealth", "health", "insurance"]),
        KnownCompany("DKV", ["dkv"], sends: ["health", "extraHealth"]),
        KnownCompany("Hallesche", ["hallesche"], sends: ["health", "extraHealth"]),
        KnownCompany("Alte Leipziger", ["alte leipziger"], sends: ["insurance", "workPension"]),
        KnownCompany("Volkswohl Bund", ["volkswohl bund"], sends: ["insurance"]),
        KnownCompany("CosmosDirekt", ["cosmosdirekt", "cosmos direkt"], sends: ["insurance"]),
        KnownCompany("ADAC", ["adac"], sends: ["breakdown", "insurance"]),
        KnownCompany("Mapfre", ["mapfre"], sends: ["insurance"]),
        KnownCompany("Itzehoer", ["itzehoer"], sends: ["insurance", "liability"]),
        KnownCompany("Basler", ["basler versicherung", "baloise"], sends: ["insurance", "liability"]),
        KnownCompany("Helvetia", ["helvetia"], sends: ["insurance", "liability"]),
        KnownCompany("Swiss Life", ["swiss life"], sends: ["insurance", "workPension"]),
        KnownCompany("HDI", ["hdi"], sends: ["insurance", "liability", "legal"]),
        KnownCompany("Wüstenrot", ["wustenrot"], sends: ["insurance"]),
        KnownCompany("Interrisk", ["interrisk"], sends: ["insurance", "liability"]),
        KnownCompany("SV SparkassenVersicherung", ["sv sparkassenversicherung", "sparkassenversicherung"], sends: ["insurance", "homeContents"]),
        KnownCompany("Janitos", ["janitos"], sends: ["insurance", "liability"]),
        KnownCompany("ARAG", ["arag"], sends: ["legal"]),
        KnownCompany("Allsecur", ["allsecur"], sends: ["insurance", "liability"]),
    ]

    private static let healthInsurers = [
        KnownCompany("AOK", ["aok"], sends: ["health"]),
        KnownCompany("TK", ["techniker krankenkasse", "tk"], sends: ["health"]),
        KnownCompany("BARMER", ["barmer"], sends: ["health"]),
        KnownCompany("DAK-Gesundheit", ["dak gesundheit", "dak"], sends: ["health"]),
        KnownCompany("IKK", ["ikk"], sends: ["health"]),
        KnownCompany("BKK", ["bkk"], sends: ["health"]),
        KnownCompany("KKH", ["kkh", "kaufmannische krankenkasse"], sends: ["health"]),
        KnownCompany("hkk", ["hkk krankenkasse", "handelskrankenkasse"], sends: ["health"]),
        KnownCompany("Knappschaft", ["knappschaft"], sends: ["health", "pension"]),
        KnownCompany("SBK", ["siemens betriebskrankenkasse"], sends: ["health"]),
        KnownCompany("Viactiv", ["viactiv"], sends: ["health"]),
        KnownCompany("mhplus", ["mhplus"], sends: ["health"]),
        KnownCompany("energie-BKK", ["energie bkk"], sends: ["health"]),
    ]

    private static let energy = [
        KnownCompany("E.ON", ["e on energie", "eon energie", "eon"], sends: ["electricity", "heating"]),
        KnownCompany("EnBW", ["enbw"], sends: ["electricity", "heating"]),
        KnownCompany("Vattenfall", ["vattenfall"], sends: ["electricity", "heating"]),
        KnownCompany("RWE", ["rwe"], sends: ["electricity", "heating"]),
        KnownCompany("Naturstrom", ["naturstrom"], sends: ["electricity", "heating"]),
        KnownCompany("LichtBlick", ["lichtblick"], sends: ["electricity", "heating"]),
        KnownCompany("Tibber", ["tibber"], sends: ["electricity"]),
        KnownCompany("Octopus Energy", ["octopus energy"], sends: ["electricity", "heating"]),
        KnownCompany("Yello", ["yello strom", "yello"], sends: ["electricity", "heating"]),
        KnownCompany("Eprimo", ["eprimo"], sends: ["electricity", "heating"]),
        KnownCompany("Mainova", ["mainova"], sends: ["electricity", "heating"]),
        KnownCompany("Badenova", ["badenova"], sends: ["electricity", "heating"]),
        KnownCompany("Techem", ["techem"], sends: ["heating"]),
        KnownCompany("ista", ["ista se", "ista deutschland"], sends: ["heating"]),
    ]

    private static let telecom = [
        KnownCompany("Telekom", ["telekom", "deutsche telekom"], sends: ["phone", "internet"]),
        KnownCompany("Vodafone", ["vodafone"], sends: ["phone", "internet"]),
        KnownCompany("O2", ["o2", "telefonica"], sends: ["phone", "internet"]),
        KnownCompany("1&1", ["1 1 telecom", "1 1 internet", "1 und 1"], sends: ["phone", "internet"]),
        KnownCompany("congstar", ["congstar"], sends: ["phone"]),
        KnownCompany("PŸUR", ["pyur"], sends: ["internet", "phone"]),
        KnownCompany("Unitymedia", ["unitymedia"], sends: ["internet", "phone"]),
        KnownCompany("M-net", ["m net telekommunikations", "m net"], sends: ["internet", "phone"]),
        KnownCompany("Netcologne", ["netcologne"], sends: ["internet", "phone"]),
        KnownCompany("Freenet", ["freenet", "mobilcom debitel"], sends: ["phone"]),
        KnownCompany("Drillisch", ["drillisch", "winsim"], sends: ["phone"]),
    ]

    private static let offices = [
        KnownCompany("Finanzamt", ["finanzamt"], sends: ["tax"]),
        KnownCompany("Deutsche Rentenversicherung", ["deutsche rentenversicherung"], sends: ["pension"]),
        KnownCompany("Beitragsservice", ["beitragsservice", "ard zdf deutschlandradio"], sends: ["broadcasting"]),
        KnownCompany("Hauptzollamt", ["hauptzollamt", "zoll kfz steuer"], sends: ["carTax"]),
        KnownCompany("Familienkasse", ["familienkasse"], sends: []),
        KnownCompany("Bundesagentur für Arbeit", ["bundesagentur fur arbeit", "agentur fur arbeit"], sends: ["job"]),
        KnownCompany("Jobcenter", ["jobcenter"], sends: []),
        KnownCompany("Bundeszentralamt für Steuern", ["bundeszentralamt fur steuern"], sends: ["tax"]),
        KnownCompany("TÜV SÜD", ["tuv sud"], sends: ["tuv"]),
        KnownCompany("TÜV NORD", ["tuv nord"], sends: ["tuv"]),
        KnownCompany("TÜV Rheinland", ["tuv rheinland"], sends: ["tuv"]),
        KnownCompany("DEKRA", ["dekra"], sends: ["tuv"]),
        KnownCompany("GTÜ", ["gtu"], sends: ["tuv"]),
        KnownCompany("Immigration Office", ["auslanderbehorde", "auslanderamt"], sends: []),
        KnownCompany("Citizens' Office", ["burgeramt", "burgerburo", "burgerbuero"], sends: []),
        KnownCompany("Vehicle Registration Office", ["kfz zulassungsstelle", "zulassungsstelle", "zulassungsbehorde"], sends: []),
        KnownCompany("City Treasury", ["stadtkasse", "kasse der stadt"], sends: []),
    ]

    private static let others = [
        KnownCompany("BMW Bank", ["bmw bank"], sends: ["financing"]),
        KnownCompany("Volkswagen Bank", ["volkswagen bank", "volkswagen financial services"], sends: ["financing"]),
        KnownCompany("Santander", ["santander consumer"], sends: ["financing"]),
        KnownCompany("Mercedes-Benz Bank", ["mercedes benz bank"], sends: ["financing"]),
    ]
}
