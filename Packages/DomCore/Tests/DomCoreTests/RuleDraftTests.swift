@testable import DomCore
import Foundation
import Testing

struct RuleDraftTests {
    static let text = """
    Norvik GmbH · Amtsgericht Example · HRB 12345
    Vertragsnummer: 40-112-993
    Rechnung über 84,20 EUR
    """

    static func details() -> DocumentDetails {
        var details = FactsSample.letter(1, folder: DomFolder.inboxName, date: nil, facts: nil, sender: "Norvik GmbH", type: "Invoice")
        details.addressee = "Alex Example"
        details.amount = Amount(minor: 8420, currency: "EUR")
        details.payment = .toPay
        return details
    }

    @Test func aLetterPrefillsEveryRowAndTicksOne() {
        let folder = FolderPath(path: "Example Ventures/Tax")!
        let draft = RuleDraft(letter: Self.details(), text: Self.text, folder: folder, tick: .sender)
        #expect(draft.isNew)
        #expect(draft.ticked == [.sender])
        #expect(draft.sender == "Norvik GmbH")
        #expect(draft.addressee == "Alex Example")
        #expect(draft.type == "Invoice")
        #expect(draft.amount == Amount(minor: 8420, currency: "EUR"))
        #expect(draft.payment == .toPay)
        #expect(draft.numbers == [
            RuleDraft.FoundNumber(shown: "40-112-993", label: "contract number"),
            RuleDraft.FoundNumber(shown: "HRB 12345", label: "register number"),
        ])
        #expect(draft.number == "40-112-993")
        #expect(draft.rule?.when == SortingRule.Conditions(sender: "Norvik GmbH"))
        #expect(draft.rule?.folder == folder)
        #expect(draft.rule?.then.isEmpty == true)
    }

    @Test func aTickWithoutAValueIsLeftOff() {
        var details = Self.details()
        details.addressee = nil
        #expect(RuleDraft(letter: details, text: nil, folder: nil, tick: .addressee).ticked.isEmpty)
    }

    @Test func aRegisterNumberFits() {
        var draft = RuleDraft(folder: FolderPath(path: "Example Ventures")!)
        draft.number = "HRB 12345"
        draft.ticked = [.number]
        let rule = try! #require(draft.rule)
        #expect(rule.fit(text: Self.text, number: nil) == .yes)
        #expect(rule.fit(text: "HRB 123456", number: nil) == .no)
    }

    @Test func noFolderOrNoConditionMakesNoRule() {
        var draft = RuleDraft()
        draft.sender = "Kestrel"
        draft.ticked = [.sender]
        #expect(draft.rule == nil)
        draft.folder = FolderPath(path: "Car")
        #expect(draft.rule != nil)
        draft.sender = "K"
        #expect(draft.rule == nil, "A name needs 2 letters or digits")
        draft.ticked = []
        #expect(draft.rule == nil)
    }

    @Test func fileAsIsNeedsWordsOrANumberAndBothNames() {
        var draft = RuleDraft(letter: Self.details(), text: Self.text, folder: FolderPath(path: "Car")!, tick: .sender)
        draft.fileAsIs = true
        #expect(!draft.canFileAsIs)
        #expect(draft.rule?.then.asIs == nil, "Without words or a number, file as-is is left off")
        draft.words = "Rechnung"
        draft.ticked.insert(.words)
        #expect(draft.rule?.then.asIs == SortingRule.Actions.AsIs(type: "Invoice", sender: "Norvik GmbH"))
        draft.asIsType = " "
        #expect(draft.rule == nil)
    }

    @Test func anExistingRuleReadsBack() {
        let rule = SortingRule(
            id: "r1", folder: FolderPath(path: "Bank & Tax")!,
            when: .init(words: "Kontoführung", sender: "Norvik Bank", amount: .init(.under, Amount(minor: 1000, currency: "EUR")), payment: .paid),
            then: .init(labels: ["Fees"], paid: true, reminderOff: true, asIs: .init(type: "Account fees", sender: "Norvik Bank"))
        )
        let draft = RuleDraft(rule)
        #expect(!draft.isNew)
        #expect(draft.ticked == [.words, .sender, .amount, .payment])
        #expect(draft.rule == rule)
    }

    @Test(arguments: ["40-112-993", "HRB 12345", "DE89 3704 0044 0532 0130 00", "DE 89 3704 0044 0532 0130 00"])
    func aMentionThatReadsAsANumberIsANumber(_ text: String) {
        #expect(RuleDraft.mentionKind(text) == .number)
    }

    @Test(arguments: ["Grundsteuer", "Steuer 2025", "2025", "Kd.-Nr. 4711", "in 2025", "Nr 4711"])
    func anyOtherMentionIsWords(_ text: String) {
        #expect(RuleDraft.mentionKind(text) == .words)
    }
}
