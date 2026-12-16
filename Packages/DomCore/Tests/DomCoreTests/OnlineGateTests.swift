@testable import DomCore
import Foundation
import Testing

/// Made-up letters only.
struct OnlineGateTests {
    static let defaults = ReadingChoice()

    private func check(
        _ text: String, known: String? = nil, certain: String? = nil,
        excluded: [String] = defaults.excludedFolders, mePapers: Bool = defaults.mePapersExcluded
    ) -> OnlineGate.Verdict {
        OnlineGate.check(
            knownFolder: known.flatMap { FolderPath(path: $0) }, certainFolder: certain.flatMap { FolderPath(path: $0) },
            text: text, excluded: excluded, mePapers: mePapers
        )
    }

    static let electricity = "Lichtwerke Nordstadt GmbH\nIhre Stromrechnung Oktober 2026\nBetrag: 84,20 EUR"

    @Test func aPlainLetterMayGoOnline() {
        #expect(check(Self.electricity) == .allowed)
        #expect(check(Self.electricity, known: "Apartment/Electricity", certain: "Apartment") == .allowed)
    }

    @Test func theKnownFolderComesFirst() {
        #expect(check(Self.electricity, known: "Health") == .local(.folder))
        #expect(check(Self.electricity, known: "health/Dentist") == .local(.folder))
        #expect(check("Ihr Reisepass", known: "Bank & Tax", excluded: ["Health", "Bank & Tax"]) == .local(.folder))
    }

    @Test func thenTheCertainWalk() {
        #expect(check(Self.electricity, certain: "Health/Dr. Muster") == .local(.folder))
        #expect(check(Self.electricity, certain: "Work", excluded: ["Health", "Work"]) == .local(.folder))
        #expect(check(Self.electricity, certain: "Work") == .allowed)
    }

    @Test(arguments: [
        "Praxis Dr. Muster, Termin zur Kontrolle",
        "Ihr Befund vom 3. November",
        "ZAHNARZTPRAXIS Beispielstadt\nRechnung für Ihre Behandlung",
        "Ihre Pflegeversicherung: neuer Beitrag ab Januar",
        "Ärztliche Bescheinigung",
        "Die Aerztin bittet um Rückruf",
        "Ihre Kranken-\nkasse informiert",
        "Ihre elektronische Gesundheitskarte",
        "Appointment confirmation, City Hospital",
        "Fußpflege Muster, Rechnung",
    ])
    func healthWordsKeepItLocal(text: String) {
        #expect(check(text) == .local(.health))
    }

    @Test(arguments: [
        "Ihr Reisepass liegt zur Abholung bereit",
        "Bürgeramt: Personalausweis beantragen",
        "Ausländerbehörde Beispielstadt, Ihr Termin",
        "Auslaenderbehoerde: Verlängerung Ihres Aufenthaltstitels",
        "Antrag auf Einbürgerung",
        "Nachweis der Staatsangehörigkeit",
        "Your residence\npermit is ready",
        "Please bring your ID card",
        "Auslanderbehorde Beispielstadt",
        "Kopie Ihres Fuhrerscheins",
        "Antrag auf Einburgerung",
        "Nachweis der Staatsangehorigkeit",
    ])
    func mePapersWordsKeepItLocal(text: String) {
        #expect(check(text) == .local(.mePapers))
    }

    @Test func acceptedFalsePositivesAreReadLocally() {
        #expect(check("Gehaltsabrechnung November\nKrankenkasse: Beispiel BKK\nNetto: 2.100,00 EUR") == .local(.health))
        #expect(check("Steuerberaterpraxis Muster, Ihre Steuererklärung") == .local(.health))
        #expect(check("Hotelaufenthalt vom 2. bis 4. Mai, Rechnung") == .local(.mePapers))
        #expect(check("Anmeldung zum Yogakurs bestätigt") == .local(.mePapers))
    }

    @Test func healthWordsCountEvenWhenTheHealthFolderIsGone() throws {
        let f = try DomFixture()
        try FolderEditor(folder: f.folder).rename("Health", to: "Doctors")
        #expect(try !f.folder.folderNames().contains("Health"))
        #expect(check("Ihr Befund vom 3. November", excluded: ["Health"]) == .local(.health))
    }

    @Test func healthWordsDontCountWhenHealthMayGoOnline() {
        #expect(check("Ihr Befund vom 3. November", excluded: []) == .allowed)
        #expect(check("Ihr Befund vom 3. November", known: "Health", excluded: []) == .allowed)
    }

    @Test func mePapersWordsDontCountWhenTheSwitchIsOff() {
        #expect(check("Ihr Reisepass liegt zur Abholung bereit", mePapers: false) == .allowed)
    }

    @Test func foldingSpellsOutUmlautsAndJoinsWhiteSpace() {
        #expect(OnlineGate.folded("Straße  ÄRZTE\n\tÖl-\n Übung") == "strasse aerzte oeluebung")
        #expect(OnlineGate.folded("A\u{0308}rztin") == "aerztin")
        #expect(OnlineGate.folded("Straße ÄRZTE Übung", dotsDropped: true) == "strasse arzte ubung")
    }
}
