@testable import DomCore
import Foundation
import Testing

/// Made-up cards and letters.
enum CardSample {
    static let id = CardID(hex: "5f2c9e1a7b3d4e60")!
    static let now = Date(timeIntervalSince1970: 1_793_481_243)

    static let golf = """
    ---
    dom-card: 5f2c9e1a7b3d4e60
    dom-kind: car
    ---
    # VW Golf · K-AB 1234
    Status: current

    ## Car details
    Make and model: VW Golf
    Plate: K-AB 1234
    VIN:
    First registration: 2019-04-12

    ## Insurance
    Insurer:
    Covers:
    Policy number:
    Per year:
    Runs until:
    Notice period:

    ## TÜV
    Last done:
    Next due:

    """

    static func letter(_ n: Int, _ year: Int, month: Int = 11, day: Int = 9, added: Double = 0) -> CardLetter {
        CardLetter(id: FactsSample.id(n), day: Day(year: year, month: month, day: day)!, added: now + added)
    }

    static func card(_ text: String = golf, path: String = "Car/VW Golf · K-AB 1234.md", sources: CardSources? = nil) -> Card {
        let file = CardFile(text: text)
        return Card(id: file.id!, path: path, file: file, sources: sources)
    }
}

struct CardFileTests {
    @Test func readsFrontMatterTitleStatusAndSections() {
        let file = CardFile(text: CardSample.golf)
        #expect(file.id == CardSample.id)
        #expect(file.kind == .car)
        #expect(file.title == "VW Golf · K-AB 1234")
        #expect(file.status == .current)
        #expect(file.sections.map(\.heading) == ["Car details", "Insurance", "TÜV"])
        #expect(file.sections[0].fields.map(\.label) == ["Make and model", "Plate", "VIN", "First registration"])
        #expect(file.sections[0].fields[2].value == "")
        #expect(file.text == CardSample.golf)
    }

    @Test func noFrontMatterIsTheOwnersFile() {
        let file = CardFile(text: "# Shopping\n## List\nMilk: 2\n")
        #expect(file.id == nil)
        #expect(CardFile(text: "---\ntitle: Notes\n---\n# Notes\n").id == nil)
        #expect(CardFile(text: "---\ndom-card: 5F2C\n---\n").id == nil)
    }

    @Test func aWriteChangesOnlyItsLineAndKeepsEveryOtherByte() {
        let text = "---\r\ndom-card: 5f2c9e1a7b3d4e60\r\nnote: mine\r\n---\r\n# Golf\r\nStatus: current\r\nBought it from my uncle.\r\n\r\n## Insurance\r\nInsurer: \r\n  * call them in May\r\nPer year: about 1200, ask\r\nCalled at 10:30 today\r\n## Parking\r\nSpace number: 14"
        var file = CardFile(text: text)
        let insurer = file.sections[0].fields[0]
        file.setValue("Kestrel", atLine: insurer.line)

        #expect(file.text == text.replacingOccurrences(of: "Insurer: \r\n", with: "Insurer: Kestrel\r\n"))
        #expect(file.sections[0].fields.map(\.label) == ["Insurer", "Per year"])
        #expect(file.sections[1].fields.map(\.value) == ["14"])
    }

    @Test func addsSectionsFieldsTitleAndStatus() {
        var file = CardFile(text: "---\ndom-card: 5f2c9e1a7b3d4e60\n---\n# Golf\n\n## Insurance\nInsurer: Kestrel\nNote without a label")
        file.addField("Covers", value: "car", toSectionAt: file.sections[0].line)
        file.addSection("Bank account · Example Bank", labels: ["Bank", "IBAN"])
        file.setStatus(.past("sold", Day(year: 2023, month: 6, day: 30)))
        file.setTitle("VW Golf")

        #expect(file.text == "---\ndom-card: 5f2c9e1a7b3d4e60\n---\n# VW Golf\nStatus: sold 2023-06-30\n\n## Insurance\nInsurer: Kestrel\nCovers: car\nNote without a label\n\n## Bank account · Example Bank\nBank:\nIBAN:\n")
        #expect(file.status == .past("sold", Day(year: 2023, month: 6, day: 30)))
        #expect(!file.status.isCurrent)
    }

