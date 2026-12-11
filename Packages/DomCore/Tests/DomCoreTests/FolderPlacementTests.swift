@testable import DomCore
import Foundation
import Testing

struct FolderPlacementTests {
    let placement = FolderPlacement(folderPaths: ["Car", "Car/Insurance", "Apartment", "Work", "Work/Norvik GmbH", "Old stuff"], topics: .starter)

    func path(_ path: String) -> FolderPath {
        FolderPath(path: path)!
    }

    func item(folder: String = DomFolder.inboxName, state: DocumentState = .ready, suggested: String?, sender: String? = "HKV",
              rule: String? = nil, reread: Bool = false, number: AccountNumber? = nil, addressee: String? = nil) -> LibraryItem {
        var details = FactsSample.letter(1, folder: folder, date: nil, facts: nil, sender: sender ?? "")
        details.state = state
        details.sender = sender
        details.suggestedFolder = suggested
        details.suggestedByRule = rule
        details.accountNumber = number
        details.addressee = addressee
        details.rereadAt = reread ? Date(timeIntervalSince1970: 1_793_481_243) : nil
        return FactsSample.item(details)
    }

    @Test func placeSpellsAsOnDiskAndKnowsNewFolders() {
        #expect(placement.place(path("car/insurance")) == (path("Car/Insurance"), false))
        #expect(placement.place(path("Car/Fines")).isNew == false)
        #expect(placement.place(path("Car/Fines")).path.path == "Car/Fines")
        #expect(placement.place(path("Car/Kestrel")).isNew)
        #expect(placement.place(path("Garden")).isNew)
        #expect(placement.place(path("work/norvik gmbh/Payroll")) == (path("Work/Norvik GmbH/Payroll"), false))
    }

    @Test func newKinds() {
        #expect(placement.newKind(of: path("Garden")) == .folder)
        #expect(placement.newKind(of: path("Work/Kestrel AG")) == .employer)
        #expect(placement.newKind(of: path("Car/Kestrel")) == .topic)
        #expect(placement.newKind(of: path("Work/Norvik GmbH/Travel")) == .topic)
        #expect(placement.newKind(of: path("Car/Insurance/2026")) == .folder)
        #expect(NewFolderKind.employer.noun == "employer")
    }

    @Test func unmadeTopicsAreListTopicsNotOnDisk() {
        let unmade = placement.unmadeTopics()
        #expect(unmade.contains("Car/Fines"))
        #expect(unmade.contains("Work/Norvik GmbH/Payroll"))
        #expect(!unmade.contains("Car/Insurance"))
        #expect(!unmade.contains("Car"))
    }

    @Test func fileAllTakesReadyLettersWhoseFolderIsNotNew() {
        let inbox = [
            item(suggested: "Car/Insurance"),
            item(suggested: "Car/Fines"),
            item(suggested: "Garden"),
            item(state: .reading, suggested: "Car/Insurance"),
            item(suggested: nil),
        ]
        #expect(placement.fileableAsSuggested(inbox).map(\.details?.suggestedFolder) == ["Car/Insurance", "Car/Fines"])
    }

    @Test func fileAllSkipsLettersWithAnOpenNumberQuestion() {
        func numbered(_ number: AccountNumber) -> LibraryItem {
            item(suggested: "Car/Insurance", number: number)
        }
        let card = CardID(hex: "5f2c9e1a7b3d4e60")!
        let inbox = [
            numbered(AccountNumber(shown: "40-112-993", field: "policyNumber", guess: .init(card: card, slot: "insurance"))),
            numbered(AccountNumber(shown: "40-112-993")),
            numbered(AccountNumber(shown: "40-112-993", field: "policyNumber", card: card, slot: "insurance")),
            numbered(AccountNumber(shown: "40-112-993", ignored: true)),
        ]
        #expect(placement.fileableAsSuggested(inbox).count == 2, "Linked and ignored letters are taken, open questions aren't")
        #expect(placement.fileableAsSuggested(inbox).allSatisfy { $0.details?.accountNumber?.isOpen == false })
    }

    @Test func fileAllSkipsLettersThatAskNotForYou() {
        func letter(_ forYou: ForYou?) -> LibraryItem {
            var item = item(suggested: "Car/Insurance")
            var details = item.details!
            details.forYou = forYou
            item = FactsSample.item(details)
            return item
        }
        let fileable = placement.fileableAsSuggested([letter(.asking), letter(.no), letter(.yes), letter(nil)])
        #expect(fileable.map(\.details?.forYou) == [.no, .yes, nil])
    }

