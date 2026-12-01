@testable import DomCore
import Foundation
import Testing

/// Made-up letters with facts, for the facts, replacement and folder home tests.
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
        #expect(facts.text("insurer") == "Kestrel")
        #expect(facts.amount("costPerYear") == Amount(minor: 61200, currency: "EUR"))
        #expect(facts.day("end") == Day(year: 2027, month: 12, day: 31))
        #expect(facts.period("noticePeriod") == FactPeriod(count: 1, unit: .month))
        #expect(facts.provider == "Kestrel")
        #expect(facts.heading == "Car insurance")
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
        #expect(facts.day("end") == nil)
        #expect(facts.amount("costPerYear") == nil)
        #expect(facts.period("noticePeriod") == nil)
        #expect(facts.text("insurer") == nil)
        #expect(facts["sizeSquareMetres"] == nil)
        #expect(facts.setFields.isEmpty)
    }

    @Test func vehicleProviderIsThePlateElseTheVIN() {
        var facts = Facts(kind: .vehicle, thing: "VW Golf · K-AB 1234")
        facts["vin"] = .text("WVWZZZ1KZAW000001")
        #expect(facts.provider == "WVWZZZ1KZAW000001")
        facts["plate"] = .text("K-AB 1234")
        #expect(facts.provider == "K-AB 1234")
    }

    @Test func numbersAreWrittenAsIntegersWhenWhole() {
        var facts = Facts(kind: .lease)
        facts["sizeSquareMetres"] = .number(72)
        facts["rooms"] = .number(2.5)
        #expect(facts.fields["sizeSquareMetres"] == .integer(72))
        #expect(facts.fields["rooms"] == .number(2.5))
        #expect(facts.number("sizeSquareMetres") == 72)
    }

    @Test func emptyPartsAreLeftOutOfTheJSON() throws {
        let json = try JSONEncoder().encode(Facts(kind: .checkDue))
        #expect(try JSONDecoder().decode(JSONValue.self, from: json) == .object(["kind": .string("checkDue")]))
    }
}