    @Test func aNewCardHasItsStarterSections() {
        let sections = CardKind.car.starterSections(topFolder: "Car").compactMap { CardSections.section($0) }
        let file = CardFile.make(id: CardSample.id, kind: .car, title: "VW Golf · K-AB 1234", sections: sections)
        #expect(file.id == CardSample.id)
        #expect(file.kind == .car)
        #expect(file.sections.map(\.heading) == ["Car details", "Insurance", "Car tax", "TÜV", "Service", "Financing or leasing", "Breakdown cover"])
        #expect(file.text.hasPrefix("---\ndom-card: 5f2c9e1a7b3d4e60\ndom-kind: car\n---\n# VW Golf · K-AB 1234\nStatus: current\n\n## Car details\nMake and model:\nPlate:\n"))
    }

    @Test func slotsAndFieldsByCatalogueOrOwnLabel() {
        let card = CardSample.card("""
        ---
        dom-card: 5f2c9e1a7b3d4e60
        dom-kind: person
        ---
        # Me
        ## Bank account · Example Bank
        Bank: Example Bank
        IBAN: DE89 3704 0044 0532 0130 00
        ## Bank account · Other Bank
        Bank: Other Bank
        IBAN:
        ## insurance
        Insurer: Kestrel
        Agent: Bob
        ## Insurance
        Insurer: Harbor
        ## Parking
        Space number: 14
        ## Passport
        Expires on: in May sometime
        """)
        let slots = card.slots
        #expect(slots.map(\.id) == ["bank·de89370400440532013000", "bank·otherbank", "insurance", "own·insurance", "own·parking", "passport"])
        #expect(slots[2].fields.map(\.id) == ["insurer", "own·agent"])
        #expect(slots[2].fields[1].type == nil)
        #expect(slots[3].section == nil)
        #expect(slots[3].fields[0].type == nil)
        #expect(slots[4].fields.map(\.id) == ["own·spacenumber"])
        #expect(slots[4].section == nil)
        #expect(slots[5].fields[0].value == .text("in May sometime"))
        #expect(slots[5].values.isEmpty)
    }

    @Test func valuesAreWrittenAndReadLeniently() {
        #expect(FactValue.amount(Amount(minor: 121200, currency: "EUR")).cardText == "1212.00 EUR")
        #expect(FactValue.amount(Amount(minor: 5, currency: "EUR")).cardText == "0.05 EUR")
        #expect(FactValue.period(FactPeriod(count: 3, unit: .month)).cardText == "3 months")
        #expect(FactValue.period(FactPeriod(count: 1, unit: .month)).cardText == "1 month")
        #expect(FactValue.number(68).cardText == "68")
        #expect(FactValue.day(Day(year: 2027, month: 12, day: 31)!).cardText == "2027-12-31")

        let amount = FactValue.amount(Amount(minor: 121200, currency: "EUR"))
        for text in ["1212.00 EUR", "1.212,00 €", "1212 EUR", "€1,212.00", "1,212.00 eur"] {
            #expect(FactValue(cardText: text, as: .amount) == amount, "\(text)")
        }
        #expect(FactValue(cardText: "12,5 EUR", as: .amount) == .amount(Amount(minor: 1250, currency: "EUR")))
        #expect(FactValue(cardText: "about 1200", as: .amount) == nil)
        #expect(FactValue(cardText: "2019-04", as: .day) == .day(Day(year: 2019, month: 4, day: 1)!))
        #expect(FactValue(cardText: "12.04.2019", as: .day) == nil)
        #expect(FactValue(cardText: "3 Months", as: .period) == .period(FactPeriod(count: 3, unit: .month)))
        #expect(FactValue(cardText: "6 weeks", as: .period) == .period(FactPeriod(count: 6, unit: .week)))
        #expect(FactValue(cardText: "68 m²", as: .number) == .number(68))
        #expect(FactValue(cardText: "68,5", as: .number) == .number(68.5))
        #expect(FactValue(cardText: "", as: .text) == nil)
    }

    @Test func fileNamesAreCleaned() {
        #expect(CardFile.fileName(for: "VW Golf · K-AB 1234") == "VW Golf · K-AB 1234")
        #expect(CardFile.fileName(for: "..Lindenstr. 12/3: back") == "Lindenstr. 123 back")
        #expect(CardFile.fileName(for: "  ") == "Card")
        #expect(CardFile.fileName(for: String(repeating: "a", count: 100)).count == 80)
    }
}
