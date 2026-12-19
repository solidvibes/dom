import DomCore
@testable import DomSorting
import Foundation
import Synchronization
import Testing

/// A stand-in for Mistral, Claude or Apple's AI: records every request and answers as `FakeModel` does, unless a
/// scripted failure is next. No network.
final class RecordingOnlineReader: DocumentReading {
    private struct State {
        var calls: [[ChatMessage]] = []
        var formats: [JSONValue] = []
        var script: [(any Error)?] = []
        var listed = [MistralReader.id, ClaudeReader.id]
    }

    private let state = Mutex(State())
    private let answers = FakeModel()

    var calls: [[ChatMessage]] { state.withLock { $0.calls } }

    /// Every message's text it was sent, and each answer shape as JSON.
    var texts: [String] {
        calls.flatMap { $0.map(\.content) }
            + state.withLock { $0.formats }.map { String(decoding: (try? JSONEncoder().encode($0)) ?? Data(), as: UTF8.self) }
    }

    /// One entry per call, from the front: an error to throw, or `nil` to answer.
    var script: [(any Error)?] {
        get { state.withLock { $0.script } }
        set { state.withLock { $0.script = newValue } }
    }

    var listed: [String] {
        get { state.withLock { $0.listed } }
        set { state.withLock { $0.listed = newValue } }
    }

    func installedModels() async throws -> [String] {
        listed
    }

    func answer(model: String, messages: [ChatMessage], format: JSONValue, timeout: TimeInterval) async throws -> String {
        let failure = state.withLock { state -> (any Error)? in
            state.calls.append(messages)
            state.formats.append(format)
            return state.script.isEmpty ? nil : state.script.removeFirst()
        }
        if let failure { throw failure }
        return try await answers.answer(model: model, messages: messages, format: format, timeout: timeout)
    }
}

/// A Sorter with a household choice, an online reader in its full router and a local-only router for every other step.
/// Each router has its own local reader, so a step handed the full router shows up in `firstReads`: on the Mac
/// Ollama's (`h.model`, and `local` for the steps), on the iPhone Apple's AI.
struct ChoiceSetup {
    static let reader = ReaderIdentity(id: "A-device", name: "Made-up device")

    let h: Harness
    let online = RecordingOnlineReader()
    let clock = TestClock()
    /// The full router's local reader: only first reads and Read again the gate keeps local.
    let firstReads: FakeModel
    /// The local-only router's reader: numbers, cards, tidy guesses and topic questions.
    let local = FakeModel()
    let place: ReadPlace

    init(place: ReadPlace = .mac, choice: ReadingChoice = ReadingChoice(reader: .mistral, ollamaModel: "mistral")) throws {
        h = try Harness()
        self.place = place
        if place == .mac {
            firstReads = h.model
        } else {
            firstReads = FakeModel()
            firstReads.installed = [ReaderKind.appleModel]
            local.installed = [ReaderKind.appleModel]
            h.model.reachable = false
        }
        h.settings = SorterSettings(
            folder: h.folder.root, model: MistralReader.id, answerTimeout: 5, choice: choice,
            localModel: place == .mac ? "mistral" : ReaderKind.appleModel, place: place
        )
    }

    /// On the iPhone the claimed scope, as Dom runs it there, unless a test asks for the Mac's whole pass.
    func sorter(apple: DocumentReading? = nil, wholePass: Bool = false) -> Sorter {
        let apple = apple ?? (place == .iPhone ? firstReads : nil)
        let full = ModelRouter(locals: [], apple: apple, mistral: online, claude: online, ollama: h.model)
        let localOnly = ModelRouter.localOnly(locals: [], apple: place == .iPhone ? local : nil, ollama: place == .mac ? local : h.model)
        let clock = clock
        return Sorter(
            settings: h.settings, documentReader: full, localReader: localOnly, toDoWriter: h.toDo, textReader: FakeTextReader(),
            readiness: FileReadiness(stabilityInterval: .zero), now: { clock.now },
            scope: place == .iPhone && !wholePass ? .claimed(installID: Self.reader.id) : .namedReader(Self.reader)
        )
    }

