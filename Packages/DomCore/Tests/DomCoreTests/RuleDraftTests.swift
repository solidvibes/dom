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

    static let folder = FolderPath(path: "Example Ventures/Tax")!

    @Test func aLetterStartsFromOnePart() {
        let draft = RuleDraft(letter: Self.details(), text: Self.text, folder: Self.folder, tick: .from)
        #expect(draft.isNew)
        #expect(draft.from == "Norvik GmbH")
        #expect(draft.for == nil)
        #expect(draft.mentions == nil)
        #expect(draft.numbers == [
            RuleDraft.FoundNumber(shown: "40-112-993", label: "contract number"),
            RuleDraft.FoundNumber(shown: "HRB 12345", label: "register number"),
        ])
        #expect(draft.rule?.when == SortingRule.Conditions(sender: "Norvik GmbH"))
        #expect(draft.rule?.folder == Self.folder)
        #expect(draft.rule?.then.isEmpty == true)
    }

    @Test func aLetterStartsFromItsNumberOrAddressee() {
        let number = RuleDraft(letter: Self.details(), text: Self.text, folder: Self.folder, tick: .mentions)
        #expect(number.mentions == "40-112-993")
        #expect(number.mentionKind == .number)
        #expect(number.rule?.when == SortingRule.Conditions(number: "40112993"))
        let addressee = RuleDraft(letter: Self.details(), text: Self.text, folder: Self.folder, tick: .for)
        #expect(addressee.rule?.when == SortingRule.Conditions(addressee: "Alex Example"))
    }

    @Test func aPartWithoutAValueIsLeftOff() {
        var details = Self.details()
        details.addressee = nil
        let draft = RuleDraft(letter: details, text: nil, folder: nil, tick: .for)
        #expect(draft.for == nil)
        #expect(draft.conditions.count == 0)
    }

    @Test func theLetterIsOfferedFirstThenEmptyParts() {
        var draft = RuleDraft(letter: Self.details(), text: Self.text, folder: Self.folder, tick: .from)
        #expect(draft.offers == [
            .init(part: .for, value: "Alex Example"), .init(part: .mentions, value: "40-112-993"), .init(part: .mentions, value: "HRB 12345"),
            .init(part: .for, value: ""), .init(part: .mentions, value: ""),
        ])
        draft.add(.init(part: .mentions, value: "HRB 12345"))
        #expect(draft.mentionKind == .number)
        #expect(draft.rule?.when == SortingRule.Conditions(number: "HRB 12345", sender: "Norvik GmbH"))
        draft.add(.init(part: .for, value: ""))
        #expect(draft.offers.isEmpty)
        #expect(draft.rule?.when.addressee == nil, "An empty part adds no condition")
    }

    @Test func typingInMentionsClassifiesAndAPickedNumberStaysANumber() {
        var draft = RuleDraft(folder: Self.folder)
        draft.setMentions(typed: "Grundsteuer")
        #expect(draft.rule?.when == SortingRule.Conditions(words: "Grundsteuer"))
        draft.setMentions(typed: "40-112-993")
        #expect(draft.rule?.when == SortingRule.Conditions(number: "40112993"))
        draft.pickNumber("4711")
        #expect(draft.mentionKind == .number, "Picked from the letter")
        #expect(draft.rule?.when == SortingRule.Conditions(number: "4711"))
    }

    @Test func changingTheVerbMovesTheText() {
        var draft = RuleDraft(folder: Self.folder)
        draft.from = "Kestrel"
        draft.change(.from, to: .for)
        #expect(draft.from == nil)
        #expect(draft.rule?.when == SortingRule.Conditions(addressee: "Kestrel"))
        draft.change(.for, to: .mentions)
        #expect(draft.rule?.when == SortingRule.Conditions(words: "Kestrel"))
        draft.set(.mentions, to: nil)
        #expect(draft.rule == nil)
    }

    @Test func noFolderOrNoConditionMakesNoRule() {
        var draft = RuleDraft()
        draft.from = "Kestrel"
        #expect(draft.rule == nil)
        draft.folder = FolderPath(path: "Car")
        #expect(draft.rule != nil)
        draft.from = "K"
        #expect(draft.rule == nil, "A name needs 2 letters or digits")
        #expect(draft.isTooShort(.from))
        draft.from = nil
        #expect(draft.rule == nil)
    }

    @Test func fileAsIsNeedsMentionsAndBothNames() {
        var draft = RuleDraft(letter: Self.details(), text: Self.text, folder: FolderPath(path: "Car")!, tick: .from)
        draft.fileAsIs = true
        #expect(!draft.canFileAsIs)
        #expect(draft.rule?.then.asIs == nil, "Without Mentions, file as-is is left off")
        draft.setMentions(typed: "Rechnung")
        #expect(draft.rule?.then.asIs == SortingRule.Actions.AsIs(type: "Invoice", sender: "Norvik GmbH"))
        draft.asIsType = " "
        #expect(draft.rule == nil)
    }

    static let legacy: [SortingRule] = [
        SortingRule(
            id: "r1", folder: FolderPath(path: "Bank & Tax")!,
            when: .init(words: "Kontoführung", sender: "Norvik Bank", amount: .init(.under, Amount(minor: 1000, currency: "EUR")), payment: .paid),
            then: .init(labels: ["Fees"], paid: true, reminderOff: true, asIs: .init(type: "Account fees", sender: "Norvik Bank"))
        ),
        SortingRule(id: "r2", folder: FolderPath(path: "Car")!, when: .init(sender: "Kestrel", type: "Invoice")),
        SortingRule(id: "r3", folder: FolderPath(path: "Car")!, when: .init(words: "Schaden", number: "40-112-993")),
        SortingRule(id: "r4", folder: FolderPath(path: "Car")!, when: .init(words: "4711")),
        SortingRule(id: "r5", folder: FolderPath(path: "Car")!, when: .init(number: "4711", addressee: "Example Ventures UG", payment: SortingRule.Payment.none)),
        SortingRule(id: "r6", folder: FolderPath(path: "Car")!, when: .init(amount: .init(.over, Amount(minor: 10000, currency: "EUR")))),
    ]

    @Test(arguments: legacy)
    func aSavedRuleSavesBackUnchanged(_ rule: SortingRule) {
        let draft = RuleDraft(rule)
        #expect(!draft.isNew)
        #expect(draft.rule == rule)
        #expect(draft.segments.map(\.text).joined(separator: " ") == rule.when.sentence)
    }

    @Test func oldPartsAreKeptAndRemovable() {
        var draft = RuleDraft(Self.legacy[0])
        #expect(draft.from == "Norvik Bank")
        #expect(draft.mentions == "Kontoführung")
        #expect(draft.kept.items == [.amount, .payment])
        #expect(draft.kept.text(.amount) == "Under €10.00")
        #expect(draft.kept.text(.payment) == "Marked paid")
        draft.kept.remove(.amount)
        #expect(draft.rule?.when == SortingRule.Conditions(words: "Kontoführung", sender: "Norvik Bank", payment: .paid))
        #expect(draft.rule?.then == Self.legacy[0].then)
    }

    @Test func aKeptNumberBecomesMentionsWhenTheWordsGo() {
        var draft = RuleDraft(Self.legacy[2])
        #expect(draft.kept.items == [.number])
        #expect(draft.kept.text(.number) == "Mentions 40112993")
        draft.set(.mentions, to: nil)
        #expect(draft.kept.items.isEmpty)
        #expect(draft.mentionKind == .number)
        #expect(draft.rule?.when == SortingRule.Conditions(number: "40112993"))
    }

    @Test func theSegmentsMarkEachPart() {
        var draft = RuleDraft(Self.legacy[1])
        draft.setMentions(typed: "Steuer ID")
        #expect(draft.segments.map(\.text) == ["Invoice letters", "from Kestrel", "that mention “Steuer ID”"])
        #expect(draft.segments.map(\.part) == [nil, .from, .mentions])
        #expect(RuleDraft().segments.isEmpty)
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
