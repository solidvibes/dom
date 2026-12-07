import DomCore
@testable import DomSorting
import Foundation
import Testing

/// The reader walks the doors: file as-is without the model, the model asked only inside the folder a door reached,
/// and the doors' actions on the letter.
struct DoorReadingTests {
    static let decision = """
    Finanzamt Musterstadt
    Datum: 20.10.2026
    Steuerbescheid für 2025
    Rechtsbehelfsbelehrung: Gegen diesen Bescheid kann innerhalb eines Monats Einspruch eingelegt werden.
    """

    let h: Harness

    init() throws {
        h = try Harness()
    }

    @discardableResult
    func add(_ folder: String, _ when: SortingRule.Conditions, then: SortingRule.Actions = .init()) throws -> SortingRule {
        let door = SortingRule(folder: FolderPath(path: folder)!, when: when, then: then)
        try RuleStore(folder: h.folder).add(door)
        return door
    }

    func readOne(_ text: String) async throws -> DocumentDetails {
        try h.inboxFile("Scan.pdf", text)
        await h.sorter().sortInbox()
        return try #require(try h.details().first)
    }

    // MARK: File as-is

    @Test func aFileAsIsLetterIsNamedInInboxWithoutTheModelAndKeepsItsDeadline() async throws {
        let door = try add(
            "Bank & Tax/Tax", .init(words: "Steuerbescheid"),
            then: .init(labels: ["Tax"], asIs: .init(type: "Tax assessment", sender: "Finanzamt"))
        )
        let details = try await readOne(Self.decision)

        #expect(h.model.calls.isEmpty, "No model call")
        #expect(details.state == .ready)
        #expect(details.folder == DomFolder.inboxName)
        #expect(details.fileName == "2026-10-20 · Finanzamt · Tax assessment.pdf")
        #expect(try h.inboxNames() == [details.fileName])
        #expect(details.suggestedFolder == "Bank & Tax/Tax")
        #expect(details.readByRule == door.id)
        #expect(details.suggestedByRule == door.id)
        #expect(details.readWith == nil)
        #expect(details.labels == ["Tax", "Finanzamt"])
        #expect(details.toDo == LetterObjection.toDo)
        #expect(details.dueDate == Day(year: 2026, month: 11, day: 30)!)
        #expect(h.toDo.reminders.map(\.title) == [LetterObjection.toDo], "It reminds as usual")
        #expect(details.cardsRead != nil, "No card step")
        #expect(details.forYou == nil)
        #expect(try h.tags(details.fileName).contains("Bank & Tax › Tax"))
    }

    @Test func aFileAsIsLetterBelowACardDoorIsLinked() async throws {
        let cards = CardStore(folder: h.folder)
        var flat = try cards.create(kind: .home, title: "Flat Lindenstraße", inTopFolder: "Apartment")
        flat.file.setValue("Lichtwerke", atLine: try #require(flat.slot("electricity")?.field("provider")).line)
        flat.file.setValue(NumberSorterTests.customer, atLine: try #require(flat.slot("electricity")?.field("customerNumber")).line)
        flat = try cards.write(flat)
        try add("Apartment/Energy/Advance", .init(words: "Abschlag"), then: .init(asIs: .init(type: "Advance payment", sender: "Lichtwerke")))

        let details = try await readOne("Abschlag\n" + NumberSorterTests.bill)

        #expect(h.model.calls.isEmpty)
        #expect(details.suggestedFolder == "Apartment/Energy/Advance")
        #expect(details.accountNumber == AccountNumber(
            shown: NumberSorterTests.customer, field: "customerNumber", card: flat.id, slot: "electricity"
        ))
        #expect(details.labels == ["Electricity", "Flat Lindenstraße", "Lichtwerke"])
    }

    @Test func readAgainIsAFullReadThatForgetsTheRule() async throws {
        try add("Bank & Tax/Tax", .init(words: "Steuerbescheid"), then: .init(asIs: .init(type: "Tax assessment", sender: "Finanzamt")))
        var details = try await readOne(Self.decision + "\nMade-up tax letter to the company")
        details.readAgain = Harness.today
        try DetailsStore(folder: h.folder).write(details)
        await h.sorter().sortInbox()

        details = try #require(try h.details().first)
        #expect(h.model.calls.count == 1)
        #expect(details.readByRule == nil)
        #expect(details.readWith?.model == "mistral")
    }

    // MARK: Asked inside the folder

    @Test func aCertainDoorAsksTheModelOnlyInsideItsFolder() async throws {
        let door = try add("Car", .init(words: "Kestrel"))
        let details = try await readOne("Made-up car insurance letter from Kestrel")

        #expect(h.model.calls.count == 1)
        let prompt = try #require(h.model.calls.first?.first?.content)
        #expect(prompt.contains("- Car/Insurance\n"))
        #expect(!prompt.contains("- Apartment"))
        #expect(!prompt.contains("+ new employer\n"))
        #expect(details.suggestedFolder == "Car/Insurance")
        #expect(details.suggestedByRule == door.id)
        #expect(details.readByRule == nil)
    }

    @Test func aDoorTheTextCannotDecideAsksOverEveryFolder() async throws {
        try add("Car", .init(sender: "Kestrel"))
        _ = try await readOne("Made-up car insurance letter from Kestrel")
        let prompt = try #require(h.model.calls.first?.first?.content)
        #expect(prompt.contains("- Apartment"), "A sender alone is only a guess before the model")
    }

    // MARK: Actions

    @Test func noReminderMakesNoReminderOrEvent() async throws {
        try add("Apartment", .init(words: "electricity"), then: .init(labels: ["Energy bills"], reminderOff: true))
        let details = try await readOne("Made-up electricity bill, pay by 15.11.2026")

        #expect(details.reminderOff == true)
        #expect(details.toDo != nil)
        #expect(h.toDo.reminders.isEmpty)
        #expect(h.toDo.events.isEmpty)
        #expect(details.done.reminder && details.done.event)
        #expect(details.labels == ["Energy bills", "Lichtwerke"])
    }

    @Test func markAsPaidDropsThePayToDo() async throws {
        try add("Apartment", .init(words: "electricity"), then: .init(paid: true))
        let details = try await readOne("Made-up electricity bill")
        #expect(details.payment == .paid)
        #expect(details.toDo == nil)
        #expect(h.toDo.reminders.isEmpty)
    }
}
