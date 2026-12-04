import CryptoKit
import DomCore
@testable import DomSorting
import Foundation
import Synchronization
import Testing

final class FakeGuesser: DocumentReading {
    private struct State {
        var reachable = true
        var installed = ["mistral:latest"]
        var topic: String? = "Insurance"
        var scripted: [String] = []
        var timeout = false
        var onCall: (@Sendable (Int) -> Void)?
        var calls: [[ChatMessage]] = []
    }

    private let state = Mutex(State())

    var reachable: Bool {
        get { state.withLock { $0.reachable } }
        set { state.withLock { $0.reachable = newValue } }
    }

    var installed: [String] {
        get { state.withLock { $0.installed } }
        set { state.withLock { $0.installed = newValue } }
    }

    /// What it answers when `scripted` is empty.
    var topic: String? {
        get { state.withLock { $0.topic } }
        set { state.withLock { $0.topic = newValue } }
    }

    /// Answers handed out first, one per call.
    var scripted: [String] {
        get { state.withLock { $0.scripted } }
        set { state.withLock { $0.scripted = newValue } }
    }

    var timeout: Bool {
        get { state.withLock { $0.timeout } }
        set { state.withLock { $0.timeout = newValue } }
    }

    /// Runs before each call, with the number of calls so far (this one included).
    var onCall: (@Sendable (Int) -> Void)? {
        get { state.withLock { $0.onCall } }
        set { state.withLock { $0.onCall = newValue } }
    }

    var calls: [[ChatMessage]] { state.withLock { $0.calls } }

    func installedModels() async throws -> [String] {
        guard reachable else { throw OllamaError.unreachable }
        return installed
    }

    func answer(model: String, messages: [ChatMessage], format: JSONValue, timeout: TimeInterval) async throws -> String {
        let (count, onCall) = state.withLock { state in
            state.calls.append(messages)
            return (state.calls.count, state.onCall)
        }
        onCall?(count)
        return try state.withLock { state throws(OllamaError) in
            guard state.reachable else { throw OllamaError.unreachable }
            if state.timeout { throw OllamaError.timeout }
            if !state.scripted.isEmpty { return state.scripted.removeFirst() }
            return #"{"topic": "\#(state.topic ?? "none")"}"#
        }
    }
}

struct TidyUpkeepTests {
    let h: Harness
    let store: DetailsStore
    let guesser = FakeGuesser()