    /// One pass at each of these minutes after the start (the Mac's claim grace is 2 minutes, tidy guesses 10).
    func passes(_ sorter: Sorter, at minutes: [Double] = [0, 3]) async {
        for minute in minutes {
            clock.now = Harness.today.addingTimeInterval(minute * 60)
            await sorter.sortInbox()
        }
    }

    func details(named name: String) throws -> DocumentDetails? {
        try h.details().first { $0.originalFileName == name }
    }

    /// A letter filed in `folderName` with its text kept.
    @discardableResult
    func filed(_ text: String, in folderName: String, cardsRead: Bool = true, number: Int) throws -> DocumentDetails {
        let directory = h.folder.root.appending(path: folderName, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let name = "Letter \(number).pdf"
        let url = directory.appending(path: name, directoryHint: .notDirectory)
        try Data(text.utf8).write(to: url)
        var details = DocumentDetails(
            id: try DocumentID.of(fileAt: url), state: .filed, folder: folderName, fileName: name, fileSize: Int64(text.utf8.count),
            originalFileName: name, addedAt: Harness.today.addingTimeInterval(Double(number))
        )
        details.done = Done(renamed: true, tagged: true, reminder: true, event: true)
        details.sender = "Kestrel"
        details.type = "Premium"
        details.subject = "Car"
        if cardsRead { details.cardsRead = Harness.today }
        let store = DetailsStore(folder: h.folder)
        try store.write(details)
        try store.writeText(text, for: details.id)
        return details
    }
}

struct SorterGateTests {
    // MARK: The gate

    @Test func anAllowedLetterGoesOnlineAndSaysWhereItWasRead() async throws {
        let s = try ChoiceSetup()
        try s.h.inboxFile("Scan.pdf", "Made-up electricity bill")
        await s.passes(s.sorter())

        let details = try #require(try s.details(named: "Scan.pdf"))
        #expect(details.state == .ready)
        #expect(details.readWith == ReadWith(model: MistralReader.id, ocr: false, place: .mac))
        #expect(s.online.calls.count == 1)
        #expect(s.h.model.calls.isEmpty)
    }

    @Test(arguments: [
        "Made-up appointment at the Zahnarztpraxis Sonnenschein",
        "Made-up note: your Reisepass is ready",
    ])
    func healthAndIDWordsReadLocally(text: String) async throws {
        let s = try ChoiceSetup()
        try s.h.inboxFile("Scan.pdf", text)
        await s.passes(s.sorter())

        let details = try #require(try s.details(named: "Scan.pdf"))
        #expect(details.readWith == ReadWith(model: "mistral:latest", ocr: false, place: .mac))
        #expect(s.online.calls.isEmpty)
        #expect(s.h.model.calls.count == 1)
    }

    @Test func aCertainWalkToHealthReadsLocally() async throws {
        let s = try ChoiceSetup()
        try RuleStore(folder: s.h.folder).add(SortingRule(folder: FolderPath(path: "Health")!, when: .init(words: "Beihilfestelle")))
        try s.h.inboxFile("Scan.pdf", "Made-up notice from the Beihilfestelle Nord")
        await s.passes(s.sorter())

        #expect(try s.details(named: "Scan.pdf")?.readWith?.model == "mistral:latest")
        #expect(s.online.calls.isEmpty)
    }

    @Test func aFiledHealthLetterReadAgainStaysLocal() async throws {
        let s = try ChoiceSetup()
        var details = try s.filed("Made-up letter with nothing to give it away", in: "Health/Doctor", number: 1)
        details.readAgain = Harness.today
        try DetailsStore(folder: s.h.folder).write(details)
        await s.passes(s.sorter(), at: [0])

        let read = try #require(try DetailsStore(folder: s.h.folder).read(details.id))
        #expect(read.readAgain == nil)
        #expect(read.readWith == ReadWith(model: "mistral:latest", ocr: false, place: .mac))
        #expect(s.online.calls.isEmpty)
    }