    @Test func moveSuggestionOnlyAfterAReadAgainThatPointsElsewhere() {
        #expect(placement.moveSuggestion(for: item(folder: "Apartment", state: .filed, suggested: "Car/Insurance", reread: true))?.path.path == "Car/Insurance")
        #expect(placement.moveSuggestion(for: item(folder: "Apartment", state: .filed, suggested: "Car/Insurance")) == nil)
        #expect(placement.moveSuggestion(for: item(folder: "Car/Insurance", state: .filed, suggested: "Car/Insurance", reread: true)) == nil)
        #expect(placement.moveSuggestion(for: item(suggested: "Car/Insurance", reread: true)) == nil)
    }

    func hint(_ item: LibraryItem, _ folder: String, doors: [SortingRule] = [], text: String? = nil, items: [LibraryItem] = [], cards: [Card] = [],
              placement: FolderPlacement? = nil) -> RuleHint? {
        (placement ?? self.placement).ruleHint(for: item, in: path(folder), doors: doors, text: text, items: items, cards: cards)
    }

    @Test func aHintWhenYouPickAnotherFolder() {
        #expect(hint(item(suggested: "Apartment"), "car/insurance") == RuleHint(folder: path("Car/Insurance"), tick: .sender))
        #expect(hint(item(folder: "Apartment", state: .filed, suggested: "Apartment"), "Car")?.folder == path("Car"), "Also after Move to…")
    }

    @Test func noHintForTheSuggestionOrAHeldLetter() {
        #expect(hint(item(suggested: "Car/Insurance"), "CAR/insurance") == nil)
        var held = item(suggested: "Apartment").details!
        held.forYou = .asking
        #expect(hint(FactsSample.item(held), "Car") == nil)
    }

    @Test func noHintWhenADoorAlreadyLeadsThere() {
        let hkv = SortingRule(id: "r1", kind: .from, name: "HKV", folder: path("Car"))
        #expect(hint(item(suggested: "Apartment"), "Car", doors: [hkv]) == nil)
        let other = SortingRule(id: "r2", kind: .from, name: "Kestrel", folder: path("Car"))
        #expect(hint(item(suggested: "Apartment"), "Car", doors: [other]) != nil, "A door there that doesn't fit the letter")
    }

    @Test func aLinkedNumberWithACardDoorTicksTheNumber() {
        let card = CardID(hex: "5f2c9e1a7b3d4e60")!
        let cardDoor = SortingRule(id: "card:x", folder: path("Apartment"), when: .init(number: "40112993"), source: .card(card, slot: "insurance"))
        let linked = item(suggested: "Apartment", number: AccountNumber(shown: "40-112-993", card: card, slot: "insurance"))
        #expect(hint(linked, "Car", doors: [cardDoor])?.tick == .number)
        #expect(hint(linked, "Car")?.tick == .sender, "No card door: the sender")
    }

    // MARK: Whose letter

    let ventures = ["Example Ventures", "Example Ventures/Insurance"]

    func filedLetters(_ addressee: String, count: Int) -> [LibraryItem] {
        (0..<count).map { _ in item(folder: "Apartment", state: .filed, suggested: nil, addressee: addressee) }
    }

    @Test func aCompanyAddresseeTicksTheAddresseeEvenWhenItIsTheMostCommonOne() {
        let letter = item(suggested: "Apartment", addressee: "Example Ventures UG (haftungsbeschränkt)")
        let found = hint(letter, "example ventures/insurance", items: filedLetters("Example Ventures UG (haftungsbeschränkt)", count: 5),
                         placement: FolderPlacement(folderPaths: placement.folderPaths + ventures, topics: .starter))
        #expect(found == RuleHint(folder: path("Example Ventures/Insurance"), tick: .addressee))
    }

    @Test func someoneElseTicksTheAddresseeTheOwnerTheSender() {
        let owner = filedLetters("Anna Example", count: 3)
        #expect(hint(item(suggested: "Apartment", addressee: "Alex Sample"), "Car", items: owner)?.tick == .addressee)
        let mine = item(suggested: "Apartment", addressee: "Anna Example")
        #expect(hint(mine, "Car", items: owner)?.tick == .sender, "The most common addressee is the owner")
        let me = CardSample.card("---\ndom-card: 5f2c9e1a7b3d4e60\ndom-kind: person\n---\n# Me\n\n## Person\nName: Anna Example\n", path: "Health/Me.md")
        #expect(hint(mine, "Car", cards: [me])?.tick == .sender, "The Me card's name is the owner")
    }
}
