@testable import DomCore
import Foundation
import Testing

struct RuleIdeasTests {
    static let owner = "Alex Morgan"

    static func letter(_ folder: String, from sender: String?, to addressee: String? = owner) -> FiledLetter {
        FiledLetter(folder: folder, sender: sender, addressee: addressee)
    }

    static func find(_ letters: [FiledLetter], rules: [SortingRule] = [], declined: Set<String> = []) -> [RuleIdea] {
        RuleIdeas.find(letters, rules: SortingRules(rules: rules), declined: declined)
    }

    @Test func twoLettersFromOneSenderInOneFolder() {
        let ideas = Self.find([
            Self.letter("Car/Insurance", from: "Kestrel"),
            Self.letter("Car/Insurance", from: "kestrel"),
            Self.letter("Car/Insurance", from: "Kestrel"),
            Self.letter("Health", from: "Northside Dental"),
        ])
        #expect(ideas == [RuleIdea(kind: .from, name: "Kestrel", folder: FolderPath(path: "Car/Insurance")!, count: 3)])
    }

    @Test func oneLetterIsNotEnough() {
        #expect(Self.find([Self.letter("Health", from: "Northside Dental")]).isEmpty)
    }

    @Test func lettersInTwoSubfoldersPointAtTheirSharedFolder() {
        let ideas = Self.find([Self.letter("Car/Insurance", from: "Kestrel"), Self.letter("Car/Kestrel", from: "Kestrel")])
        #expect(ideas.map(\.folder.path) == ["Car"])
    }