    @Test func aFiledLetterElsewhereReadAgainGoesOnline() async throws {
        let s = try ChoiceSetup()
        var details = try s.filed("Made-up letter with nothing to give it away", in: "Apartment", number: 1)
        details.readAgain = Harness.today
        try DetailsStore(folder: s.h.folder).write(details)
        await s.passes(s.sorter(), at: [0])

        #expect(try DetailsStore(folder: s.h.folder).read(details.id)?.readWith == ReadWith(model: MistralReader.id, ocr: false, place: .mac))
        #expect(s.online.calls.count == 1)
    }

    @Test func theHouseholdsListDecides() async throws {
        let s = try ChoiceSetup(choice: ReadingChoice(reader: .mistral, ollamaModel: "mistral", excludedFolders: [], mePapersExcluded: false))
        try s.h.inboxFile("A.pdf", "Made-up note: your Reisepass is ready")
        try s.h.inboxFile("B.pdf", "Made-up appointment at the Zahnarztpraxis Sonnenschein")
        await s.passes(s.sorter())
        #expect(s.online.calls.count == 2, "Nothing excluded: both go online")
    }

    @Test func excludedFoldersAndEverythingInThemAreLeftOutOfTheOnlineRequest() async throws {
        func onlineTexts(excluded: [String]) async throws -> String {
            let s = try ChoiceSetup(choice: ReadingChoice(reader: .mistral, ollamaModel: "mistral", excludedFolders: excluded))
            for folder in ["Health/Doctor", "Family Matters/Court Papers", "Apartment/Rent"] {
                try FileManager.default.createDirectory(
                    at: s.h.folder.root.appending(path: folder, directoryHint: .isDirectory), withIntermediateDirectories: true
                )
            }
            try s.h.inboxFile("Scan.pdf", "Made-up electricity bill")
            await s.passes(s.sorter())
            #expect(s.online.calls.count == 1)
            return s.online.texts.joined(separator: "\n")
        }

        let all = try await onlineTexts(excluded: [])
        #expect(all.contains("Family Matters"), "Nothing excluded: every place is listed")
        #expect(all.contains("Health"))
        #expect(all.contains("Car/Insurance") && all.contains("Work/"))

        let sent = try await onlineTexts(excluded: ["Health", "family matters", "Car", "Work"])
        #expect(sent.contains("Apartment"))
        for name in ["Health", "Doctor", "Family Matters", "Court Papers", "Car", "Work", "Payroll"] {
            #expect(!sent.contains(name), "\(name) is never sent")
        }
    }

    @Test func exclusionsInReadingJSONCountBeforeTheSettingsCatchUp() async throws {
        let s = try ChoiceSetup(choice: ReadingChoice(reader: .mistral, ollamaModel: "mistral", excludedFolders: [], mePapersExcluded: false))
        try ReadingChoiceStore(folder: s.h.folder).write(ReadingChoice(reader: .mistral))
        try s.h.inboxFile("Scan.pdf", "Made-up appointment at the Zahnarztpraxis Sonnenschein")
        await s.passes(s.sorter())
        #expect(s.online.calls.isEmpty)
        #expect(s.h.model.calls.count == 1)
    }

    @Test func noKeyHereReadsLocally() async throws {
        let s = try ChoiceSetup()
        s.online.listed = []
        try s.h.inboxFile("Scan.pdf", "Made-up electricity bill")
        await s.passes(s.sorter())
        #expect(try s.details(named: "Scan.pdf")?.readWith?.model == "mistral:latest")
        #expect(s.online.calls.isEmpty)
    }

