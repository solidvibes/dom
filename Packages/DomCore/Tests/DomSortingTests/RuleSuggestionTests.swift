import DomCore
@testable import DomSorting
import Foundation
import Testing

struct RuleSuggestionTests {
    let h: Harness

    init() throws {
        h = try Harness()
    }

    @discardableResult
    func addRule(_ kind: SortingRule.Kind, _ name: String, _ folder: String) throws -> SortingRule {
        let rule = SortingRule(kind: kind, name: name, folder: FolderPath(path: folder)!)
        try RuleStore(folder: h.folder).add(rule)
        return rule
    }

    func makeFolder(_ path: String) throws {
        try FileManager.default.createDirectory(at: h.folder.root.appending(path: path), withIntermediateDirectories: true)
    }

    func readOne(_ text: String) async throws -> DocumentDetails {
        try h.inboxFile("Scan.pdf", text)
        await h.sorter().sortInbox()
        return try #require(try h.details().first)
    }

    // MARK: Targets

    @Test func aRuleToATopicSetsItAndDropsLabelsThatRepeatIt() async throws {
        let rule = try addRule(.from, "Lichtwerke", "Apartment/Energy")
        let details = try await readOne("Made-up electricity bill")
        #expect(details.suggestedFolder == "Apartment/Energy")
        #expect(details.suggestedByRule == rule.id)
        #expect(details.addressee == "Max Mustermann")
        #expect(details.labels == ["Lichtwerke", "Electricity"])
        #expect(try h.tags(details.fileName) == ["Apartment › Energy", "Lichtwerke", "Electricity"])
        #expect(h.model.topicCalls.isEmpty)
    }

    @Test func aRuleToAnAreaKeepsTheModelsTopicInsideIt() async throws {
        let rule = try addRule(.from, "Kestrel", "Car")
        let details = try await readOne("Made-up car insurance letter")
        #expect(details.suggestedFolder == "Car/Insurance")
        #expect(details.suggestedByRule == rule.id)
        #expect(h.model.topicCalls.isEmpty)
    }

    @Test func aRuleToAnAreaAsksForATopicWhenTheModelPickedElsewhere() async throws {
        try addRule(.to, "Max Mustermann", "Car")
        h.model.topicAnswer = #"{"topic": "Fines"}"#
        let details = try await readOne("Made-up electricity bill")
        #expect(details.suggestedFolder == "Car/Fines")
        #expect(h.model.topicCalls.count == 1)
        let question = try #require(h.model.topicCalls.first)
        #expect(question[0].content.contains("- Insurance\n"))
        #expect(question[1].content.contains("Sender: Lichtwerke"))
        #expect(question[1].content.contains("Made-up electricity bill"))
    }

    @Test func noTopicOrAFailedQuestionGivesTheAreaAndTheReadStillWorks() async throws {
        try addRule(.to, "Max Mustermann", "Car")
        h.model.topicAnswer = "slow"
        let details = try await readOne("Made-up electricity bill")
        #expect(details.suggestedFolder == "Car")
        #expect(details.state == .ready)
        #expect(details.fileName == Harness.sortedName)

        let second = try Harness()
        try RuleStore(folder: second.folder).add(SortingRule(kind: .to, name: "Max Mustermann", folder: FolderPath(path: "Car")!))
        second.model.topicAnswer = #"{"topic": "Garden"}"#
        try second.inboxFile("Scan.pdf", "Made-up electricity bill")
        await second.sorter().sortInbox()
        #expect(try second.details().first?.suggestedFolder == "Car")
        #expect(second.model.topicCalls.count == 2, "A bad answer is asked once more")
    }

    @Test func aRuleToWorkKeepsTheEmployersPayroll() async throws {
        try makeFolder("Work/Norvik GmbH")
        try addRule(.to, "Max Mustermann", "Work")
        let details = try await readOne("Made-up payslip from Norvik")
        #expect(details.suggestedFolder == "Work/Norvik GmbH/Payroll")
        #expect(details.payment == nil)
        #expect(h.model.topicCalls.isEmpty)
    }