    init() throws {
        h = try Harness()
        store = DetailsStore(folder: h.folder)
        try FileManager.default.createDirectory(at: h.folder.root.appending(path: "Car/Kestrel"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: h.folder.root.appending(path: "Work/Norvik GmbH/Misc"), withIntermediateDirectories: true)
    }

    private static func id(_ number: Int) -> DocumentID {
        DocumentID(hex: SHA256.hash(data: Data("made-up letter \(number)".utf8)).map { String(format: "%02x", $0) }.joined())!
    }

    @discardableResult
    func letter(
        _ number: Int, in folderName: String, state: DocumentState = .filed, text: String? = "A made-up letter about a premium",
        addressee: String? = nil
    ) throws -> DocumentID {
        let id = Self.id(number)
        var details = DocumentDetails(
            id: id, state: state, folder: folderName, fileName: "Letter \(number).pdf", fileSize: 10,
            originalFileName: "Letter \(number).pdf", addedAt: Harness.today.addingTimeInterval(Double(number))
        )
        details.sender = "Kestrel"
        details.type = "Premium"
        details.subject = "Car"
        details.addressee = addressee
        // Already read for cards, so the sorter's only model calls here are the tidy guesses.
        details.cardsRead = Harness.today
        try store.write(details)
        if let text { try store.writeText(text, for: id) }
        return id
    }

    func upkeep() -> TidyUpkeep {
        TidyUpkeep(folder: h.folder, store: store, reader: guesser)
    }

    @discardableResult
    func run(
        failed: inout Set<DocumentID>, model: String? = "mistral", shouldStop: @escaping @Sendable () async -> Bool = { false }
    ) async throws -> TidyUpkeep.Outcome {
        var checked: [DocumentID: TidyUpkeep.NumberCheck] = [:]
        return try await upkeep().run(model: { model }, timeout: 5, failed: &failed, checked: &checked, shouldStop: shouldStop)
    }

    func run() async throws -> TidyUpkeep.Outcome {
        var failed = Set<DocumentID>()
        return try await run(failed: &failed)
    }

    func run(checked: inout [DocumentID: TidyUpkeep.NumberCheck]) async throws -> TidyUpkeep.Outcome {
        var failed = Set<DocumentID>()
        return try await upkeep().run(model: { "mistral" }, timeout: 5, failed: &failed, checked: &checked, shouldStop: { false })
    }

    // MARK: Guesses

    @Test func guessesATopicForALetterInAnOldFolder() async throws {
        let id = try letter(1, in: "Car/Kestrel")
        let outcome = try await run()
        #expect(outcome.guessed == 1)
        let guess = try #require(TidyGuesses.read(in: h.folder)[id])
        #expect(guess == TidyGuess(folder: "Car/Kestrel", topic: "Insurance", list: TidyGuesses.listHash(TopicList.starter.topics["Car"]!)))
    }

    @Test func theFileHoldsTheDocumentedShape() async throws {
        let id = try letter(1, in: "Car/Kestrel")
        try letter(2, in: "Car/Kestrel")
        guesser.scripted = [#"{"topic": "Insurance"}"#, #"{"topic": "none"}"#]
        _ = try await run()
        let data = try Data(contentsOf: h.folder.tidyURL)
        let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(root["schema"] as? Int == 1)
        let guesses = try #require(root["guesses"] as? [String: [String: Any]])
        #expect(guesses.count == 2)
        let first = try #require(guesses[id.hex])
        #expect(first["folder"] as? String == "Car/Kestrel")
        #expect(first["topic"] as? String == "Insurance")
        #expect(first["list"] as? String == TidyGuesses.listHash(TopicList.starter.topics["Car"]!))
        let second = try #require(guesses[Self.id(2).hex])
        #expect(second["topic"] is NSNull, "No topic is written as null")
    }

    @Test func theModelSeesTheAreasTopicsTheDetailsAndTheText() async throws {
        try letter(1, in: "Car/Kestrel", text: "Dear owner, your premium is due")
        _ = try await run()
        let messages = try #require(guesser.calls.first)
        #expect(messages[0].content.contains("- Repairs & Service"))
        #expect(!messages[0].content.contains("- Rent"), "Only the area's own topics are offered")
        #expect(messages[1].content == "Sender: Kestrel\nType: Premium\nSubject: Car\n<document>\nDear owner, your premium is due\n</document>")
    }

    @Test func aLetterWithoutSavedTextIsAskedAboutByItsDetails() async throws {
        try letter(1, in: "Car/Kestrel", text: nil)
        _ = try await run()
        #expect(try #require(guesser.calls.first)[1].content == "Sender: Kestrel\nType: Premium\nSubject: Car")
    }

    @Test func workLettersChooseFromTheWorkTopics() async throws {
        try letter(1, in: "Work/Norvik GmbH/Misc")
        guesser.topic = "Payroll"
        let outcome = try await run()
        #expect(outcome.guessed == 1)
        #expect(try #require(guesser.calls.first)[0].content.contains("- Certificates"))
    }

    @Test func onlyFiledLettersInOldFoldersWithTopicsAreAsked() async throws {
        try letter(1, in: "Car/Insurance")
        try letter(2, in: "Car")
        try letter(3, in: "Work/Norvik GmbH")
        try letter(4, in: "Car/Kestrel", state: .ready)
        try letter(5, in: "Inbox", state: .ready)
        try letter(6, in: "Other/Misc")
        try letter(7, in: "Apartment/Insurance")
        try FileManager.default.createDirectory(at: h.folder.root.appending(path: "Other/Misc"), withIntermediateDirectories: true)
        let outcome = try await run()
        #expect(guesser.calls.isEmpty, "None of these is a filed letter in an old folder whose area has topics")
        #expect(outcome == TidyUpkeep.Outcome())
        #expect(!FileManager.default.fileExists(atPath: h.folder.tidyURL.path(percentEncoded: false)))
    }

    @Test func atMost20LettersPerRun() async throws {
        for number in 1...25 { try letter(number, in: "Car/Kestrel") }
        var failed = Set<DocumentID>()
        let first = try await run(failed: &failed)
        #expect(first.guessed == 20)
        #expect(guesser.calls.count == 20)
        let second = try await run(failed: &failed)
        #expect(second.guessed == 5)
        #expect(guesser.calls.count == 25)
        #expect(TidyGuesses.read(in: h.folder).guesses.count == 25)
        let third = try await run(failed: &failed)
        #expect(third == TidyUpkeep.Outcome())
        #expect(guesser.calls.count == 25)
    }

    // MARK: Bad answers

    @Test func aBadAnswerIsSentBackOnceThenTheNextOneCounts() async throws {
        let id = try letter(1, in: "Car/Kestrel")
        guesser.scripted = [#"{"topic": "Kestrel"}"#, #"{"topic": "Fines"}"#]
        let outcome = try await run()
        #expect(outcome.guessed == 1 && outcome.failed == 0)
        #expect(guesser.calls.count == 2)
        let retry = try #require(guesser.calls.last)
        #expect(retry.count == 4 && retry[2].role == "assistant" && retry[3].content.contains("did not check out"))
        #expect(TidyGuesses.read(in: h.folder)[id]?.topic == "Fines")
    }

    @Test func twoBadAnswersMakeNoGuessAndItIsNotAskedAgainThisRun() async throws {
        let id = try letter(1, in: "Car/Kestrel")
        guesser.scripted = ["{}", "nonsense"]
        var failed = Set<DocumentID>()
        let outcome = try await run(failed: &failed)
        #expect(outcome.failed == 1)
        #expect(failed == [id])
        #expect(TidyGuesses.read(in: h.folder)[id] == nil)

        let again = try await run(failed: &failed)
        #expect(again == TidyUpkeep.Outcome())
        #expect(guesser.calls.count == 2, "Tried again only after a restart, when `failed` is empty")
        _ = try await run()
        #expect(guesser.calls.count == 3)
    }

    @Test func aTimeoutStopsTheRunAndMarksTheLetter() async throws {
        let id = try letter(1, in: "Car/Kestrel")
        try letter(2, in: "Car/Kestrel")
        guesser.timeout = true
        var failed = Set<DocumentID>()
        let outcome = try await run(failed: &failed)
        #expect(outcome.stopped && outcome.failed == 1)
        #expect(failed == [id])
        #expect(guesser.calls.count == 1)
    }

    // MARK: Stale guesses

    @Test func aGuessIsDroppedWhenItsLetterLeftThatFolder() async throws {
        let id = try letter(1, in: "Car/Kestrel")
        _ = try await run()
        #expect(TidyGuesses.read(in: h.folder)[id] != nil)

        var details = try #require(try store.read(id))
        details.folder = "Car/Insurance"
        try store.write(details)
        let outcome = try await run()
        #expect(outcome.pruned == 1)
        #expect(TidyGuesses.read(in: h.folder).isEmpty)
    }

    @Test func aGuessForALetterThatIsNoLongerFiledOrIsGoneIsDropped() async throws {
        let moved = try letter(1, in: "Car/Kestrel")
        let gone = try letter(2, in: "Car/Kestrel")
        _ = try await run()
        var details = try #require(try store.read(moved))
        details.state = .ready
        try store.write(details)
        try store.delete(gone)
        let outcome = try await run()
        #expect(outcome.pruned == 2)
        #expect(TidyGuesses.read(in: h.folder).isEmpty)
    }

    @Test func aNoneGuessIsAskedAgainWhenTheListGrows() async throws {
        let id = try letter(1, in: "Car/Kestrel")
        guesser.topic = nil
        _ = try await run()
        #expect(TidyGuesses.read(in: h.folder)[id]?.topic == nil)
        #expect(TidyGuesses.read(in: h.folder)[id] != nil)
        _ = try await run()
        #expect(guesser.calls.count == 1, "The same list isn't asked twice")

        try TopicStore(folder: h.folder).add(FolderPath(path: "Car/Parking")!)
        guesser.topic = "Parking"
        let outcome = try await run()
        #expect(outcome.guessed == 1)
        #expect(guesser.calls.count == 2)
        #expect(TidyGuesses.read(in: h.folder)[id]?.topic == "Parking")
    }

    @Test func aFolderThatBecameATopicIsNotOldAnyMore() async throws {
        try letter(1, in: "Car/Kestrel")
        try TopicStore(folder: h.folder).add(FolderPath(path: "Car/Kestrel")!)
        _ = try await run()
        #expect(guesser.calls.isEmpty)
    }

    // MARK: Pacing

    @Test func stopsBetweenLettersWhenAskedTo() async throws {
        for number in 1...5 { try letter(number, in: "Car/Kestrel") }
        let asked = Mutex(0)
        var failed = Set<DocumentID>()
        let outcome = try await run(failed: &failed, shouldStop: {
            asked.withLock { asked in
                asked += 1
                return asked > 2
            }
        })
        #expect(outcome.stopped)
        #expect(outcome.guessed == 2)
        #expect(guesser.calls.count == 2)
        #expect(TidyGuesses.read(in: h.folder).guesses.count == 2, "What was guessed before stopping is kept")
    }

    @Test func nothingIsAskedWhenOllamaDoesNotAnswer() async throws {
        try letter(1, in: "Car/Kestrel")
        var failed = Set<DocumentID>()
        let outcome = try await run(failed: &failed, model: nil)
        #expect(outcome.waitingForModel)
        #expect(guesser.calls.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: h.folder.tidyURL.path(percentEncoded: false)))
    }

    @Test func ollamaGoingAwayMidRunKeepsWhatWasGuessed() async throws {
        try letter(1, in: "Car/Kestrel")
        try letter(2, in: "Car/Kestrel")
        guesser.onCall = { [guesser] count in if count == 2 { guesser.reachable = false } }
        let outcome = try await run()
        #expect(outcome.guessed == 1 && outcome.waitingForModel)
        #expect(TidyGuesses.read(in: h.folder).guesses.count == 1)
    }

    // MARK: Moves nothing

    @Test func noDocumentOrDetailsFileIsTouched() async throws {
        let id = try letter(1, in: "Car/Kestrel")
        try Data("A made-up filed letter".utf8).write(to: h.folder.root.appending(path: "Car/Kestrel/Letter 1.pdf"))
        try Data("The owner's own file".utf8).write(to: h.folder.root.appending(path: "Car/Kestrel/Mine.pdf"))
        try Data("A made-up letter in Inbox".utf8).write(to: h.inboxURL("Scan.pdf"))
        try SuggestionTag.add("Car", to: h.inboxURL("Scan.pdf"))
        let before = try snapshot()
        let detailsBefore = try Data(contentsOf: h.folder.detailsURL(for: id))

        _ = try await run()
        #expect(try snapshot() == before, "Not a file moved, renamed, tagged or changed; only tidy.json is new")
        #expect(try Data(contentsOf: h.folder.detailsURL(for: id)) == detailsBefore)
        #expect(FileManager.default.fileExists(atPath: h.folder.tidyURL.path(percentEncoded: false)))
    }

    /// Every file and folder name with its bytes' hash and its Finder tags, except `.dom/tidy.json`.
    private func snapshot() throws -> [String: String] {
        let root = h.folder.root.standardizedFileURL.path(percentEncoded: false)
        let enumerator = try #require(FileManager.default.enumerator(at: h.folder.root, includingPropertiesForKeys: [.isRegularFileKey, .tagNamesKey]))
        var entries: [String: String] = [:]
        for case let url as URL in enumerator {
            let path = String(url.standardizedFileURL.path(percentEncoded: false).dropFirst(root.count))
            guard !path.hasSuffix(".dom/tidy.json") else { continue }
            let values = try url.resourceValues(forKeys: [.isRegularFileKey, .tagNamesKey])
            let tags = (values.tagNames ?? []).sorted().joined(separator: ",")
            entries[path] = values.isRegularFile == true ? SHA256.hash(data: try Data(contentsOf: url)).description + tags : "folder" + tags
        }
        return entries
    }

    // MARK: To rules

    static let company = "Muster Atelier"
    static let toCompany = "Muster Atelier GmbH\nHauptstr. 1\nDear Sir or Madam, your made-up tax notice"

    /// A made-up company folder (with the topic Tax when `topics`) and the owner's To rule for it.
    @discardableResult
    func addCompany(topics: Bool = false) throws -> SortingRule {
        try FileManager.default.createDirectory(at: h.folder.root.appending(path: Self.company), withIntermediateDirectories: true)
        if topics { try TopicStore(folder: h.folder).addTopic("Tax", to: Self.company) }
        let rule = SortingRule(kind: .to, name: Self.company, folder: FolderPath(path: Self.company)!)
        try RuleStore(folder: h.folder).add(rule)
        return rule
    }

    func addressee(_ name: String?) -> String {
        name.map { #"{"addressee": "\#($0)"}"# } ?? #"{"addressee": null}"#
    }

    @Test func aLetterWhoseDetailsNameTheCompanyGetsARuleGuessWithoutAQuestion() async throws {
        try addCompany()
        let id = try letter(1, in: "Bank & Tax/Tax", addressee: "Muster Atelier GmbH")
        let outcome = try await run()
        #expect(guesser.calls.isEmpty)
        #expect(outcome.ruled == 1)
        let rules = RuleStore(folder: h.folder).read()
        #expect(TidyGuesses.read(in: h.folder)[rule: id] == RuleGuess(
            folder: "Bank & Tax/Tax", rules: rules.fingerprint, list: TidyGuesses.listHash([]), addressee: "Muster Atelier GmbH", to: "Muster Atelier"
        ))
        #expect(try await run() == TidyUpkeep.Outcome(), "Nothing changes the second time")
    }

    @Test func anOlderLetterIsAskedItsAddresseeOnlyWhenARuleNameIsInItsText() async throws {
        try addCompany()
        let asked = try letter(1, in: "Bank & Tax/Tax", text: Self.toCompany)
        let other = try letter(2, in: "Bank & Tax/Tax", text: "A made-up letter to someone else")
        try letter(3, in: "Bank & Tax/Tax", text: nil)
        guesser.scripted = [addressee("Muster Atelier GmbH")]
        let outcome = try await run()
        #expect(guesser.calls.count == 1)
        let messages = try #require(guesser.calls.first)
        #expect(messages[0].content.contains("Who is this letter addressed to?"))
        #expect(messages[1].content == "<document>\n\(Self.toCompany)\n</document>")
        #expect(outcome.ruled == 1)
        let guesses = TidyGuesses.read(in: h.folder)
        #expect(guesses[rule: asked]?.to == "Muster Atelier")
        #expect(guesses[rule: asked]?.addressee == "Muster Atelier GmbH")
        #expect(guesses[rule: other] == nil)

        _ = try await run()
        #expect(guesser.calls.count == 1, "The addressee is kept in the guess")
    }

    @Test func noAddresseeIsKeptAndAskedAgainOnlyWhenTheRulesChange() async throws {
        try addCompany()
        let id = try letter(1, in: "Bank & Tax/Tax", text: Self.toCompany)
        guesser.scripted = [addressee(nil)]
        _ = try await run()
        let guess = try #require(TidyGuesses.read(in: h.folder)[rule: id])
        #expect(guess.to == nil && guess.addressee == nil)
        _ = try await run()
        #expect(guesser.calls.count == 1)

        try RuleStore(folder: h.folder).add(SortingRule(kind: .from, name: "Finanzamt", folder: FolderPath(path: "Bank & Tax")!))
        guesser.scripted = [addressee("Muster Atelier")]
        _ = try await run()
        #expect(guesser.calls.count == 2)
        #expect(TidyGuesses.read(in: h.folder)[rule: id]?.to == "Muster Atelier")
    }

    @Test func anAreaWithTopicsAsksTheTopicAndAsksAgainWhenItsTopicsChange() async throws {
        try addCompany(topics: true)
        let id = try letter(1, in: "Bank & Tax/Tax", addressee: "Muster Atelier")
        guesser.topic = "Tax"
        _ = try await run()
        #expect(guesser.calls.count == 1)
        #expect(try #require(guesser.calls.first)[0].content.contains("- Tax"))
        let guess = try #require(TidyGuesses.read(in: h.folder)[rule: id])
        #expect(guess.to == "Muster Atelier/Tax")
        #expect(guess.list == TidyGuesses.listHash(["Tax"]))
        _ = try await run()
        #expect(guesser.calls.count == 1)

        try TopicStore(folder: h.folder).addTopic("Bank", to: Self.company)
        guesser.topic = nil
        _ = try await run()
        #expect(guesser.calls.count == 2)
        #expect(TidyGuesses.read(in: h.folder)[rule: id]?.to == "Muster Atelier", "No topic fits: the area itself")
    }

    @Test func aLetterAlreadyInTheRulesFolderOrRuledByAFromRuleFirstGetsNoRuleGuess() async throws {
        try addCompany(topics: true)
        let inside = try letter(1, in: "Muster Atelier/Tax", addressee: "Muster Atelier")
        let rules = RuleStore(folder: h.folder)
        let kestrel = SortingRule(kind: .from, name: "Kestrel", folder: FolderPath(path: "Car")!)
        try rules.add(kestrel)
        try rules.move(fromOffsets: IndexSet(integer: 1), toOffset: 0)
        let fromFirst = try letter(2, in: "Bank & Tax/Tax", addressee: "Muster Atelier")
        try FileManager.default.createDirectory(at: h.folder.root.appending(path: "Muster Atelier/Tax"), withIntermediateDirectories: true)
        _ = try await run()
        #expect(guesser.calls.isEmpty)
        #expect(TidyGuesses.read(in: h.folder)[rule: inside] == nil)
        #expect(TidyGuesses.read(in: h.folder)[rule: fromFirst] == nil)
    }

    @Test func ruleGuessesAreDroppedWhenTheLetterLeavesOrTheRuleGoes() async throws {
        let rule = try addCompany()
        let moved = try letter(1, in: "Bank & Tax/Tax", addressee: "Muster Atelier")
        try letter(2, in: "Bank & Tax/Tax", addressee: "Muster Atelier")
        _ = try await run()
        #expect(TidyGuesses.read(in: h.folder).ruleGuesses.count == 2)

        var details = try #require(try store.read(moved))
        details.folder = "Muster Atelier"
        try store.write(details)
        let outcome = try await run()
        #expect(outcome.pruned == 1)
        #expect(TidyGuesses.read(in: h.folder).ruleGuesses.count == 1)

        try RuleStore(folder: h.folder).remove(id: rule.id)
        #expect(try await run().pruned == 1)
        #expect(TidyGuesses.read(in: h.folder).isEmpty)
    }

    @Test func ruleQuestionsShareTheBudgetAndComeFirst() async throws {
        try addCompany()
        for number in 1...15 { try letter(number, in: "Bank & Tax/Tax", text: Self.toCompany) }
        for number in 16...25 { try letter(number, in: "Car/Kestrel") }
        guesser.scripted = Array(repeating: addressee("Muster Atelier"), count: 15)
        var failed = Set<DocumentID>()
        let first = try await run(failed: &failed)
        #expect(guesser.calls.count == 20)
        #expect(first.ruled == 15)
        #expect(first.guessed == 5)
        let second = try await run(failed: &failed)
        #expect(second.guessed == 5)
        #expect(guesser.calls.count == 25)
    }

    @Test func ruleQuestionsStopWhenAskedTo() async throws {
        try addCompany()
        for number in 1...3 { try letter(number, in: "Bank & Tax/Tax", text: Self.toCompany) }
        guesser.scripted = Array(repeating: addressee("Muster Atelier"), count: 3)
        let asked = Mutex(0)
        var failed = Set<DocumentID>()
        let outcome = try await run(failed: &failed, shouldStop: {
            asked.withLock { asked in
                asked += 1
                return asked > 1
            }
        })
        #expect(outcome.stopped)
        #expect(guesser.calls.count == 1)
        #expect(TidyGuesses.read(in: h.folder).ruleGuesses.count == 1)
    }

    @Test func aBadAddresseeAnswerIsSentBackOnce() async throws {
        try addCompany()
        let id = try letter(1, in: "Bank & Tax/Tax", text: Self.toCompany)
        guesser.scripted = [#"{"name": "x"}"#, addressee("Muster Atelier")]
        _ = try await run()
        #expect(guesser.calls.count == 2)
        #expect(try #require(guesser.calls.last)[3].content.contains("did not check out"))
        #expect(TidyGuesses.read(in: h.folder)[rule: id]?.to == "Muster Atelier")
    }

    @Test func theRuleStepWritesNoDetailsAndMovesNothing() async throws {
        try addCompany(topics: true)
        let id = try letter(1, in: "Bank & Tax/Tax", text: Self.toCompany)
        try FileManager.default.createDirectory(at: h.folder.root.appending(path: "Bank & Tax/Tax"), withIntermediateDirectories: true)
        try Data("A made-up filed letter".utf8).write(to: h.folder.root.appending(path: "Bank & Tax/Tax/Letter 1.pdf"))
        guesser.scripted = [addressee("Muster Atelier"), #"{"topic": "Tax"}"#]
        let before = try snapshot()
        let detailsBefore = try Data(contentsOf: h.folder.detailsURL(for: id))
        _ = try await run()
        #expect(TidyGuesses.read(in: h.folder)[rule: id]?.to == "Muster Atelier/Tax")
        #expect(try snapshot() == before)
        #expect(try Data(contentsOf: h.folder.detailsURL(for: id)) == detailsBefore)
    }

    // MARK: In the sorter

    private func sorter(model: DocumentReading? = nil, now: Date = Harness.today) -> Sorter {
        Sorter(
            settings: h.settings, documentReader: model ?? guesser, toDoWriter: h.toDo, textReader: FakeTextReader(),
            readiness: FileReadiness(stabilityInterval: .zero), now: { now }
        )
    }

    @Test func theSorterGuessesAtTheEndOfAPassAndNotAgainWithin10Minutes() async throws {
        try letter(1, in: "Car/Kestrel")
        let sorter = sorter()
        await sorter.sortInbox()
        #expect(guesser.calls.count == 1)

        try letter(2, in: "Car/Kestrel")
        await sorter.sortInbox()
        #expect(guesser.calls.count == 1, "Its own 10-minute timer hasn't run out")

        let later = self.sorter(now: Harness.today.addingTimeInterval(11 * 60))
        await later.sortInbox()
        #expect(guesser.calls.count == 2)
        #expect(TidyGuesses.read(in: h.folder).guesses.count == 2)
    }

    @Test func theSorterDoesNotGuessWhileAnInboxLetterWaits() async throws {
        try letter(1, in: "Car/Kestrel")
        try h.inboxFile("Scan.pdf", "A made-up letter")
        // The model answers for the Inbox letter only once; the guesser's calls would show a tidy call.
        let sorter = sorter(model: BlockedModel())
        await sorter.sortInbox()
        #expect(guesser.calls.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: h.folder.tidyURL.path(percentEncoded: false)))
    }

    @Test func theSorterDoesNotGuessWhileAReadAgainWaits() async throws {
        let id = try letter(1, in: "Car/Kestrel")
        var details = try #require(try store.read(id))
        details.readAgain = Harness.today
        try store.write(details)
        let sorter = sorter(model: BlockedModel())
        await sorter.sortInbox()
        #expect(guesser.calls.isEmpty)
    }

    @Test func theSorterDoesNotGuessWithoutAModel() async throws {
        try letter(1, in: "Car/Kestrel")
        h.settings.model = nil
        await sorter().sortInbox()
        #expect(guesser.calls.isEmpty)
    }

    @Test func theSorterDoesNotGuessWhenPaused() async throws {
        try letter(1, in: "Car/Kestrel")
        let sorter = sorter()
        await sorter.pause(.paused)
        await sorter.sortInbox()
        #expect(guesser.calls.isEmpty)
    }

    @Test func theSorterTriesAgainAtItsNextPassWhenOllamaWasAway() async throws {
        try letter(1, in: "Car/Kestrel")
        guesser.reachable = false
        let sorter = sorter()
        await sorter.sortInbox()
        #expect(guesser.calls.isEmpty)
        guesser.reachable = true
        await sorter.sortInbox()
        #expect(guesser.calls.count == 1, "The timer didn't run while nothing could be asked")
    }

    // MARK: Numbers

    /// The made-up flat with its home contents insurance from a made-up insurer.
    @discardableResult
    func flat(number: String = "40-112-993") throws -> Card {
        let cards = CardStore(folder: h.folder)
        var card = try cards.create(kind: .home, title: "Flat Lindenstraße", inTopFolder: "Apartment")
        card.file.setValue("Heimschutz", atLine: try #require(card.slot("homeContents")?.field("insurer")).line)
        card.file.setValue(number, atLine: try #require(card.slot("homeContents")?.field("policyNumber")).line)
        return try cards.write(card)
    }

    /// A filed letter from the made-up insurer (or `sender`) with the given text.
    @discardableResult
    func numbered(
        _ number: Int, in folderName: String, text: String? = FixtureLetters.Numbered.homeContents.text, sender: String = "Heimschutz",
        accountNumber: AccountNumber? = nil, state: DocumentState = .filed
    ) throws -> DocumentID {
        try FileManager.default.createDirectory(at: h.folder.root.appending(path: folderName), withIntermediateDirectories: true)
        let id = try letter(number, in: folderName, state: state, text: text)
        var details = try #require(try store.read(id))
        details.sender = sender
        details.accountNumber = accountNumber
        try store.write(details)
        return id
    }

    var fingerprint: String {
        CardNumbers(cards: CardStore(folder: h.folder).cards(), letters: []).fingerprint
    }

    @Test func aFiledLetterWithAKnownNumberElsewhereGetsANumberGuessWithoutTheModel() async throws {
        let flat = try flat()
        let id = try numbered(1, in: "Bank & Tax/Insurance")
        let outcome = try await run()

        #expect(outcome.numbered == 1)
        #expect(guesser.calls.isEmpty, "Numbers need no model")
        let guess = try #require(TidyGuesses.read(in: h.folder)[number: id])
        #expect(guess == NumberGuess(folder: "Bank & Tax/Insurance", to: "Apartment/Insurance", card: flat.id, slot: "homeContents", numbers: fingerprint))
        let file = try String(contentsOf: h.folder.tidyURL, encoding: .utf8)
        #expect(file.contains("\"numberGuesses\""))
        #expect(!file.contains("40112993") && !file.contains("40-112-993"), "No number is stored in tidy.json")
    }

    @Test func aLetterFiledOnRequestWithACompanyOnlyNumberGetsNoNumberCard() async throws {
        let cards = CardStore(folder: h.folder)
        var card = try cards.create(kind: .home, title: "Flat Lindenstraße", inTopFolder: "Apartment")
        card.file.setValue("Lichtwerke", atLine: try #require(card.slot("homeContents")?.field("insurer")).line)
        card.file.setValue("40-112-993", atLine: try #require(card.slot("homeContents")?.field("policyNumber")).line)
        try cards.write(card)
        try FileManager.default.createDirectory(at: h.folder.root.appending(path: "Bank & Tax"), withIntermediateDirectories: true)
        let text = "Made-up electricity bill\n02.10. Lastschrift 40-112-993 15,00"
        let id = try DocumentID.of(fileAt: try h.inboxFile("Scan.pdf", text))
        try FileRequestStore(folder: h.folder).write(FileRequest(folder: "Bank & Tax", asked: Harness.today), for: id)
        await h.sorter().sortInbox()

        let details = try #require(try store.read(id))
        #expect(details.folder == "Bank & Tax")
        #expect(details.accountNumber?.ignored == true)
        guard case .known = CardNumbers(cards: cards.cards(), letters: []).reading(text: text, companies: ["Lichtwerke"]) else {
            Issue.record("the number counts through the company"); return
        }
        _ = try await run()
        #expect(TidyGuesses.read(in: h.folder).numberGuesses.isEmpty)
    }

    @Test func theDetailsLinkIsUsedWithoutTheText() async throws {
        let flat = try flat()
        let id = try numbered(
            1, in: "Bank & Tax/Insurance", text: nil,
            accountNumber: AccountNumber(shown: "40-112-993", field: "policyNumber", card: flat.id, slot: "homeContents")
        )
        _ = try await run()
        #expect(TidyGuesses.read(in: h.folder)[number: id]?.to == "Apartment/Insurance")
    }

    @Test func noneOfTheseABankStatementInboxAndLettersInPlaceGetNoNumberGuess() async throws {
        try flat()
        try numbered(1, in: "Bank & Tax/Insurance", accountNumber: AccountNumber(shown: "40-112-993", field: "policyNumber", ignored: true))
        try numbered(2, in: "Bank & Tax", text: FixtureLetters.Numbered.statement.text, sender: "Sparkasse Example")
        try numbered(3, in: DomFolder.inboxName, state: .ready)
        try numbered(4, in: "Apartment/Insurance")
        let outcome = try await run()
        #expect(outcome.numbered == 0)
        #expect(TidyGuesses.read(in: h.folder).numberGuesses.isEmpty)
    }

    @Test func aNumberGuessIsDroppedWhenTheLetterNoLongerMoves() async throws {
        try flat()
        let id = try numbered(1, in: "Bank & Tax/Insurance")
        _ = try await run()
        #expect(TidyGuesses.read(in: h.folder)[number: id] != nil)
        var details = try #require(try store.read(id))
        details.accountNumber = AccountNumber(shown: "40-112-993", field: "policyNumber", ignored: true)
        try store.write(details)
        let outcome = try await run()
        #expect(outcome.pruned == 1)
        #expect(TidyGuesses.read(in: h.folder)[number: id] == nil)
    }

    @Test func aLetterWithANumberGetsNoTopicOrRuleGuess() async throws {
        let flat = try flat()
        try RuleStore(folder: h.folder).add(SortingRule(kind: .to, name: "Muster Atelier", folder: FolderPath(path: "Other")!))
        let id = try numbered(1, in: "Car/Kestrel", text: FixtureLetters.Numbered.homeContents.text + "\nMuster Atelier")
        var old = TidyGuesses()
        old[id] = TidyGuess(folder: "Car/Kestrel", topic: "Insurance", list: TidyGuesses.listHash(TopicList.starter.topics["Car"]!))
        try old.write(in: h.folder)

        let outcome = try await run()
        #expect(guesser.calls.isEmpty)
        let guesses = TidyGuesses.read(in: h.folder)
        #expect(guesses[number: id]?.card == flat.id)
        #expect(guesses[id] == nil, "The old topic guess is dropped")
        #expect(guesses[rule: id] == nil)
        #expect(outcome.pruned == 1)
    }

    @Test func aTextNotReadableYetIsTriedAgain() async throws {
        let flat = try flat()
        let id = try numbered(1, in: "Bank & Tax/Insurance")
        let text = try String(contentsOf: h.folder.textURL(for: id), encoding: .utf8)
        try FileManager.default.removeItem(at: h.folder.textURL(for: id))
        var checked: [DocumentID: TidyUpkeep.NumberCheck] = [:]
        _ = try await run(checked: &checked)
        #expect(checked[id] == nil)

        try text.write(to: h.folder.textURL(for: id), atomically: true, encoding: .utf8)
        _ = try await run(checked: &checked)
        #expect(TidyGuesses.read(in: h.folder)[number: id]?.card == flat.id)
    }

    @Test func theTextIsMatchedAgainOnlyWhenTheCardsNumbersChange() async throws {
        var flat = try flat()
        let id = try numbered(1, in: "Bank & Tax/Insurance")
        var checked: [DocumentID: TidyUpkeep.NumberCheck] = [:]
        _ = try await run(checked: &checked)
        #expect(checked[id]?.link?.card == flat.id)
        try FileManager.default.removeItem(at: h.folder.textURL(for: id))

        _ = try await run(checked: &checked)
        #expect(TidyGuesses.read(in: h.folder)[number: id] != nil, "Checked already: the text isn't read again")

        flat.file.setValue("40-999-000", atLine: try #require(flat.slot("homeContents")?.field("policyNumber")).line)
        try CardStore(folder: h.folder).write(flat)
        _ = try await run(checked: &checked)
        #expect(TidyGuesses.read(in: h.folder)[number: id] == nil)
        #expect(checked[id]?.numbers != fingerprint, "The old link no longer counts")
    }
}

/// Unreachable for the Inbox work, so a pass is blocked and waiting letters stay waiting.
private struct BlockedModel: DocumentReading {
    func installedModels() async throws -> [String] { throw OllamaError.unreachable }
    func answer(model: String, messages: [ChatMessage], format: JSONValue, timeout: TimeInterval) async throws -> String {
        throw OllamaError.unreachable
    }
}
