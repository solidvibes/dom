import DomCore
@testable import DomSorting
import Foundation
import Synchronization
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

    /// Read one at a time, a minute apart, so the Inbox upkeep takes them in this order.
    func readInOrder(_ texts: [String]) async throws -> [DocumentID] {
        var ids: [DocumentID] = []
        for (index, text) in texts.enumerated() {
            try h.inboxFile("Scan.pdf", text)
            await h.sorter(now: Harness.today.addingTimeInterval(Double(index) * 60)).sortInbox()
            ids += try h.details().map(\.id).filter { !ids.contains($0) }
        }
        return ids
    }

    func gatedSorter(_ gate: TopicGate) -> Sorter {
        Sorter(
            settings: h.settings, documentReader: gate, localReader: gate, toDoWriter: h.toDo, textReader: FakeTextReader(),
            readiness: FileReadiness(stabilityInterval: .zero), now: { Harness.today }
        )
    }

    func suggestion(_ id: DocumentID) throws -> String? {
        try DetailsStore(folder: h.folder).read(id)?.suggestedFolder
    }

    /// Waits until a pass ended with nothing waiting and `done` holds.
    func waitUntil(_ sorter: Sorter, _ done: () throws -> Bool) async throws {
        for await status in sorter.statusUpdates where status.activity == .allSorted {
            if try done() { return }
        }
    }

    // MARK: Targets

    @Test func aRuleToATopicSetsItAndDropsLabelsThatRepeatIt() async throws {
        let rule = try addRule(.from, "Lichtwerke", "Apartment/Energy")
        let details = try await readOne("Made-up electricity bill")
        #expect(details.suggestedFolder == "Apartment/Energy")
        #expect(details.suggestedByRule == rule.id)
        #expect(details.addressee == "Max Mustermann")
        #expect(details.labels == ["Lichtwerke"])
        #expect(try h.tags(details.fileName) == ["Apartment › Energy", "Lichtwerke"])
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
        #expect(try h.tags(first.fileName) == ["Lichtwerke", "Apartment › Energy"])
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

    @Test func aWordsDoorIsWalkedOnTheSavedTextOnceItIsHere() async throws {
        let first = try await readOne("Made-up electricity bill, Abschlag")
        let text = h.folder.textURL(for: first.id)
        let placeholder = CloudPlaceholder.placeholderURL(for: text)
        try FileManager.default.moveItem(at: text, to: placeholder)
        let door = SortingRule(folder: FolderPath(path: "Apartment/Energy")!, when: .init(words: "Abschlag"))
        try RuleStore(folder: h.folder).add(door)
        let sorter = h.sorter()
        await sorter.sortInbox()
        #expect(try suggestion(first.id) == "Apartment", "Only iCloud's placeholder: left for a later pass")

        try FileManager.default.moveItem(at: placeholder, to: text)
        await sorter.sortInbox()
        let details = try #require(try DetailsStore(folder: h.folder).read(first.id))
        #expect(details.suggestedFolder == "Apartment/Energy")
        #expect(details.suggestedByRule == door.id)
    }

    @Test(.timeLimit(.minutes(1))) func aPauseDuringUpkeepStopsItAndTheNextPassFinishesIt() async throws {
        let ids = try await readInOrder(["Made-up electricity bill", "Made-up electricity bill, second"])
        try addRule(.to, "Max Mustermann", "Car")
        h.model.topicAnswer = #"{"topic": "Fines"}"#
        let gate = TopicGate(h.model)
        let sorter = gatedSorter(gate)
        gate.onFirstTopic = { await sorter.pause(.paused) }
        await sorter.sortInbox()

        #expect(try suggestion(ids[0]) == "Car/Fines")
        #expect(try suggestion(ids[1]) == "Apartment", "Paused before the second letter")
        #expect(h.model.topicCalls.count == 1)

        await sorter.resume()
        try await waitUntil(sorter) { try suggestion(ids[1]) == "Car/Fines" }
        #expect(h.model.topicCalls.count == 2, "Only the letter left over is asked")
    }

    @Test(.timeLimit(.minutes(1))) func aRescanDuringUpkeepSkipsOnlyTheTopicQuestion() async throws {
        try makeFolder("Other")
        let ids = try await readInOrder([
            "Made-up electricity bill", "Made-up electricity bill, second", "Made-up car insurance letter",
        ])
        try addRule(.from, "Kestrel", "Other")
        try addRule(.from, "Lichtwerke", "Car")
        h.model.topicAnswer = #"{"topic": "Fines"}"#
        let gate = TopicGate(h.model)
        let sorter = gatedSorter(gate)
        gate.onFirstTopic = { await sorter.rescan() }
        let seenAtSecondQuestion = Mutex<[String?]>([])
        gate.onLaterTopic = {
            let now = [ids[2], ids[1]].map { (try? suggestion($0)) ?? nil }
            seenAtSecondQuestion.withLock { $0 = now }
        }
        await sorter.rescan()
        try await waitUntil(sorter) { try suggestion(ids[1]) == "Car/Fines" }

        #expect(try suggestion(ids[0]) == "Car/Fines")
        #expect(
            seenAtSecondQuestion.withLock { $0 } == ["Other", "Apartment"],
            "The first pass skipped the second topic question, still applied the plain folder rule, and the next pass asked"
        )
        #expect(h.model.topicCalls.count == 2)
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
                of: FolderPath(path: folder)!, suggested: suggested, topics: topics, folders: folders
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

    @Test func aDoorToAFolderWithoutTopicsKeepsAPickInsideElseAsksAmongItsOwnFolders() throws {
        let folders = ["Example Ventures UG", "Example Ventures UG/Steuer", "Example Ventures UG/Verträge", "Garden", "Other", "Other/Kestrel"]
        func target(_ folder: String, suggested: String?) -> RuleSuggestion.Target {
            RuleSuggestion.target(of: FolderPath(path: folder)!, suggested: suggested, topics: .starter, folders: folders)
        }
        let company = FolderPath(path: "Example Ventures UG")!
        #expect(target("Example Ventures UG", suggested: "Example Ventures UG/steuer") == .folder("Example Ventures UG/steuer"))
        #expect(target("Example Ventures UG", suggested: "Example Ventures UG/Unknown") == .askTopic(in: company, topics: ["Steuer", "Verträge"]))
        #expect(target("Example Ventures UG", suggested: "Car/Insurance") == .askTopic(in: company, topics: ["Steuer", "Verträge"]))
        #expect(target("Example Ventures UG", suggested: nil) == .askTopic(in: company, topics: ["Steuer", "Verträge"]))
        #expect(target("Garden", suggested: "Garden/Tools") == .folder("Garden"), "No folders of its own: the folder")
        #expect(target("Other", suggested: "Other/Kestrel") == .folder("Other"), "Old sender folders are no places")
    }
}