    @Test func lettersInTwoTopFoldersMakeNoIdea() {
        #expect(Self.find([
            Self.letter("Car/Insurance", from: "Kestrel"),
            Self.letter("Car/Insurance", from: "Kestrel"),
            Self.letter("Apartment/Insurance", from: "Kestrel"),
        ]).isEmpty)
    }

    @Test func aNameNoRuleCouldFitIsLeftOut() {
        #expect(Self.find([Self.letter("Car", from: "K"), Self.letter("Car", from: "K")]).isEmpty)
    }

    @Test func toIdeasLeaveOutTheOwner() {
        let ideas = Self.find([
            Self.letter("Example Ventures/Tax", from: "Tax Office", to: "Example Ventures"),
            Self.letter("Example Ventures/Bank", from: "City Bank", to: "Example Ventures"),
            Self.letter("Car", from: "Garage"),
            Self.letter("Car", from: "Dealer"),
            Self.letter("Health", from: "Dentist"),
        ])
        #expect(ideas == [RuleIdea(kind: .to, name: "Example Ventures", folder: FolderPath(path: "Example Ventures")!, count: 2)])
    }

    @Test func theOwnerInOneFolderIsStillLeftOut() {
        #expect(Self.find([Self.letter("Car", from: "Garage"), Self.letter("Car", from: "Dealer")]).isEmpty)
    }

    @Test func aRuleOfTheSameKindThatFitsLeavesItOut() {
        let letters = [Self.letter("Car/Insurance", from: "Kestrel"), Self.letter("Car/Insurance", from: "Kestrel")]
        let from = SortingRule(kind: .from, name: "kestrel", folder: FolderPath(path: "Apartment")!)
        let to = SortingRule(kind: .to, name: "Kestrel", folder: FolderPath(path: "Apartment")!)
        #expect(Self.find(letters, rules: [from]).isEmpty)
        #expect(Self.find(letters, rules: [to]).count == 1)
    }

    @Test func aDeclinedIdeaIsLeftOutWhateverTheCase() {
        let letters = [Self.letter("Car/Insurance", from: "Kestrel"), Self.letter("Car/Insurance", from: "Kestrel")]
        let declined = RuleIdea.key(kind: .from, name: "KESTREL", folder: FolderPath(path: "car/insurance")!)
        #expect(Self.find(letters, declined: [declined]).isEmpty)
        let elsewhere = RuleIdea.key(kind: .from, name: "Kestrel", folder: FolderPath(path: "Car")!)
        #expect(Self.find(letters, declined: [elsewhere]).count == 1)
    }

    @Test func mostLettersFirst() {
        let ideas = Self.find([
            Self.letter("Health", from: "Dentist"), Self.letter("Health", from: "Dentist"),
            Self.letter("Car", from: "Kestrel"), Self.letter("Car", from: "Kestrel"), Self.letter("Car", from: "Kestrel"),
        ])
        #expect(ideas.map(\.name) == ["Kestrel", "Dentist"])
    }

    static func typed(_ folder: String, from sender: String, _ type: String) -> FiledLetter {
        FiledLetter(folder: folder, sender: sender, addressee: owner, type: type)
    }

    @Test func aSenderSplitAcrossTopFoldersGivesASenderAndTypeIdeaPerType() {
        let letters = [
            Self.typed("Car/Insurance", from: "Kestrel", "Invoice"), Self.typed("Car/Insurance", from: "Kestrel", "invoice"),
            Self.typed("Apartment/Insurance", from: "Kestrel", "Policy"), Self.typed("Apartment/Insurance", from: "Kestrel", "Policy"),
            Self.typed("Bank & Tax", from: "Kestrel", "Notice"),
        ]
        let ideas = Self.find(letters)
        #expect(ideas.map(\.folder.path).sorted() == ["Apartment/Insurance", "Car/Insurance"])
        let invoice = ideas.first { $0.folder.path == "Car/Insurance" }
        #expect(invoice?.type == "Invoice" && invoice?.kind == .from && invoice?.name == "Kestrel")
        #expect(invoice?.rule.when == SortingRule.Conditions(sender: "Kestrel", type: "Invoice"))
        #expect(invoice?.rule.source == .idea)
        #expect(invoice?.id == "from\tkestrel\tcar insurance\tinvoice")
    }

    @Test func aSenderAndTypeIdeaIsLeftOutWhenADoorFitsAlready() {
        let letters = [Self.typed("Car", from: "Kestrel", "Invoice"), Self.typed("Car", from: "Kestrel", "Invoice"),
                       Self.typed("Apartment", from: "Kestrel", "Policy"), Self.typed("Apartment", from: "Kestrel", "Policy")]
        let door = SortingRule(folder: FolderPath(path: "Car")!, when: .init(sender: "Kestrel", type: "Invoice"))
        #expect(Self.find(letters, rules: [door]).map(\.folder.path) == ["Apartment"])
        let from = SortingRule(kind: .from, name: "Kestrel", folder: FolderPath(path: "Car")!)
        #expect(Self.find(letters, rules: [from]).isEmpty)
    }

    @Test func aNoThanksFromBeforeStillMatchesItsIdea() {
        let letters = [Self.letter("Car", from: "Kestrel"), Self.letter("Car", from: "Kestrel")]
        #expect(Self.find(letters, declined: ["from\tkestrel\tcar"]).isEmpty)
    }

    @Test func onlyFiledLettersCount() throws {
        let f = try DomFixture()
        try f.makeFolder("Apartment")
        try f.document("Apartment", "a.pdf", state: .filed, text: "Made-up letter a")
        try f.document("Apartment", "b.pdf", state: .filed, text: "Made-up letter b")
        try f.document(DomFolder.inboxName, "c.pdf", text: "Made-up letter c")
        var library = Library(folder: f.folder)
        try library.refresh()
        let ideas = RuleIdeas.find(items: library.items, rules: SortingRules(), declined: [])
        #expect(ideas.map(\.count) == [2])
        #expect(ideas.first?.rule.fromOrTo?.name == "Lichtwerke")
    }

    @Test func declinesAreKeptAndAddedTo() throws {
        let f = try DomFixture()
        #expect(RuleIdeaChoices.read(in: f.folder).declined.isEmpty)
        try RuleIdeaChoices.decline("from\tkestrel\tcar", in: f.folder)
        try RuleIdeaChoices.decline("to\texample ventures\texample ventures", in: f.folder)
        try RuleIdeaChoices.decline("from\tkestrel\tcar", in: f.folder)
        #expect(RuleIdeaChoices.read(in: f.folder).declined == ["from\tkestrel\tcar", "to\texample ventures\texample ventures"])
    }
}
