@testable import DomCore
import Foundation
import Testing

struct FolderPlacementTests {
    let placement = FolderPlacement(folderPaths: ["Car", "Car/Insurance", "Apartment", "Work", "Work/Norvik GmbH", "Old stuff"], topics: .starter)

    func path(_ path: String) -> FolderPath {
        FolderPath(path: path)!
    }

    func item(folder: String = DomFolder.inboxName, state: DocumentState = .ready, suggested: String?, sender: String? = "HKV",
              rule: String? = nil, reread: Bool = false, number: AccountNumber? = nil) -> LibraryItem {
        var details = FactsSample.letter(1, folder: folder, date: nil, facts: nil, sender: sender ?? "")
        details.state = state
        details.sender = sender
        details.suggestedFolder = suggested
        details.suggestedByRule = rule
        details.accountNumber = number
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

    @Test func moveSuggestionOnlyAfterAReadAgainThatPointsElsewhere() {
        #expect(placement.moveSuggestion(for: item(folder: "Apartment", state: .filed, suggested: "Car/Insurance", reread: true))?.path.path == "Car/Insurance")
        #expect(placement.moveSuggestion(for: item(folder: "Apartment", state: .filed, suggested: "Car/Insurance")) == nil)
        #expect(placement.moveSuggestion(for: item(folder: "Car/Insurance", state: .filed, suggested: "Car/Insurance", reread: true)) == nil)
        #expect(placement.moveSuggestion(for: item(suggested: "Car/Insurance", reread: true)) == nil)
    }

    @Test func ruleOfferAfterFilingElsewhere() {
        let rules = SortingRules(rules: [SortingRule(id: "r1", kind: .from, name: "HKV", folder: path("Apartment"))])
        let offer = placement.ruleOffer(for: item(suggested: "Apartment"), filedIn: path("car/insurance"), rules: rules)
        #expect(offer == RuleOfferCheck(sender: "HKV", folder: path("Car/Insurance"), existing: "r1"))
        #expect(placement.ruleOffer(for: item(suggested: "Apartment"), filedIn: path("Car"), rules: SortingRules())?.existing == nil)
    }

    @Test func noRuleOfferForALetterWithAnAccountNumber() {
        #expect(placement.ruleOffer(for: item(suggested: "Apartment"), filedIn: path("Car"), rules: SortingRules()) != nil)
        let numbered = item(suggested: "Apartment", number: AccountNumber(shown: "40-112-993", ignored: true))
        #expect(placement.ruleOffer(for: numbered, filedIn: path("Car"), rules: SortingRules()) == nil)
    }

    @Test func noRuleOfferForTheSuggestionAToRuleOrNoSender() {
        let toRule = SortingRules(rules: [SortingRule(id: "t1", kind: .to, name: "Alex", folder: path("Apartment"))])
        #expect(placement.ruleOffer(for: item(suggested: "Car/Insurance"), filedIn: path("CAR/insurance"), rules: SortingRules()) == nil)
        #expect(placement.ruleOffer(for: item(suggested: "Apartment", rule: "t1"), filedIn: path("Car"), rules: toRule) == nil)
        #expect(placement.ruleOffer(for: item(suggested: "Apartment", sender: nil), filedIn: path("Car"), rules: SortingRules()) == nil)
        #expect(placement.ruleOffer(for: item(suggested: "Apartment", sender: "A"), filedIn: path("Car"), rules: SortingRules()) == nil)
    }
}