    @Test func aRuleToAnEmployerAsksForAWorkTopic() async throws {
        try makeFolder("Work/Norvik GmbH")
        try addRule(.from, "Lichtwerke", "Work/Norvik GmbH")
        h.model.topicAnswer = #"{"topic": "Payroll"}"#
        let details = try await readOne("Made-up electricity bill")
        #expect(details.suggestedFolder == "Work/Norvik GmbH/Payroll")
        #expect(details.payment == nil, "A payslip folder never has a payment mark")
        #expect(h.model.topicCalls.first?[0].content.contains("- Expenses\n") == true)
    }

    @Test func aToRuleMatchesTheAddressee() async throws {
        try makeFolder("Example Ventures/Tax")
        try addRule(.from, "Finanzamt", "Bank & Tax/Tax")
        let to = SortingRule(kind: .to, name: "Example Ventures", folder: FolderPath(path: "Example Ventures")!)
        let store = RuleStore(folder: h.folder)
        try store.add(to)
        try store.move(fromOffsets: [1], toOffset: 0)
        let details = try await readOne("Made-up tax letter to the company")
        #expect(details.addressee == "Example Ventures GmbH")
        #expect(details.suggestedFolder == "Example Ventures")
        #expect(details.suggestedByRule == to.id)
        let prompt = try #require(h.model.calls.first?.first?.content)
        #expect(prompt.contains("- addressee:"))
    }

    @Test func aRuleWhoseTopFolderIsGoneLeavesTheModelsPick() async throws {
        try addRule(.from, "Lichtwerke", "Garden")
        let details = try await readOne("Made-up electricity bill")
        #expect(details.suggestedFolder == "Apartment")
        #expect(details.suggestedByRule == nil)
    }

    // MARK: Read again

    @Test func readAgainUsesTheRules() async throws {
        let first = try await readOne("Made-up electricity bill")
        #expect(first.suggestedFolder == "Apartment")
        let rule = try addRule(.from, "Lichtwerke", "Apartment/Energy")
        var asked = try #require(try DetailsStore(folder: h.folder).read(first.id))
        asked.state = .filed
        asked.folder = "Other"
        asked.readAgain = Harness.today
        try makeFolder("Other")
        try FileManager.default.moveItem(at: h.inboxURL(first.fileName), to: h.folder.root.appending(path: "Other/\(first.fileName)"))
        try DetailsStore(folder: h.folder).write(asked)
        await h.sorter().sortInbox()

        let details = try #require(try DetailsStore(folder: h.folder).read(first.id))
        #expect(details.suggestedFolder == "Apartment/Energy")
        #expect(details.suggestedByRule == rule.id)
        #expect(details.folder == "Other")
        #expect(details.rereadAt == Harness.today)
    }

    // MARK: Inbox upkeep

    @Test func aNewRuleReSuggestsAReadyInboxLetterAndMovesItsTag() async throws {
        let first = try await readOne("Made-up electricity bill")
        #expect(try h.tags(first.fileName).first == "Apartment")
        let rule = try addRule(.from, "Lichtwerke", "Apartment/Energy")
        await h.sorter().sortInbox()

        let details = try #require(try DetailsStore(folder: h.folder).read(first.id))
        #expect(details.suggestedFolder == "Apartment/Energy")
        #expect(details.suggestedByRule == rule.id)
        #expect(details.fileName == first.fileName)
        #expect(details.labels == first.labels)
        #expect(try h.inboxNames() == [first.fileName])
        #expect(try h.tags(first.fileName) == ["Lichtwerke", "Electricity", "Apartment › Energy"])
        #expect(h.model.calls.count == 1, "The full question isn't asked again")
    }

    @Test func eachPassAfterAChangeChecksOnce() async throws {
        let first = try await readOne("Made-up electricity bill")
        try addRule(.to, "Max Mustermann", "Car")
        h.model.topicAnswer = #"{"topic": "Fines"}"#
        let sorter = h.sorter()
        await sorter.sortInbox()
        #expect(try DetailsStore(folder: h.folder).read(first.id)?.suggestedFolder == "Car/Fines")
        #expect(h.model.topicCalls.count == 1)
        await sorter.sortInbox()
        #expect(h.model.topicCalls.count == 1, "Same rules: nothing is asked again")
    }

