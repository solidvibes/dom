import DomCore
@testable import DomSorting
import Foundation
import Testing

struct NumberReaderTests {
    static let policy = "40-112-993"
    static let newPolicy = "40-221-557"
    static let today = Day(year: 2026, month: 10, day: 31)!

    let h: Harness
    let store: DetailsStore
    let cards: CardStore

    init() throws {
        h = try Harness()
        store = DetailsStore(folder: h.folder)
        cards = CardStore(folder: h.folder)
    }

    var reader: NumberReader {
        let url: @Sendable (DocumentDetails) -> URL = { [folder = h.folder] in folder.root.appending(path: "\($0.folder)/\($0.fileName)") }
        let asker = CardReader(
            folder: h.folder, store: store, cards: cards, reader: h.model, textReader: FakeTextReader(), timeout: 5, recordedURL: url
        )
        return NumberReader(folder: h.folder, store: store, cards: cards, asker: asker)
    }

    /// The flat with its home contents insurance from a made-up insurer.
    @discardableResult
    func flat(number: String? = policy, insurer: String = "Heimschutz") throws -> Card {
        var card = try cards.create(kind: .home, title: "Flat Lindenstraße", inTopFolder: "Apartment")
        card.file.setValue(insurer, atLine: try #require(card.slot("homeContents")?.field("insurer")).line)
        if let number { card.file.setValue(number, atLine: try #require(card.slot("homeContents")?.field("policyNumber")).line) }
        return try cards.write(card)
    }

    /// The owner's own card with a liability policy from the same insurer.
    @discardableResult
    func me(number: String?) throws -> Card {
        var card = try cards.create(kind: .person, title: CardKind.meTitle, inTopFolder: "Bank & Tax")
        card.file.setValue("Heimschutz", atLine: try #require(card.slot("liability")?.field("insurer")).line)
        if let number { card.file.setValue(number, atLine: try #require(card.slot("liability")?.field("policyNumber")).line) }
        return try cards.write(card)
    }

    func answer(sender: String = "Heimschutz", folder: String? = "Other") -> ReadResult {
        ReadResult(
            sender: sender, senderFull: nil, type: "Insurance premium", subject: "2026", documentDate: Self.today, amount: nil,
            dueDate: nil, toDo: nil, suggestedFolder: folder, labels: [sender], payment: nil, suggestedByRule: "rule-1"
        )
    }

    func letter(_ name: String, number: AccountNumber?, text: String = "Made-up letter") throws -> DocumentDetails {
        let url = try h.inboxFile(name, text)
        var details = DocumentDetails(
            id: try DocumentID.of(fileAt: url), state: .ready, folder: DomFolder.inboxName, fileName: name,
            fileSize: Int64(text.utf8.count), originalFileName: name, addedAt: Harness.today
        )
        details.sender = "Heimschutz"
        details.suggestedFolder = "Other"
        details.labels = ["Heimschutz"]
        details.accountNumber = number
        try store.write(details)
        try store.writeText(text, for: details.id)
        return details
    }

    func read(_ text: String, _ result: ReadResult, inInbox: Bool = true) async throws -> NumberReader.Read {
        await reader.read(result, text: text, letters: try store.all(), inInbox: inInbox, model: "mistral", today: Self.today)
    }

    static func labelled(_ number: String) -> String {
        number == policy ? FixtureLetters.Numbered.homeContents.text : FixtureLetters.Numbered.liability.text
    }

    // MARK: First read

    @Test func aKnownNumberLinksWithoutAModelCall() async throws {
        let flat = try flat()
        let read = try await read(Self.labelled(Self.policy), answer())

        #expect(read.outcome == .known)
        let number = try #require(read.result.accountNumber)
        #expect(number == AccountNumber(shown: Self.policy, field: "policyNumber", card: flat.id, slot: "homeContents"))
        #expect(read.result.suggestedFolder == "Other", "The card door decides the folder, in the walk")
        #expect(read.result.suggestedByRule == "rule-1")
        #expect(read.result.labels == ["Home contents insurance", "Flat Lindenstraße", "Heimschutz"])
        #expect(h.model.calls.isEmpty)
    }

    @Test func theFirstStepsNumberIsTakenAsIsOverAHigherRankedCompanyLink() async throws {
        let flat = try flat()
        try cards.update(flat.id) { card in
            var card = card
            card.file.setStatus(.past("sold", Day(year: 2025, month: 1, day: 1)))
            return card
        }
        let me = try me(number: Self.newPolicy)
        let text = "\(Self.labelled(Self.policy))\n02.10. Lastschrift Heimschutz \(Self.newPolicy) 8,00"
        let all = cards.cards()
        let first = FirstSort.find(
            text: text, rules: SortingRules(), numbers: CardNumbers(cards: all, letters: []), cards: all,
            placement: FolderPlacement(folderPaths: try h.folder.folderPaths(), topics: TopicStore(folder: h.folder).read())
        )
        guard case .number(let shown, let slot, _) = first else { Issue.record("no first-step number"); return }

        #expect(try await read(text, answer()).result.accountNumber?.card == me.id, "Ranked with the company, the current card wins")
        let kept = await reader.read(
            answer(), text: text, letters: [], inInbox: true, model: "mistral", today: Self.today, firstStep: (shown, slot)
        )
        #expect(kept.outcome == .known)
        #expect(kept.result.accountNumber == AccountNumber(shown: Self.policy, field: "policyNumber", card: flat.id, slot: "homeContents"))
        #expect(kept.result.suggestedFolder == "Other")
        #expect(kept.result.labels == ["Home contents insurance", "Flat Lindenstraße", "Heimschutz"])
    }

    @Test func aKnownCompanyLabelsWithItsShortName() async throws {
        try flat(insurer: "VHV")
        let read = try await read(Self.labelled(Self.policy), answer(sender: "VHV Versicherungen"))
        #expect(read.result.labels == ["Home contents insurance", "Flat Lindenstraße", "VHV"])
    }

    @Test func aBankStatementListingANumberReadsNone() async throws {
        try flat()
        let result = answer(sender: "Sparkasse Example", folder: "Bank & Tax")
        let read = try await read(FixtureLetters.Numbered.statement.text, result)

        #expect(read.outcome == .none)
        #expect(read.result == result)
        #expect(h.model.calls.isEmpty)
    }

    @Test func aNewNumberAsksWithTheModelsGuess() async throws {
        let flat = try flat()
        try me(number: nil)
        h.model.pickAnswer = #"{"card": "1 Flat Lindenstraße", "section": "Home contents insurance"}"#
        let read = try await read(Self.labelled(Self.newPolicy), answer(folder: "Apartment"))

        #expect(read.outcome == .asking)
        let number = try #require(read.result.accountNumber)
        #expect(number == AccountNumber(shown: Self.newPolicy, field: "policyNumber", guess: .init(card: flat.id, slot: "homeContents")))
        #expect(number.isOpen)
        #expect(read.result.suggestedFolder == "Apartment", "Asking never moves the letter")
        #expect(read.result.suggestedByRule == "rule-1")
        #expect(read.result.labels == ["Home contents insurance", "Flat Lindenstraße", "Heimschutz"])
        #expect(h.model.pickCalls.count == 1)
        #expect(!h.model.pickCalls[0][0].content.contains("\"new\""))
    }

    @Test func aGuessThatDoesNotFitFallsBackToTheCompanysSectionInTheFolder() async throws {
        let flat = try flat()
        h.model.pickAnswer = #"{"card": "1 Flat Lindenstraße", "section": "Car details"}"#
        let read = try await read(Self.labelled(Self.newPolicy), answer(folder: "Apartment"))
        #expect(read.result.accountNumber?.guess == .init(card: flat.id, slot: "homeContents"))
    }

    @Test func ollamaAwayKeepsTheCompanyFallbackAndTheLetterRead() async throws {
        let flat = try flat()
        try me(number: nil)
        h.model.pickAnswer = "away"
        let read = try await read(Self.labelled(Self.newPolicy), answer(folder: "Apartment"))

        #expect(read.outcome == .asking)
        #expect(read.result.accountNumber?.guess == .init(card: flat.id, slot: "homeContents"))
        #expect(read.result.sender == "Heimschutz")
    }

    @Test func aSectionOfTheCompanyInAnotherFolderAsksWithoutAGuess() async throws {
        let me = try me(number: nil)
        let result = answer(folder: "Other")
        let read = try await read(Self.labelled(Self.newPolicy), result)

        #expect(read.outcome == .asking)
        let number = try #require(read.result.accountNumber)
        #expect(number.guess == nil)
        #expect(number.isOpen)
        #expect(read.result.suggestedFolder == "Other")
        #expect(read.result.suggestedByRule == "rule-1", "Without a guess the answer stays as the rules left it")
        #expect(me.slot("liability") != nil)
        #expect(h.model.calls.isEmpty, "Nothing to pick from in Other")
    }

    @Test func aBareLabelledNumberWithNoFittingSectionAsksNothing() async throws {
        try flat()
        let result = answer(sender: "Shop Example", folder: "Other")
        let read = try await read("Shop Example\nKundennummer: 5551234\nRechnung", result)
        #expect(read.outcome == .none)
        #expect(read.result == result)
        #expect(h.model.calls.isEmpty)
    }

    @Test func aBareNumberAsksWhenTheGuessLandsOnAFittingSection() async throws {
        let flat = try flat(number: nil, insurer: "Heimschutz")
        h.model.pickAnswer = #"{"card": "1 Flat Lindenstraße", "section": "Home contents insurance"}"#
        let read = try await read("Shop Example\nVersicherungsschein-Nr. \(Self.newPolicy)", answer(sender: "Shop Example", folder: "Apartment"))
        #expect(read.outcome == .asking)
        #expect(read.result.accountNumber?.guess == .init(card: flat.id, slot: "homeContents"))
    }

    @Test func aNumberTheOwnerSaidNoneOfIsNotAskedAgain() async throws {
        try flat()
        _ = try letter("Said none.pdf", number: AccountNumber(shown: Self.newPolicy, field: "policyNumber", ignored: true))
        let read = try await read(Self.labelled(Self.newPolicy), answer(folder: "Apartment"))
        #expect(read.outcome == .none)
        #expect(read.result.accountNumber == nil)
    }

    @Test func aTieIsSettledByAnEarlierAnswer() async throws {
        let flat = try flat()
        let me = try me(number: Self.policy)
        try cards.update(flat.id) { card in
            var card = card
            card.file.setValue(Self.policy, atLine: card.slot("homeContents")!.field("policyNumber")!.line)
            return card
        }
        let asked = try await read(Self.labelled(Self.policy), answer())
        #expect(asked.outcome == .asking, "Two sections hold the number: asked once")

        _ = try letter("Answered.pdf", number: AccountNumber(shown: Self.policy, field: "policyNumber", card: me.id, slot: "liability"))
        let settled = try await read(Self.labelled(Self.policy), answer())
        #expect(settled.outcome == .known)
        #expect(settled.result.accountNumber?.card == me.id)
        #expect(settled.result.accountNumber?.slot == "liability")
    }

    @Test func aFiledLetterGetsALinkButNoQuestion() async throws {
        let flat = try flat()
        try me(number: nil)
        let asking = try await read(Self.labelled(Self.newPolicy), answer(folder: "Apartment"), inInbox: false)
        #expect(asking.outcome == .none)
        #expect(asking.result.accountNumber == nil)
        let known = try await read(Self.labelled(Self.policy), answer(), inInbox: false)
        #expect(known.result.accountNumber?.card == flat.id)
    }

    // MARK: Waiting questions

    @Test func aWaitingQuestionBecomesKnownWhenACardHoldsItsNumber() async throws {
        let flat = try flat(number: nil)
        let waiting = try letter(
            "Waiting.pdf", number: AccountNumber(shown: Self.newPolicy, field: "policyNumber"), text: Self.labelled(Self.newPolicy)
        )
        #expect(reader.linkWaiting(try store.all()).written.isEmpty, "No card knows it yet")

        try cards.update(flat.id) { card in
            var card = card
            card.file.setValue(Self.newPolicy, atLine: card.slot("homeContents")!.field("policyNumber")!.line)
            return card
        }
        let linking = reader.linkWaiting(try store.all())

        let details = try #require(linking.written.first)
        #expect(details.id == waiting.id)
        #expect(details.accountNumber == AccountNumber(shown: Self.newPolicy, field: "policyNumber", card: flat.id, slot: "homeContents"))
        #expect(details.suggestedFolder == "Other", "The doors' upkeep moves it")
        #expect(details.labels == ["Home contents insurance", "Flat Lindenstraße", "Heimschutz"])
        #expect(try store.read(waiting.id) == details)
        #expect(reader.linkWaiting(try store.all()).written.isEmpty, "Linked letters are not looked at again")
    }

    @Test func aWaitingQuestionLeavesItsFolderTagToTheDoors() async throws {
        let flat = try flat(number: Self.newPolicy)
        var waiting = try letter(
            "Tagged.pdf", number: AccountNumber(shown: Self.newPolicy, field: "policyNumber"), text: Self.labelled(Self.newPolicy)
        )
        waiting.done.tagged = true
        try store.write(waiting)
        try SuggestionTag.add("Other", to: h.inboxURL("Tagged.pdf"))

        let linking = reader.linkWaiting(try store.all())

        #expect(linking.written.first?.accountNumber?.card == flat.id)
        #expect(try h.tags("Tagged.pdf") == ["Other"])
    }

    @Test func aWaitingQuestionLosesItWhenTheNumberIsIgnoredMeanwhile() async throws {
        try flat(number: nil)
        let waiting = try letter(
            "Waiting.pdf", number: AccountNumber(shown: Self.newPolicy, field: "policyNumber", guess: .init(card: CardID.random(), slot: "homeContents")),
            text: Self.labelled(Self.newPolicy)
        )
        _ = try letter("Said none.pdf", number: AccountNumber(shown: "40 221 557", field: "policyNumber", ignored: true))

        let details = try #require(reader.linkWaiting(try store.all()).written.first)

        #expect(details.id == waiting.id)
        #expect(details.accountNumber?.ignored == true)
        #expect(details.accountNumber?.guess == nil)
        #expect(details.accountNumber?.isOpen == false)
    }

    @Test func onlyReadyInboxLettersWithAnOpenQuestionAreLookedAt() async throws {
        let flat = try flat()
        let text = Self.labelled(Self.policy)
        var filed = try letter("Filed.pdf", number: AccountNumber(shown: Self.policy, field: "policyNumber"), text: text)
        filed.state = .filed
        filed.folder = "Apartment"
        try store.write(filed)
        _ = try letter("Linked.pdf", number: AccountNumber(shown: Self.policy, field: "policyNumber", card: flat.id, slot: "homeContents"), text: text)
        #expect(reader.linkWaiting(try store.all()).written.isEmpty)
    }
}