/// Passes every call to the fake model; runs `onFirstTopic` during the first topic question and `onLaterTopic`
/// during each one after, before it is answered.
final class TopicGate: DocumentReading {
    private struct State {
        var topicCalls = 0
        var onFirstTopic: (@Sendable () async -> Void)?
        var onLaterTopic: (@Sendable () async -> Void)?
    }

    private let model: FakeModel
    private let state = Mutex(State())

    init(_ model: FakeModel) {
        self.model = model
    }

    var onFirstTopic: (@Sendable () async -> Void)? {
        get { state.withLock { $0.onFirstTopic } }
        set { state.withLock { $0.onFirstTopic = newValue } }
    }

    var onLaterTopic: (@Sendable () async -> Void)? {
        get { state.withLock { $0.onLaterTopic } }
        set { state.withLock { $0.onLaterTopic = newValue } }
    }

    func installedModels() async throws -> [String] {
        try await model.installedModels()
    }

    func answer(model name: String, messages: [ChatMessage], format: JSONValue, timeout: TimeInterval) async throws -> String {
        if messages[0].content.contains("Pick the topic folder") {
            let hook = state.withLock { state in
                state.topicCalls += 1
                return state.topicCalls == 1 ? state.onFirstTopic : state.onLaterTopic
            }
            await hook?()
        }
        return try await model.answer(model: name, messages: messages, format: format, timeout: timeout)
    }
}
