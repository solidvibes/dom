@testable import DomCore
import Foundation
import Testing

/// Made-up letters, with facts as letters carried them before cards.
enum FactsSample {
    static func id(_ n: Int) -> DocumentID {
        DocumentID(hex: String(repeating: String(format: "%02x", n), count: 32))!
    }

    static func insurance(
        thing: String? = "VW Golf · K-AB 1234", insurer: String? = "Kestrel", covers: String? = "car",
        end: Day? = Day(year: 2027, month: 12, day: 31), notice: FactPeriod? = FactPeriod(count: 1, unit: .month)
    ) -> Facts {
        var facts = Facts(kind: .insurance, thing: thing)
        facts["insurer"] = insurer.map(FactValue.text)
        facts["covers"] = covers.map(FactValue.text)
        facts["costPerYear"] = .amount(Amount(minor: 61200, currency: "EUR"))
        facts["end"] = end.map(FactValue.day)
        facts["noticePeriod"] = notice.map(FactValue.period)
        return facts
    }

    static func letter(
        _ n: Int, folder: String, date: Day?, facts: Facts?, sender: String = "Kestrel", type: String = "Insurance policy"
    ) -> DocumentDetails {
        var details = DocumentDetails(
            id: id(n), state: folder == DomFolder.inboxName ? .ready : .filed, folder: folder,
            fileName: "Letter \(n).pdf", fileSize: 1, originalFileName: "Scan.pdf", addedAt: Date(timeIntervalSince1970: 1_793_481_243)
        )
        details.documentDate = date
        details.sender = sender
        details.type = type
        details.facts = facts
        return details
    }

    static func item(_ details: DocumentDetails) -> LibraryItem {
        LibraryItem(
            url: URL(filePath: "/Dom/\(details.folder)/\(details.fileName)"), folder: details.folder,
            fileName: details.fileName, isPlaceholder: false, details: details
        )
    }
}

struct FactsTests {
    @Test func typedAccessorsReadTheTable() {
        let facts = FactsSample.insurance()
        #expect(facts["insurer"] == .text("Kestrel"))
        #expect(facts["costPerYear"] == .amount(Amount(minor: 61200, currency: "EUR")))
        #expect(facts["end"] == .day(Day(year: 2027, month: 12, day: 31)!))
        #expect(facts["noticePeriod"] == .period(FactPeriod(count: 1, unit: .month)))
        #expect(facts.fields["end"] == .string("2027-12-31"))
        #expect(facts.fields["costPerYear"] == .object(["minor": .integer(61200), "currency": .string("EUR")]))
        #expect(facts.fields["noticePeriod"] == .object(["count": .integer(1), "unit": .string("month")]))
    }

    @Test func aValueOfTheWrongTypeReadsAsNotSet() {
        var facts = Facts(kind: .insurance)
        facts.fields["end"] = .string("end of next year")
        facts.fields["costPerYear"] = .integer(612)
        facts.fields["noticePeriod"] = .object(["count": .integer(1), "unit": .string("fortnight")])
        facts.fields["insurer"] = .string("")
        facts.fields["sizeSquareMetres"] = .integer(72)
        #expect(facts["end"] == nil)
        #expect(facts["costPerYear"] == nil)
        #expect(facts["noticePeriod"] == nil)
        #expect(facts["insurer"] == nil)
        #expect(facts["sizeSquareMetres"] == nil)
    }

    @Test func numbersAreWrittenAsIntegersWhenWhole() {
        var facts = Facts(kind: .lease)
        facts["sizeSquareMetres"] = .number(72)
        facts["rooms"] = .number(2.5)
        #expect(facts.fields["sizeSquareMetres"] == .integer(72))
        #expect(facts.fields["rooms"] == .number(2.5))
        #expect(facts["sizeSquareMetres"] == .number(72))
    }

    @Test func emptyPartsAreLeftOutOfTheJSON() throws {
        let json = try JSONEncoder().encode(Facts(kind: .checkDue))
        #expect(try JSONDecoder().decode(JSONValue.self, from: json) == .object(["kind": .string("checkDue")]))
    }
}
