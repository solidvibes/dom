import DomCore
@testable import DomSorting
import Foundation
import Synchronization
import Testing

struct ReadingBudgetTests {
    let today = Day(year: 2026, month: 10, day: 31)!
    let employers = (1...60).map { "Work/Company \($0)" }

    func tokens(_ text: String) -> Int { (text.count + 3) / 4 }

    func small(contextTokens: Int = 3_000) -> ReadingBudget {
        .small(contextTokens: contextTokens, reservedOutputTokens: 800) { tokens($0) }
    }

    @Test func fullBudgetIsTodaysRequest() async {
        let folders = ["Apartment", "Work"] + employers + ["Zoo"]
        let plain = ReadingRequest(topics: .starter, folders: folders, today: today)
        let full = ReadingRequest(topics: .starter, folders: folders, today: today, budget: .full, placeUses: ["Work/Company 60": 9])
        #expect(full.places == plain.places)
        #expect(full.systemPrompt == plain.systemPrompt)
        #expect(full.schema == plain.schema)
        #expect(plain.places.count == 100)

        let text = String(repeating: "a", count: 20_000) + "Rechtsbehelfsbelehrung"
        let old = "<document>\n" + String(text.prefix(12_000 - 2_000 - ReadingRequest.gap.count)) + ReadingRequest.gap + text.suffix(2_000) + "\n</document>"
        #expect(plain.userMessage(text: text) == old)
        #expect(await full.fittedUserMessage(text: text) == old)
        #expect(await full.fittedUserMessage(text: "Short letter") == plain.userMessage(text: "Short letter"))
        #expect(!ReadingBudget.full.retryRebuilds)
    }

    @Test func aSmallBudgetKeepsEveryTopFolderThenTheMostUsedPlaces() {
        let folders = ["Apartment", "Work", "Zoo"] + employers
        let uses = ["Work/Company 50": 7, "Work/Company 51": 3, "Work/Company 2": 3]
        let request = ReadingRequest(
            topics: .starter, folders: folders, today: today,
            budget: ReadingBudget(maxPlaces: 6, maxCharacters: 1_000, endCharacters: 100, ranksPlacesByUse: true), placeUses: uses
        )
        let tops = Set(ReadingRequest.roots(of: request.places))
        #expect(request.places.count == 6)
        #expect(tops.isSuperset(of: ["Apartment", "Work", "Zoo"]))
        #expect(request.places.contains("Work/Company 50"))
        #expect(request.places.contains("Work/Company 2"))
        #expect(request.places.contains("Work/Company 51"))
        #expect(!request.places.contains("Work/Company 1"))
    }

    @Test func placesKeepTheirOrderWhenUseDoesNotRank() {
        let request = ReadingRequest(
            topics: .starter, folders: ["Apartment", "Work"] + employers, today: today,
            budget: ReadingBudget(maxPlaces: 5, maxCharacters: 1_000, endCharacters: 100), placeUses: ["Work/Company 50": 7]
        )
        #expect(!request.places.contains("Work/Company 50"))
    }

    @Test func moreTopFoldersThanPlacesKeepsAllOfThem() {
        let request = ReadingRequest(
            topics: .starter, folders: ["Apartment", "Holidays", "Other"], today: today,
            budget: ReadingBudget(maxPlaces: 1, maxCharacters: 1_000, endCharacters: 100, ranksPlacesByUse: true)
        )
        #expect(ReadingRequest.roots(of: request.places) == request.places)
        #expect(request.places.contains("Other"))
    }

    @Test func theLetterShrinksUntilThePromptAndTheAnswerFit() async {
        let request = ReadingRequest(topics: .starter, folders: ["Apartment", "Holidays", "Other"], today: today, budget: small())
        let text = String(repeating: "Strom ", count: 6_000) + "Rechtsbehelfsbelehrung"
        let message = await request.fittedUserMessage(text: text)
        let whole = request.systemPrompt + "\n" + String(decoding: try! JSONEncoder().encode(request.schema), as: UTF8.self) + "\n" + message
        #expect(tokens(whole) <= 3_000 - 800)
        #expect(message.contains("left out"))
        #expect(message.contains("Rechtsbehelfsbelehrung"))
        #expect(message.count < ReadingRequest.maxCharacters)
    }