    @Test func anExcludedLetterWaitsForALocalReaderAndTheOthersAreStillRead() async throws {
        let s = try ChoiceSetup()
        s.h.model.reachable = false
        try s.h.inboxFile("A.pdf", "Made-up appointment at the Zahnarztpraxis Sonnenschein")
        try s.h.inboxFile("B.pdf", "Made-up electricity bill")
        let sorter = s.sorter()
        await s.passes(sorter)

        #expect(await sorter.status.activity == .waitingForLocalReader(letters: 1))
        #expect(await sorter.status.activity.readerState(pauseReason: .paused) == .modelNotInstalled)
        #expect(try s.details(named: "A.pdf") == nil, "Left as it was")
        #expect(try s.details(named: "B.pdf")?.readWith?.model == MistralReader.id)
        #expect(s.online.calls.count == 1)
        #expect(!s.online.texts.contains { $0.contains("Zahnarztpraxis") })
        let written = try #require(ReaderHeartbeat.read(in: s.h.folder))
        #expect(written.queue == [try DocumentID.of(fileAt: s.h.inboxURL("A.pdf"))], "Still waiting, for the apps")

        s.h.model.reachable = true
        await s.passes(sorter, at: [4])
        #expect(try s.details(named: "A.pdf")?.readWith?.model == "mistral:latest", "Read once a local reader is here")
        #expect(await sorter.status.activity == .allSorted)
    }

    @Test func withNoReaderAtAllTheQueueWaits() async throws {
        let s = try ChoiceSetup()
        s.h.model.reachable = false
        s.online.listed = []
        try s.h.inboxFile("Scan.pdf", "Made-up electricity bill")
        let sorter = s.sorter()
        await s.passes(sorter)
        #expect(await sorter.status.activity == .noLocalReader)
        #expect(try s.h.details().isEmpty)
    }

    // MARK: Errors

    @Test(arguments: [OnlineReaderError.noKey, .keyRejected, .noCredit])
    func aKeyProblemBlocksTheQueueWithoutAnAttempt(error: OnlineReaderError) async throws {
        let s = try ChoiceSetup()
        s.online.script = [error, error, error]
        try s.h.inboxFile("Scan.pdf", "Made-up electricity bill")
        let sorter = s.sorter()
        await s.passes(sorter, at: [0, 3, 4, 5])

        #expect(await sorter.status.activity == .needsKey)
        #expect(try s.h.details().isEmpty, "No attempt counted: nothing needs a look")
        #expect(try s.h.inboxNames() == ["Scan.pdf"])
        #expect(s.online.calls.count == 3)
    }

    @Test(arguments: [
        (OnlineReaderError.keyLocked, AIWait.keyLocked), (.busy, .unreachable), (.offline, .unreachable),
    ])
    func aLockedDeviceOrABusyOrMissingNetworkWaits(error: OnlineReaderError, wait: AIWait) async throws {
        let s = try ChoiceSetup()
        s.online.script = [error, error, error]
        try s.h.inboxFile("Scan.pdf", "Made-up electricity bill")
        let sorter = s.sorter()
        await s.passes(sorter, at: [0, 3, 4, 5])

        #expect(await sorter.status.activity == .waitingForAI(wait))
        #expect(await sorter.status.activity.readerState(pauseReason: .paused) == .cannotReachModel)
        #expect(try s.h.details().isEmpty)
        await s.passes(sorter, at: [6])
        #expect(try s.details(named: "Scan.pdf")?.state == .ready, "Read once it answers")
    }

    @Test(arguments: [
        (OnlineReaderError.timeout, NeedsLookReason.modelTimeout), (.noAnswer, .modelAnswer), (.failed(status: 400), .modelAnswer),
    ])
    func aTimeoutOrNoAnswerCountsAsAnAttempt(error: OnlineReaderError, reason: NeedsLookReason) async throws {
        let s = try ChoiceSetup()
        s.online.script = [error, error]
        try s.h.inboxFile("Scan.pdf", "Made-up electricity bill")
        await s.passes(s.sorter(), at: [0, 3, 4])

        let details = try #require(try s.details(named: "Scan.pdf"))
        #expect(details.state == .needsLook)
        #expect(details.needsLookReason == reason)
        #expect(s.online.calls.count == 2)
    }

