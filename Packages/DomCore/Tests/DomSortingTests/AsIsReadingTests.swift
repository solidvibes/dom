import DomCore
@testable import DomSorting
import Foundation
import Testing

/// File as-is: what a door's letter gets without the model.
struct AsIsReadingTests {
    static let today = Day(year: 2026, month: 10, day: 31)!
    static let added = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 10, day: 31, hour: 12))!
    static let folders = ["Bank & Tax", "Bank & Tax/Tax", "Example Ventures", "Apartment"]
    static let asIs = SortingRule.Actions.AsIs(type: "Tax assessment", sender: "Finanzamt")

    static func door(_ then: SortingRule.Actions, folder: String = "Bank & Tax/Tax") -> SortingRule {
        SortingRule(id: "tax", folder: FolderPath(path: folder)!, when: .init(words: "Steuerbescheid"), then: then)
    }

    func read(_ text: String, door: SortingRule = door(.init(labels: ["Tax"], asIs: asIs))) throws -> ReadResult {
        let doors = Doors(rules: SortingRules(rules: [door]), cards: [], letters: [], topics: .starter, folders: Self.folders)
        let first = doors.certain(text: text)
        let asIs = try #require(first.path.asIs)
        return AsIsReading.result(
            asIs, path: first.path, text: text, second: nil, number: first.number, doors: doors, labels: [], today: Self.today,
            fileCreated: nil, addedAt: Self.added
        )
    }

    @Test func aDecisionKeepsItsTimeToObject() throws {
        let result = try read("""
        Finanzamt Musterstadt
        Datum: 20.10.2026
        Steuerbescheid für 2025
        Rechtsbehelfsbelehrung: Gegen diesen Bescheid kann innerhalb eines Monats Einspruch eingelegt werden.
        """)
        #expect(result.sender == "Finanzamt")
        #expect(result.type == "Tax assessment")
        #expect(result.documentDate == Day(year: 2026, month: 10, day: 20)!)
        #expect(result.dueDate == Day(year: 2026, month: 11, day: 30)!, "Counted from the scan day")
        #expect(result.toDo == LetterObjection.toDo)
        #expect(result.payment == nil)
        #expect(result.suggestedFolder == "Bank & Tax/Tax")
        #expect(result.readByRule == "tax")
        #expect(result.suggestedByRule == "tax")
        #expect(result.labels == ["Tax", "Finanzamt"])
    }

    @Test func aPayByDateAndTotalMakeAPaymentToDo() throws {
        let result = try read("Datum: 20.10.2026\nSteuerbescheid 2025\nZu zahlen: 1.234,56 EUR\nZahlbar bis 15.11.2026")
        #expect(result.documentDate == Day(year: 2026, month: 10, day: 20)!, "The first date printed")
        #expect(result.amount == Amount(minor: 123_456, currency: "EUR"))
        #expect(result.dueDate == Day(year: 2026, month: 11, day: 15)!)
        #expect(result.payment == .toPay)
        #expect(result.toDo == "Pay Finanzamt €1,234.56")
    }

    @Test func anOldPaperKeepsItsDetailsButMakesNoToDo() throws {
        let bill = try read("Datum: 20.10.2024\nSteuerbescheid 2024\nZu zahlen: 1.234,56 EUR\nZahlbar bis 15.11.2024")
        #expect(bill.toDo == nil)
        #expect(bill.payment == nil)
        #expect(bill.amount == Amount(minor: 123_456, currency: "EUR"))
        #expect(bill.dueDate == Day(year: 2024, month: 11, day: 15)!)
        #expect(bill.suggestedFolder == "Bank & Tax/Tax")
        let decision = try read("""
        Datum: 20.10.2024
        Steuerbescheid für 2023
        Gegen diesen Bescheid kann innerhalb eines Monats Einspruch eingelegt werden.
        """)
        #expect(decision.toDo == nil)
        #expect(decision.dueDate == nil)
    }

    @Test func anOldPaperThatPrintsADeadlineAheadKeepsItsToDo() throws {
        let result = try read("Datum: 20.10.2024\nSteuerbescheid 2024\nZu zahlen: 1.234,56 EUR\nZahlbar bis 15.11.2026")
        #expect(result.payment == .toPay)
        #expect(result.toDo == "Pay Finanzamt €1,234.56")
    }

    @Test func nothingPrintedMeansNothingToDo() throws {
        let result = try read("Steuerbescheid 2025, zur Kenntnis.")
        #expect(result.toDo == nil)
        #expect(result.dueDate == nil)
        #expect(result.amount == nil)
        #expect(result.documentDate == Self.today, "No date printed: the scan day")
    }

    @Test func aPaidDoorDropsThePaymentToDoAndNoReminderIsCarried() throws {
        let result = try read(
            "Steuerbescheid 2025\nZu zahlen: 1.234,56 EUR\nZahlbar bis 15.11.2026",
            door: Self.door(.init(paid: true, reminderOff: true, asIs: Self.asIs))
        )
        #expect(result.payment == .paid)
        #expect(result.toDo == nil)
        #expect(result.reminderOff)
    }
}
