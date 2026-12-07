import DomCore
@testable import DomSorting
import Foundation
import Testing

/// The number step inside the sorter pass, Read again, the card step and rule upkeep.
struct NumberSorterTests {
    static let customer = "7712345"
    static let bill = "Made-up electricity bill\nKundennummer: \(customer)\nBetrag 84,20 EUR"

    let h: Harness
    let cards: CardStore

    init() throws {
        h = try Harness()
        cards = CardStore(folder: h.folder)
    }

    /// The flat with its electricity from Lichtwerke.
    @discardableResult
    func flat(number: String?) throws -> Card {
        var card = try cards.create(kind: .home, title: "Flat Lindenstraße", inTopFolder: "Apartment")
        card.file.setValue("Lichtwerke", atLine: try #require(card.slot("electricity")?.field("provider")).line)
        if let number { card.file.setValue(number, atLine: try #require(card.slot("electricity")?.field("customerNumber")).line) }
        return try cards.write(card)
    }

    @discardableResult
    func addRule(_ kind: SortingRule.Kind, _ name: String, _ folder: String) throws -> SortingRule {
        let rule = SortingRule(kind: kind, name: name, folder: FolderPath(path: folder)!)
        try RuleStore(folder: h.folder).add(rule)
        return rule
    }

    func only() throws -> DocumentDetails {
        try #require(try h.details().first)
    }

    // MARK: First read

    @Test func aKnownNumberOutranksARuleAndRuleUpkeepLeavesItAlone() async throws {
        let flat = try flat(number: Self.customer)
        try addRule(.from, "Lichtwerke", "Apartment/Rent")
        try h.inboxFile("Scan.pdf", Self.bill)
        let sorter = h.sorter()
        await sorter.sortInbox()

        var details = try only()
        #expect(details.suggestedFolder == "Apartment/Energy")
        #expect(details.suggestedByRule == nil)
        #expect(details.accountNumber == AccountNumber(shown: Self.customer, field: "customerNumber", card: flat.id, slot: "electricity"))
        #expect(details.labels == ["Electricity", "Flat Lindenstraße", "Lichtwerke"])
        #expect(try h.tags(details.fileName) == ["Apartment › Energy", "Electricity", "Flat Lindenstraße", "Lichtwerke"])
        #expect(h.model.calls.count == 1, "Only the reading: the number needs no model call")

        try addRule(.from, "Lichtwerke Europe", "Apartment/Building")
        await sorter.sortInbox()
        details = try only()
        #expect(details.suggestedFolder == "Apartment/Energy")
        #expect(details.suggestedByRule == nil)
    }

    @Test func aNewNumberAsksAndTheLetterIsStillRead() async throws {
        let flat = try flat(number: nil)
        try h.inboxFile("Scan.pdf", Self.bill)
        await h.sorter().sortInbox()

        let details = try only()
        #expect(details.state == .ready)
        #expect(details.accountNumber == AccountNumber(
            shown: Self.customer, field: "customerNumber", guess: .init(card: flat.id, slot: "electricity")
        ))
        #expect(details.accountNumber?.isOpen == true)
        #expect(details.suggestedFolder == "Apartment", "Asking never moves the letter")
        #expect(details.labels == ["Electricity", "Flat Lindenstraße", "Lichtwerke"])
        #expect(h.model.pickCalls.count == 1)
    }

    @Test func aLetterWithoutALabelledNumberIsReadAsBefore() async throws {
        try flat(number: Self.customer)
        try h.inboxFile("Scan.pdf", "Made-up electricity bill\nBetrag 84,20 EUR")
        await h.sorter().sortInbox()

        let details = try only()
        #expect(details.accountNumber == nil)
        #expect(details.suggestedFolder == "Apartment")
        #expect(details.labels == ["Lichtwerke"])
        #expect(h.model.calls.count == 1)
    }

    @Test func aWaitingQuestionIsSettledByThePassAfterACardGetsTheNumber() async throws {
        let flat = try flat(number: nil)
        try h.inboxFile("Scan.pdf", Self.bill)
        let sorter = h.sorter()
        await sorter.sortInbox()
        #expect(try only().accountNumber?.isOpen == true)

        try cards.update(flat.id) { card in
            var card = card
            card.file.setValue(Self.customer, atLine: card.slot("electricity")!.field("customerNumber")!.line)
            return card
        }
        await sorter.sortInbox()

        let details = try only()
        #expect(details.accountNumber?.card == flat.id)
        #expect(details.accountNumber?.guess == nil)
        #expect(details.suggestedFolder == "Apartment/Energy", "Its card door moves it in the same pass")
        #expect(try h.tags(details.fileName).contains("Apartment › Energy"))
        #expect(try !h.tags(details.fileName).contains("Apartment"))
        #expect(h.model.calls.count == 2, "The reading and the guess; linking reads the saved text")
    }

    // MARK: Read again

    func result(_ number: AccountNumber?) -> ReadResult {
        ReadResult(
            sender: "Lichtwerke", senderFull: nil, type: "Electricity bill", subject: "October", documentDate: NumberReaderTests.today,
            amount: nil, dueDate: nil, toDo: nil, suggestedFolder: "Apartment", labels: ["Lichtwerke"], payment: nil, accountNumber: number
        )
    }

    func update(_ number: AccountNumber?, cards: [Card] = []) -> ReadAgainUpdate {
        ReadAgainUpdate(
            result: result(number), asked: Harness.today, model: "mistral", pageCount: 1, usedOCR: false, now: Harness.today, cards: cards
        )
    }

    func ready(_ number: AccountNumber?) -> DocumentDetails {
        var details = DocumentDetails(
            id: DocumentID(hex: String(repeating: "07", count: 32))!, state: .ready, folder: DomFolder.inboxName, fileName: "Scan.pdf", fileSize: 1,
            originalFileName: "Scan.pdf", addedAt: Harness.today
        )
        details.readAgain = Harness.today
        details.done = Done(renamed: true, tagged: true, reminder: true, event: true)
        details.suggestedFolder = "Apartment/Energy"
        details.labels = ["Electricity", "Flat Lindenstraße", "Lichtwerke"]
        details.accountNumber = number
        return details
    }

    @Test func readAgainKeepsANumberTheOwnerSaidNoneOf() {
        let ignored = AccountNumber(shown: Self.customer, field: "customerNumber", ignored: true)
        #expect(update(nil).applied(to: ready(ignored)).details.accountNumber == ignored)
        let same = AccountNumber(shown: "7712 345", field: "customerNumber", guess: .init(card: CardID.random(), slot: "electricity"))
        #expect(update(same).applied(to: ready(ignored)).details.accountNumber == ignored)
        let other = AccountNumber(shown: "9988776", field: "customerNumber")
        #expect(update(other).applied(to: ready(ignored)).details.accountNumber == other, "Another number is asked about")
    }

    @Test func readAgainKeepsAnAnsweredLinkWhileItsCardAndSectionExist() throws {
        let flat = try flat(number: nil)
        let answered = AccountNumber(shown: Self.customer, field: "customerNumber", card: flat.id, slot: "electricity")
        let asking = AccountNumber(shown: Self.customer, field: "customerNumber", guess: .init(card: flat.id, slot: "electricity"))

        let kept = update(asking, cards: [flat]).applied(to: ready(answered)).details
        #expect(kept.accountNumber == answered)
        #expect(kept.suggestedFolder == "Apartment/Energy")
        #expect(kept.labels == ["Electricity", "Flat Lindenstraße", "Lichtwerke"])

        let missing = AccountNumber(shown: Self.customer, field: "customerNumber", card: CardID.random(), slot: "electricity")
        let decided = update(asking, cards: [flat]).applied(to: ready(missing)).details
        #expect(decided.accountNumber == asking, "The card is gone: the step decides again")
        #expect(decided.suggestedFolder == "Apartment")
        let noSection = AccountNumber(shown: Self.customer, field: "customerNumber", card: flat.id, slot: "missing")
        #expect(update(asking, cards: [flat]).applied(to: ready(noSection)).details.accountNumber == asking)
    }

    @Test func readAgainWithTheSameLinkTakesTheNewSuggestionAndLabels() throws {
        let flat = try flat(number: nil)
        let answered = AccountNumber(shown: Self.customer, field: "customerNumber", card: flat.id, slot: "electricity")
        let read = update(answered, cards: [flat]).applied(to: ready(answered)).details
        #expect(read.accountNumber == answered)
        #expect(read.suggestedFolder == "Apartment")
        #expect(read.labels == ["Lichtwerke"])
    }

    @Test func readAgainOfAnInboxLetterRunsTheNumberStep() async throws {
        let flat = try flat(number: Self.customer)
        try h.inboxFile("Scan.pdf", "Made-up letter")
        let sorter = h.sorter()
        await sorter.sortInbox()
        var details = try only()
        details.readAgain = Harness.today
        try DetailsStore(folder: h.folder).write(details)
        try DetailsStore(folder: h.folder).writeText(Self.bill, for: details.id)
        await sorter.sortInbox()

        details = try only()
        #expect(details.accountNumber?.card == flat.id)
        #expect(details.suggestedFolder == "Apartment/Energy")
        #expect(details.readAgain == nil)
    }

    // MARK: Card step

    @Test func aLinkSkipsTheCardPickAndFixesTheLabels() async throws {
        let flat = try flat(number: Self.customer)
        h.model.fieldsAnswer = #"{"provider": "Lichtwerke", "customerNumber": "7712345", "costPerMonth": null, "start": null, "minimumTermUntil": null, "noticePeriod": null}"#
        var letter = try SorterCardTests.filedLetter(h, in: "Bank & Tax", text: Self.bill)
        letter.accountNumber = AccountNumber(shown: Self.customer, field: "customerNumber", card: flat.id, slot: "electricity")
        letter.sender = "Lichtwerke"
        try DetailsStore(folder: h.folder).write(letter)
        await h.sorter().sortInbox()

        #expect(h.model.pickCalls.isEmpty)
        #expect(h.model.fieldsCalls.count == 1)
        #expect(h.model.fieldsCalls[0][0].content.contains("the section \"Electricity\" of Flat Lindenstraße"))
        let card = try SorterCardTests.card(h, flat.id)
        #expect(card.slot("electricity")?.field("provider")?.text == "Lichtwerke")
        let details = try SorterCardTests.details(h, letter.id)
        #expect(details.labels == ["Electricity", "Flat Lindenstraße", "Lichtwerke"])
        #expect(details.cardsRead == Harness.today)
        #expect(details.cardQuestion == nil)
    }

    @Test func aLinkToAMissingCardAsksTheCardPickAsBefore() async throws {
        let letter = try SorterCardTests.filedLetter(h, in: "Car/Insurance")
        var details = letter
        details.accountNumber = AccountNumber(shown: Self.customer, field: "customerNumber", card: CardID.random(), slot: "electricity")
        try DetailsStore(folder: h.folder).write(details)
        try SorterCardTests.car(h)
        await h.sorter().sortInbox()
        #expect(h.model.pickCalls.count == 1)
    }

    @Test func aFilledCardGivesTheLetterItsFixedLabelsAndOnlyWhenTheyChange() async throws {
        let made = try SorterCardTests.car(h)
        var letter = try SorterCardTests.filedLetter(h)
        letter.sender = "Kestrel"
        try DetailsStore(folder: h.folder).write(letter)
        await h.sorter().sortInbox()

        let details = try SorterCardTests.details(h, letter.id)
        #expect(details.labels == ["Insurance", "VW Golf", "Kestrel"])
        #expect(try SorterCardTests.card(h, made.id).slot("insurance")?.field("insurer")?.text == "Kestrel")

        var again = details
        again.labels = ["Insurance", "VW Golf", "Kestrel"]
        again.cardsRead = nil
        again.readCardsAgain = Harness.today
        try DetailsStore(folder: h.folder).write(again)
        await h.sorter().sortInbox()
        #expect(try SorterCardTests.details(h, letter.id).labels == ["Insurance", "VW Golf", "Kestrel"])
    }

    @Test func aCompanyFoldersFirstFillMakesItsCardWithTheRulesName() async throws {
        try addRule(.to, "Example Ventures", "Example Ventures")
        var letter = try SorterCardTests.filedLetter(h, in: "Example Ventures")
        letter.addressee = "Example Ventures UG (haftungsbeschränkt)"
        letter.sender = "Kestrel"
        try DetailsStore(folder: h.folder).write(letter)
        await h.sorter().sortInbox()

        let made = try #require(cards.cards(inTopFolder: "Example Ventures").first)
        #expect(made.kind == .company)
        #expect(made.title == "Example Ventures")
        #expect(made.slot("insurance")?.field("insurer")?.text == "Kestrel")
        #expect(try SorterCardTests.details(h, letter.id).labels == ["Insurance", "Kestrel"], "The card's title is the top folder, never a label")
        #expect(h.model.pickCalls[0][0].content.contains("another company") == false)
    }
}