    @Test func applesRefusalOnARetryIsOneFailedAnswerNotALoop() async throws {
        let s = try ChoiceSetup(choice: ReadingChoice(reader: .apple))
        let apple = RecordingOnlineReader()
        apple.listed = [ReaderKind.appleModel]
        apple.script = [nil, AppleReaderError.refused]
        try s.h.inboxFile("Scan.pdf", "A nonsense made-up letter that is far too long")
        await s.passes(s.sorter(apple: apple))

        let details = try #require(try s.details(named: "Scan.pdf"))
        #expect(details.state == .needsLook)
        #expect(details.needsLookReason == .modelAnswer)
        #expect(apple.calls.count == 2, "The invalid answer and the refused retry: two attempts, then it stops")
    }

    @Test func applesAINotReadyWaitsWithoutAnAttempt() async throws {
        let s = try ChoiceSetup(choice: ReadingChoice(reader: .apple))
        let apple = RecordingOnlineReader()
        apple.listed = [ReaderKind.appleModel]
        apple.script = [AppleReaderError.notReady, AppleReaderError.notReady]
        try s.h.inboxFile("Scan.pdf", "Made-up electricity bill")
        let sorter = s.sorter(apple: apple)
        await s.passes(sorter, at: [0, 3, 4])

        #expect(await sorter.status.activity == .waitingForAI(.appleNotReady))
        #expect(try s.h.details().isEmpty)
    }

    @Test func anOnlineLocalModelIsNeverAsked() async throws {
        let s = try ChoiceSetup()
        s.h.settings.localModel = MistralReader.id
        try ChoiceSetup.policyCard(s)
        let sorter = s.sorter()
        await s.passes(sorter, at: [0])
        #expect(s.online.calls.isEmpty)
        #expect(s.local.calls.isEmpty, "The card step skipped: no local model")
        #expect(s.h.model.calls.isEmpty)
    }

    @Test func kindNamesEachOnlineError() {
        #expect(Sorter.kind(OnlineReaderError.noCredit) == "noCredit")
        #expect(Sorter.kind(OnlineReaderError.failed(status: 500)) == "failed(status: 500)")
        #expect(Sorter.kind(AppleReaderError.refused) == "refused")
        #expect(Sorter.kind(OnlineNotAllowed()) == "onlineNotAllowed")
    }

    // MARK: Privacy

    /// Made-up letters that must never reach an online AI, each with a word that marks it.
    static let excluded = ["Beihilfestelle", "Zahnarztpraxis", "Reisepass", "QX-FILED-HEALTH"]