    @Test func aLetterThatFitsIsNotCut() async {
        let request = ReadingRequest(topics: .starter, folders: ["Apartment"], today: today, budget: small(contextTokens: 8_000))
        #expect(await request.fittedUserMessage(text: "Short letter") == request.userMessage(text: "Short letter"))
    }

    @Test func aPromptThatCannotFitStopsAtTheFloor() async {
        let request = ReadingRequest(topics: .starter, folders: ["Apartment"], today: today, budget: small(contextTokens: 900))
        let message = await request.fittedUserMessage(text: String(repeating: "a", count: 5_000))
        #expect(message.count < 400)
    }

    @Test func aRetryRebuildsFromTheLetterAndTheProblem() async throws {
        let h = try Harness()
        try h.inboxFile("A.pdf", "A nonsense made-up letter")
        let reader = BudgetedReader(model: h.model, budget: small(contextTokens: 8_000))
        let sorter = Sorter(
            settings: h.settings, documentReader: reader, toDoWriter: h.toDo, textReader: FakeTextReader(),
            readiness: FileReadiness(stabilityInterval: .zero), now: { Harness.today }
        )
        await sorter.sortInbox()

        let calls = h.model.calls
        #expect(calls.count == 2)
        #expect(calls[1].map(\.role) == ["system", "user", "user"])
        #expect(calls[1][0] == calls[0][0] && calls[1][1] == calls[0][1])
        #expect(calls[1][2].content.contains("the field sender is missing"))
    }

    @Test func aFullBudgetRetryKeepsTheEarlierAnswer() async throws {
        let h = try Harness()
        try h.inboxFile("A.pdf", "A nonsense made-up letter")
        await h.sorter().sortInbox()
        #expect(h.model.calls[1].map(\.role) == ["system", "user", "assistant", "user"])
    }

    @Test func theSorterAsksTheReaderForItsModelsBudget() async throws {
        let h = try Harness()
        try h.inboxFile("A.pdf", "Made-up electricity bill")
        let reader = BudgetedReader(model: h.model, budget: ReadingBudget(maxPlaces: 3, maxCharacters: 500, endCharacters: 50))
        let sorter = Sorter(
            settings: h.settings, documentReader: reader, toDoWriter: h.toDo, textReader: FakeTextReader(),
            readiness: FileReadiness(stabilityInterval: .zero), now: { Harness.today }
        )
        await sorter.sortInbox()
        #expect(reader.asked == ["mistral"])
        let prompt = try #require(h.model.calls.first?.first?.content)
        #expect(prompt.contains("- Apartment"))
        #expect(!prompt.contains("- Apartment/Rent"))
    }

    @Test func theRouterForwardsTheBudgetByModel() {
        let apple = BudgetedReader(model: FakeModel(), budget: small())
        let router = ModelRouter(locals: [.init(id: "Apple's AI (on device)", ready: { true }, reader: apple)], ollama: FakeModel())
        #expect(router.budget(for: "Apple's AI (on device)").retryRebuilds)
        #expect(router.budget(for: "mistral").maxPlaces == 100)
    }
}

final class BudgetedReader: DocumentReading {
    private let model: FakeModel
    private let budget: ReadingBudget
    private let seen = Mutex<[String]>([])

    init(model: FakeModel, budget: ReadingBudget) {
        self.model = model
        self.budget = budget
    }

    var asked: [String] { seen.withLock { $0 } }

    func installedModels() async throws -> [String] { try await model.installedModels() }

    func answer(model name: String, messages: [ChatMessage], format: JSONValue, timeout: TimeInterval) async throws -> String {
        try await model.answer(model: name, messages: messages, format: format, timeout: timeout)
    }

    func budget(for model: String) -> ReadingBudget {
        seen.withLock { $0.append(model) }
        return budget
    }
}
