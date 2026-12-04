@testable import DomCore
import Testing

struct KnownCompaniesTests {
    @Test func aLongNameBecomesTheShortOne() {
        #expect(KnownCompanies.match(sender: "VHV Allgemeine Versicherung AG", full: nil)?.short == "VHV")
        #expect(KnownCompanies.match(sender: "Versicherung", full: "HUK-COBURG Allgemeine Versicherung AG")?.short == "HUK-COBURG")
        #expect(KnownCompanies.match(sender: "Techniker Krankenkasse", full: nil)?.short == "TK")
        #expect(KnownCompanies.match(sender: "Finanzamt Köln-Mitte", full: nil)?.short == "Finanzamt")
        #expect(KnownCompanies.match(sender: "ARD ZDF Deutschlandradio Beitragsservice", full: nil)?.short == "Beitragsservice")
        #expect(KnownCompanies.match(sender: "AOK Nordost", full: nil)?.short == "AOK")
    }

    @Test func officesBecomeTheirShortNames() {
        let cases = [
            ("Ausländerbehörde Köln", "Immigration Office"), ("Stadt Bonn Ausländeramt", "Immigration Office"),
            ("Bürgeramt Mitte", "Citizens' Office"), ("Bürgerbüro Pankow", "Citizens' Office"),
            ("Kfz-Zulassungsstelle Hamburg", "Vehicle Registration Office"), ("Zulassungsbehörde des Landkreises", "Vehicle Registration Office"),
            ("Stadtkasse Düsseldorf", "City Treasury"), ("Kasse der Stadt Leipzig", "City Treasury"),
        ]
        for (sender, short) in cases {
            #expect(KnownCompanies.match(sender: sender, full: nil)?.short == short, "\(sender)")
        }
        #expect(KnownCompanies.match(sender: "Stadtkassel Verlag", full: nil) == nil)
        #expect(KnownCompanies.match(sender: "Bürger Bank", full: nil) == nil)
    }

    @Test func namesMatchAsWholeWordsOnly() {
        #expect(KnownCompanies.match(sender: "VHVX Versicherung", full: nil) == nil)
        #expect(KnownCompanies.match(sender: "Kestrel Versicherung", full: nil) == nil)
        #expect(KnownCompanies.match(sender: "Taktik Verlag", full: nil) == nil)
        #expect(KnownCompanies.match(sender: nil, full: nil) == nil)
    }

    @Test func theShortSenderWinsOverTheFullOne() {
        #expect(KnownCompanies.match(sender: "VHV", full: "Vodafone GmbH")?.short == "VHV")
    }

    @Test func hintsAreCappedAtThreeInTheOrderTheyAppear() {
        let text = "Telekom Rechnung. Ihre VHV Police. Das Finanzamt schrieb. Auch Vodafone und AOK."
        #expect(KnownCompanies.found(in: text).map(\.short) == ["Telekom", "VHV", "Finanzamt"])
        #expect(KnownCompanies.found(in: "Nothing known here").isEmpty)
    }

    @Test func theHintLineNamesWhatTheyUsuallySend() {
        #expect(KnownCompanies.hint(in: "Ihre VHV Police") == "Known companies in this letter: VHV (usually insurance or liability insurance)")
        #expect(KnownCompanies.hint(in: "Kein Name") == nil)
    }

    @Test func everySendsKeyIsASectionAndEveryNameIsFolded() {
        for company in KnownCompanies.all {
            for key in company.sends { #expect(CardSections.section(key) != nil, "\(company.short): \(key)") }
            #expect(!company.phrases.isEmpty && company.phrases.allSatisfy { !$0.isEmpty }, Comment(rawValue: company.short))
            for name in company.names { #expect(SortingRule.words(name).joined(separator: " ") == name, "\(company.short): \(name)") }
        }
        #expect(KnownCompanies.all.count >= 80)
        #expect(Set(KnownCompanies.all.map(\.short)).count == KnownCompanies.all.count)
    }

    @Test func theLabelCompanyIsTheShortNameElseTheSender() {
        var details = FactsSample.letter(1, folder: DomFolder.inboxName, date: nil, facts: nil, sender: "VHV Allgemeine Versicherung AG")
        #expect(NumberPlacement.company(sender: details.sender, full: details.senderFull) == "VHV")
        details.sender = "Kestrel Versicherung"
        #expect(NumberPlacement.company(sender: details.sender, full: details.senderFull) == "Kestrel Versicherung")
    }
}