    /// A whole pass and more over every path a letter's text takes to a model: a letter the doors take to Health for
    /// certain, health words, Me papers words, a filed Health letter read again, the card step, a tidy guess, a topic
    /// question and the number step. The online reader sees only the allowed letters' first reads. On the iPhone this runs
    /// the Mac's whole pass with Apple's AI as the local reader; `SorterClaimedScopeTests` repeats it in the iPhone's scope.
    @Test(arguments: [ReadPlace.mac, .iPhone])
    func theOnlineReaderNeverSeesAnExcludedLetterNorAnyOtherStep(place: ReadPlace) async throws {
        let s = try ChoiceSetup(place: place)
        let folder = s.h.folder
        try RuleStore(folder: folder).add(SortingRule(folder: FolderPath(path: "Health")!, when: .init(words: "Beihilfestelle")))
        try RuleStore(folder: folder).add(SortingRule(kind: .from, name: "Finanzamt", folder: FolderPath(path: "Car")!))
        var flat = try CardStore(folder: folder).create(kind: .home, title: "Flat Lindenstraße", inTopFolder: "Apartment")
        flat.file.setValue("Lichtwerke", atLine: try #require(flat.slot("electricity")?.field("provider")).line)
        try CardStore(folder: folder).write(flat)
        s.local.topicAnswer = #"{"topic": "Fines"}"#

        try s.h.inboxFile("1.pdf", "Made-up notice from the Beihilfestelle Nord")
        try s.h.inboxFile("2.pdf", "Made-up appointment at the Zahnarztpraxis Sonnenschein")
        try s.h.inboxFile("3.pdf", "Made-up note: your Reisepass is ready")
        try s.h.inboxFile("4.pdf", NumberSorterTests.bill)
        try s.h.inboxFile("5.pdf", "Made-up company tax letter")
        var filedHealth = try s.filed("Made-up filed letter QX-FILED-HEALTH", in: "Health/Doctor", number: 1)
        filedHealth.readAgain = Harness.today
        try DetailsStore(folder: folder).write(filedHealth)
        try ChoiceSetup.policyCard(s)
        try FileManager.default.createDirectory(at: folder.root.appending(path: "Car/Kestrel"), withIntermediateDirectories: true)
        try s.filed("A made-up letter about a premium", in: "Car/Kestrel", number: 3)

        await s.passes(s.sorter(wholePass: true), at: [0, 3, 15, 30])

        for text in s.online.texts {
            for word in Self.excluded {
                #expect(!text.contains(word), "An excluded letter reached the online reader")
            }
        }
        func isFirstRead(_ call: [ChatMessage]) -> Bool {
            // The card questions open the same way; only the reading request goes on to the date.
            call.first?.content.hasPrefix("You read one letter or document for Dom, the owner's personal home organiser. Today is") == true
        }
        #expect(s.online.calls.allSatisfy(isFirstRead), "Only first reads go online")
        #expect(s.firstReads.calls.allSatisfy(isFirstRead), "No other step gets the full router")
        #expect(!s.local.calls.contains(where: isFirstRead), "First reads go through the full router")
        let onlineLetters = Set(s.online.calls.compactMap { $0.dropFirst().first?.content })
        #expect(onlineLetters.contains { $0.contains("Kundennummer") }, "The allowed letters do go online")
        #expect(onlineLetters.contains { $0.contains("company tax letter") })

        let firstReadTexts = s.firstReads.calls.flatMap { $0.map(\.content) }
        for word in Self.excluded {
            #expect(firstReadTexts.contains { $0.contains(word) }, "Read locally instead")
        }
        let localTexts = s.local.calls.flatMap { $0.map(\.content) }
        #expect(!s.local.pickCalls.isEmpty, "The number step and the card step asked locally")
        #expect(s.local.pickCalls.contains { $0[1].content.contains("car insurance policy") }, "The card step asked locally")
        #expect(s.local.pickCalls.contains { $0[1].content.contains("Kundennummer") }, "The number step asked locally")
        #expect(!s.local.topicCalls.isEmpty, "The topic question asked locally")
        #expect(localTexts.contains { $0.contains("about a premium") }, "The tidy guess asked locally")
        #expect(try s.h.details().filter { $0.folder == DomFolder.inboxName }.allSatisfy { $0.state == .ready })
    }
}

extension ChoiceSetup {
    /// A filed car insurance policy waiting for the card step.
    @discardableResult
    static func policyCard(_ s: ChoiceSetup) throws -> DocumentDetails {
        try s.filed("Made-up car insurance policy", in: "Car/Insurance", cardsRead: false, number: 2)
    }
}

struct SorterNoChoiceTests {
    @Test func withoutAHouseholdChoiceAnOnlineModelIsNeverAsked() async throws {
        let h = try Harness()
        let online = RecordingOnlineReader()
        h.settings.model = MistralReader.id
        try h.inboxFile("Scan.pdf", "Made-up electricity bill")
        let sorter = Sorter(
            settings: h.settings, documentReader: ModelRouter(locals: [], mistral: online, ollama: h.model),
            localReader: ModelRouter.localOnly(locals: [], ollama: h.model), toDoWriter: h.toDo, textReader: FakeTextReader(),
            readiness: FileReadiness(stabilityInterval: .zero), now: { Harness.today }
        )
        await sorter.sortInbox()
        #expect(await sorter.status.activity == .chooseModel)
        #expect(online.calls.isEmpty)
    }
}