    @Test func aLetterFiledMeanwhileIsLeftAlone() async throws {
        let first = try await readOne("Made-up electricity bill")
        try addRule(.to, "Max Mustermann", "Car")
        h.model.topicAnswer = #"{"topic": "Fines"}"#
        let store = DetailsStore(folder: h.folder)
        h.model.whileAnswering = {
            guard var filed = try store.read(first.id) else { return }
            filed.state = .filed
            filed.folder = "Apartment"
            try store.write(filed)
        }
        await h.sorter().sortInbox()

        let details = try #require(try store.read(first.id))
        #expect(h.model.topicCalls.count == 2, "The Inbox upkeep's question, then the tidy-up's for the now filed letter")
        #expect(TidyGuesses.read(in: h.folder)[rule: first.id]?.to == "Car/Fines")
        #expect(details.state == .filed)
        #expect(details.suggestedFolder == "Apartment")
        #expect(details.suggestedByRule == nil)
    }

    @Test func aMarkFromARuleThatIsGoneIsDroppedAndTheSuggestionKept() async throws {
        let rule = try addRule(.from, "Lichtwerke", "Apartment/Energy")
        let first = try await readOne("Made-up electricity bill")
        #expect(first.suggestedByRule == rule.id)
        try RuleStore(folder: h.folder).remove(id: rule.id)
        await h.sorter().sortInbox()

        let details = try #require(try DetailsStore(folder: h.folder).read(first.id))
        #expect(details.suggestedByRule == nil)
        #expect(details.suggestedFolder == "Apartment/Energy")
        #expect(try h.tags(first.fileName).first == "Apartment › Energy")
    }

    @Test func aFiledLetterIsNeverReSuggested() async throws {
        let first = try await readOne("Made-up electricity bill")
        var filed = try #require(try DetailsStore(folder: h.folder).read(first.id))
        filed.state = .filed
        filed.folder = "Apartment"
        try FileManager.default.moveItem(at: h.inboxURL(first.fileName), to: h.folder.root.appending(path: "Apartment/\(first.fileName)"))
        try DetailsStore(folder: h.folder).write(filed)
        try addRule(.from, "Lichtwerke", "Apartment/Energy")
        await h.sorter().sortInbox()

        let details = try #require(try DetailsStore(folder: h.folder).read(first.id))
        #expect(details.suggestedFolder == "Apartment")
        #expect(details.suggestedByRule == nil)
    }

    // MARK: Targets without the sorter

    @Test func targets() throws {
        let folders = ["Car", "Car/Kestrel", "Other", "Garden", "Work", "Work/Norvik GmbH"]
        let topics = TopicList.starter
        func target(_ folder: String, suggested: String?) -> RuleSuggestion.Target {
            RuleSuggestion.target(
                of: SortingRule(kind: .from, name: "Made-up", folder: FolderPath(path: folder)!), suggested: suggested, topics: topics, folders: folders
            )
        }
        #expect(target("car/kestrel", suggested: "Car/Insurance") == .folder("Car/Kestrel"))
        #expect(target("Other", suggested: "Car") == .folder("Other"))
        #expect(target("Garden", suggested: "Car") == .folder("Garden"))
        #expect(target("Car", suggested: "Car/Parking") == .askTopic(in: FolderPath(path: "Car")!, topics: topics.topics["Car"]!))
        #expect(target("Car", suggested: "car/insurance") == .folder("car/insurance"))
        #expect(target("Work", suggested: "Work/Newco") == .folder("Work/Newco"))
        #expect(target("Work", suggested: "Car") == .folder("Work"))
        #expect(target("Work/Norvik GmbH", suggested: "Work/Norvik GmbH/Expenses") == .folder("Work/Norvik GmbH/Expenses"))
        #expect(target("Work/Norvik GmbH", suggested: "Work/Other GmbH/Payroll") == .askTopic(in: FolderPath(path: "Work/Norvik GmbH")!, topics: topics.workTopics))
    }
}
