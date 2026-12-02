import DomCore
import Foundation
import os

public protocol TextReading: Sendable {
    func read(pdfAt url: URL) async throws -> ReadText
}

extension TextReader: TextReading {}

/// The model call.
public protocol DocumentReading: Sendable {
    func installedModels() async throws -> [String]
    func answer(model: String, messages: [ChatMessage], format: JSONValue, timeout: TimeInterval) async throws -> String
}

extension OllamaClient: DocumentReading {
    public func answer(model: String, messages: [ChatMessage], format: JSONValue, timeout: TimeInterval) async throws -> String {
        let think: Bool? = try await capabilities(of: model).contains("thinking") ? false : nil
        return try await chat(model: model, messages: messages, format: format, think: think, timeout: timeout)
    }
}

public protocol ToDoWriting: Sendable {
    var access: ToDoAccess { get }
    /// `nil`: not saved now (no access); try again later.
    func saveReminder(_ item: ToDoItem, now: Date) async throws -> ExternalItem?
    func saveEvent(_ item: ToDoItem) async throws -> ExternalItem?
    /// Finds the deadline reminder made already (same link and title), else creates it. `nil`: no access.
    func saveDeadlineReminder(_ item: DeadlineItem, now: Date) async throws -> ExternalItem?
    /// Moves the deadline reminder to a new title and day (made again if gone). `nil`: no access.
    func updateDeadlineReminder(_ item: DeadlineItem, now: Date) async throws -> ExternalItem?
    /// Ticks the deadline reminder done, never deletes it. `false`: no access, nothing changed.
    func completeDeadlineReminder(_ item: DeadlineItem) async throws -> Bool
}

extension ToDoWriter: ToDoWriting {}

public struct SorterSettings: Equatable, Sendable {
    public var folder: URL
    /// Chosen from the models installed in Ollama; there is no default.
    public var model: String?
    public var answerTimeout: TimeInterval

    public init(folder: URL = DomFolder.defaultRoot, model: String? = nil, answerTimeout: TimeInterval = 300) {
        self.folder = folder
        self.model = model
        self.answerTimeout = answerTimeout
    }
}

public enum SorterActivity: Equatable, Sendable {
    case allSorted
    case reading(current: Int, total: Int)
    case waitingForOllama
    case chooseModel
    case modelNotInstalled(String)
    /// The chosen model runs on ollama.com, not on this Mac; nothing is sent to it.
    case cloudModel(String)
    /// Another Mac is the named reader; this one reads nothing.
    case otherReader(name: String)
    /// Dom Sorter still reads this folder; this Mac reads nothing until it is quit.
    case oldSorterReading
    case paused
    case cannotOpenFolder
}

public enum NeedsLookCause: Equatable, Sendable {
    case details(NeedsLookReason)
    /// The same document is already somewhere in the Dom folder. Kept in memory only.
    case duplicate
}

public struct NeedsLookItem: Equatable, Sendable, Identifiable {
    public var url: URL
    public var cause: NeedsLookCause

    public var id: URL { url }
}

public struct SorterStatus: Equatable, Sendable {
    public var activity: SorterActivity
    public var needsLook: [NeedsLookItem]
    public var access: ToDoAccess
    /// The last to-do write found no account on this Mac that takes reminders (or events).
    public var noReminderAccount = false
    public var noCalendarAccount = false
}

/// Reads, names and tags each file in Dom › Inbox, one at a time. Renames only inside Inbox, at most once;
/// never deletes or overwrites a document. Each finished step is recorded in the details, so a restart
/// does only what is missing.
public actor Sorter {
    static let pdfExtension = "pdf"
    static let imageExtensions: Set<String> = ["jpg", "jpeg", "png", "heic", "heif", "tif", "tiff"]
    static let maxAttempts = 2
    static let factsAgainPerPass = 3
    static let quickRetry = Duration.seconds(5)
    static let longestOllamaWait = Duration.seconds(60)
    static let upkeepInterval: TimeInterval = 10 * 60
    static let tidyInterval: TimeInterval = 10 * 60
    /// How long a read again waits for its file to be found or downloaded before it fails with the reason.
    static let readAgainPatience: TimeInterval = 15 * 60
    /// Passes come at least every minute while a file waits; a longer gap means the Mac slept or sorting was paused.
    static let readAgainGap: TimeInterval = 5 * 60

    public nonisolated let statusUpdates: AsyncStream<SorterStatus>
    public private(set) var status: SorterStatus

    private let continuation: AsyncStream<SorterStatus>.Continuation
    private let textReader: TextReading
    private let documentReader: DocumentReading
    private let toDoWriter: ToDoWriting
    private let readiness: FileReadiness
    private let now: @Sendable () -> Date
    /// Set in Dom on the Mac: only the named reader reads. `nil` in Dom Sorter, which always reads.
    private let reader: ReaderIdentity?
    private let oldSorterRunning: @Sendable () async -> Bool
    private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "DomSorting", category: "sorter")

    private var settings: SorterSettings
    private var nextSettings: SorterSettings?
    private var folder: DomFolder
    private var store: DetailsStore
    private var paused = false

    private var idCache = IDCache()
    private var attempts: [DocumentID: Int] = [:]
    private var known: [DocumentID: DocumentDetails] = [:]
    private var duplicates: [NeedsLookItem] = []
    private var passBlock: SorterActivity?
    private var passPosition = 0
    private var passTotal = 0
    private var filesWaiting = false

    private var passTask: Task<Void, Never>?
    private var passRequested = false
    private var followUp: Task<Void, Never>?
    private var ollamaWait = Duration.zero
    private var heartbeat: SorterHeartbeat
    private var lastUpkeep: Date?
    /// Its own timer: the tidy guesses run at the end of a pass, when nothing waits, at most every 10 minutes.
    private var lastTidy: Date?
    /// Letters that got no guess; tried again after a restart.
    private var tidyFailed: Set<DocumentID> = []
    private var unrenderable: Set<DocumentID> = []
    /// Inbox files whose details couldn't be read in the last whole pass, for the apps; collected in `passUnreadable`.
    private var unreadable: [String] = []
    private var passUnreadable: [String] = []
    /// Letters left alone in the last whole pass until iCloud brings a newer version of their details.
    private var syncing: [DocumentID] = []
    private var passSyncing: [DocumentID] = []
    /// Letters this pass will read, for the apps; each leaves the heartbeat's queue once it no longer waits.
    private var queue: [DocumentID] = []
    private var reading: DocumentID?
    /// Read-again requests whose file is missing or not downloaded: the request, since when this run saw it wait, and
    /// the last pass that saw it.
    private var readAgainStalled: [DocumentID: (asked: Date, since: Date, seen: Date)] = [:]
    /// The fingerprint of the rules last applied to ready Inbox letters; `nil` after a restart, so the first pass checks them.
    private var appliedRules: String?

    public init(
        settings: SorterSettings,
        documentReader: DocumentReading,
        toDoWriter: ToDoWriting,
        textReader: TextReading = TextReader(),
        readiness: FileReadiness = FileReadiness(),
        now: @escaping @Sendable () -> Date = { Date() },
        reader: ReaderIdentity? = nil,
        oldSorterRunning: @escaping @Sendable () async -> Bool = { false },
        paused: Bool = false
    ) {
        self.settings = settings
        self.documentReader = documentReader
        self.toDoWriter = toDoWriter
        self.textReader = textReader
        self.readiness = readiness
        self.now = now
        self.reader = reader
        self.oldSorterRunning = oldSorterRunning
        self.paused = paused
        heartbeat = SorterHeartbeat(hostName: reader?.name ?? SorterHeartbeat.currentHostName, reader: reader)
        folder = DomFolder(root: settings.folder)
        store = DetailsStore(folder: folder)
        status = SorterStatus(activity: .allSorted, needsLook: [], access: toDoWriter.access)
        (statusUpdates, continuation) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(1))
    }

    // MARK: Controls

    /// Sorts Inbox soon. Calls during a pass make one more pass after it.
    public func rescan() {
        followUp?.cancel()
        followUp = nil
        guard passTask == nil else {
            passRequested = true
            return
        }
        passTask = Task { await runPasses() }
    }

    /// The file being read is finished; nothing else starts until `resume()`.
    public func pause() {
        paused = true
        followUp?.cancel()
        followUp = nil
        publish(.paused)
    }

    public func resume() {
        paused = false
        rescan()
    }

    /// Takes effect at the start of the next pass, never in the middle of one.
    public func update(_ settings: SorterSettings) {
        nextSettings = settings
        rescan()
    }

    // MARK: One pass

    /// Looks at every file in Inbox once. Only `runPasses` (and tests) call it, so passes never overlap.
    func sortInbox() async {
        applyNextSettings()
        guard !paused else { return publish(.paused) }
        if let refusal = await readerRefusal() { return publish(refusal) }
        status.access = toDoWriter.access
        duplicates = []
        passUnreadable = []
        passSyncing = []
        passBlock = nil
        passPosition = 0

        let files: [URL]
        do {
            try folder.setUp()
            upkeepIfDue()
            files = try inboxFiles()
            known = Dictionary(try store.all().map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        } catch {
            log.error("Can't open the Dom folder: \(Self.kind(error), privacy: .public)")
            return publish(.cannotOpenFolder)
        }

        let states = await readiness.check(files)
        let ready = zip(files, states).filter { $0.1 == .ready }.map(\.0)
        filesWaiting = ready.count < files.count
        queue = ready.filter(needsReading).compactMap(waitingID) + askedToReadAgain().map(\.id)
        passTotal = queue.count
        beat()

        for url in ready {
            guard !paused else { break }
            do {
                try await process(url)
            } catch let blocked as Blocked {
                passBlock = blocked.activity
            } catch let waiting as DetailsStore.WaitingForICloud {
                waitForICloud(waiting.id)
            } catch {
                log.error("A file was skipped this time: \(Self.kind(error), privacy: .public)")
            }
        }
        if !paused {
            await ruleUpkeep()
            await readAgainAsked()
            await pendingFacts()
            await readFactsAgainAsked()
            await deadlineReminders()
            unreadable = passUnreadable
            syncing = passSyncing
            beat()
        }

        status.needsLook = needsLookItems()
        publish(paused ? .paused : passBlock ?? .allSorted)
        await tidyIfIdle()
    }

    // MARK: Tidy guesses

    /// After the pass, only when nothing waits and Ollama answers: guesses where To rules put filed letters and topics for
    /// letters in old folders, the model asked about at most 20 letters per 10 minutes. Moves nothing. Stops between
    /// letters as soon as a new scan is asked for or the sorter is paused.
    private func tidyIfIdle() async {
        guard !paused, !passRequested, passBlock == nil, !filesWaiting, !queue.contains(where: isWaiting),
              !known.values.contains(where: { $0.factsPending != nil || $0.readFactsAgain != nil }),
              let model = settings.model, !model.isEmpty
        else { return }
        let now = now()
        if let lastTidy, now.timeIntervalSince(lastTidy) < Self.tidyInterval { return }
        let previous = lastTidy
        lastTidy = now
        var failed = tidyFailed
        let upkeep = TidyUpkeep(folder: folder, store: store, reader: documentReader)
        do {
            let outcome = try await upkeep.run(
                model: { try? await self.requireModel() }, timeout: settings.answerTimeout, failed: &failed,
                shouldStop: { await self.tidyShouldStop() }
            )
            tidyFailed = failed
            if outcome.waitingForModel { lastTidy = previous }
            if outcome.guessed + outcome.none + outcome.failed + outcome.pruned + outcome.ruled > 0 {
                log.info("Tidy guesses: \(outcome.guessed, privacy: .public) made, \(outcome.none, privacy: .public) none, \(outcome.ruled, privacy: .public) by rules, \(outcome.failed, privacy: .public) failed, \(outcome.pruned, privacy: .public) dropped")
            }
        } catch {
            tidyFailed = failed
            log.error("Tidy guesses stopped: \(Self.kind(error), privacy: .public)")
        }
    }

    private func tidyShouldStop() -> Bool {
        paused || passRequested
    }

    private func runPasses() async {
        repeat {
            passRequested = false
            await sortInbox()
        } while passRequested
        passTask = nil
        scheduleFollowUp()
    }

    /// Waiting for Ollama: try again after 5 s, doubling up to 60 s. Files still arriving: again after 5 s.
    private func scheduleFollowUp() {
        guard !paused else { return }
        let delay: Duration
        if status.activity == .waitingForOllama {
            ollamaWait = ollamaWait == .zero ? Self.quickRetry : min(ollamaWait * 2, Self.longestOllamaWait)
            delay = ollamaWait
        } else {
            ollamaWait = .zero
            guard filesWaiting else { return }
            delay = Self.quickRetry
        }
        followUp = Task {
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            rescan()
        }
    }

    private func applyNextSettings() {
        guard let next = nextSettings else { return }
        nextSettings = nil
        if next.folder != settings.folder {
            folder = DomFolder(root: next.folder)
            store = DetailsStore(folder: folder)
            idCache = IDCache()
            attempts = [:]
            known = [:]
            heartbeat = SorterHeartbeat(hostName: heartbeat.hostName, reader: reader)
            lastUpkeep = nil
            lastTidy = nil
            tidyFailed = []
            appliedRules = nil
            unrenderable = []
            unreadable = []
            syncing = []
            readAgainStalled = [:]
        }
        settings = next
    }

    // MARK: Pipeline

    private struct Blocked: Error {
        let activity: SorterActivity
    }

    private func process(_ url: URL) async throws {
        if let details = try knownInInbox(url) {
            return try await continueKnown(details, at: url)
        }
        let hash = try idCache.id(for: url)
        let ext = url.pathExtension.lowercased()
        if Self.imageExtensions.contains(ext) {
            return try await processImage(url, hash: hash)
        }
        if var details = known[hash] {
            if isDuplicate(details, of: url) {
                duplicates.append(NeedsLookItem(url: url, cause: .duplicate))
                log.notice("\(hash.short, privacy: .public) duplicate")
                return
            }
            if details.folder != DomFolder.inboxName || details.fileName != url.lastPathComponent {
                // Read, then renamed by the owner before Dom's own rename: their name stands.
                if details.state == .ready { details.done.renamed = true }
                details.folder = DomFolder.inboxName
                details.fileName = url.lastPathComponent
                try save(details)
            }
            return try await continueKnown(details, at: url)
        }
        guard !hasUnreadableDetails(hash, at: url) else { return }
        let details = newDetails(id: hash, at: url, originalFileName: url.lastPathComponent)
        guard ext == Self.pdfExtension else { return try markNeedsLook(details, .unsupported, at: url) }
        try await read(url, details: details)
    }

    /// On the first pass and every 10 minutes after: fix paths after moves in Finder or Files and fill in thumbnails.
    private func upkeepIfDue() {
        let now = now()
        if let lastUpkeep, now.timeIntervalSince(lastUpkeep) < Self.upkeepInterval { return }
        lastUpkeep = now
        do {
            let changed = try PathUpkeep(folder: folder, store: store).run(idCache: &idCache)
            if changed > 0 { log.info("Path upkeep updated \(changed, privacy: .public) documents") }
        } catch {
            log.error("Path upkeep stopped: \(Self.kind(error), privacy: .public)")
        }
        do {
            let result = try ThumbnailUpkeep(folder: folder).run(unrenderable: &unrenderable)
            if result.made + result.removed > 0 {
                log.info("Thumbnails: \(result.made, privacy: .public) made, \(result.removed, privacy: .public) removed")
            }
        } catch {
            log.error("Thumbnail upkeep stopped: \(Self.kind(error), privacy: .public)")
        }
    }

    /// Checked at the start of every pass: another Mac named, or Dom Sorter still reading, means this pass reads nothing.
    /// Nobody named: the first heartbeat names this Mac.
    private func readerRefusal() async -> SorterActivity? {
        guard let reader else { return nil }
        let verdict = ReaderRole.verdict(
            ReaderHeartbeat.read(in: folder), me: reader, oldSorterRunning: await oldSorterRunning(), now: now()
        )
        switch verdict {
        case .thisMac, .noneNamed: return nil
        case .otherMac(let name): return .otherReader(name: name)
        case .oldSorter: return .oldSorterReading
        }
    }

    /// Writes only when something changed, or as the 10-minute sign of life. Never over another Mac that took the role
    /// meanwhile; this one stops at its next pass.
    private func beat(read: Bool = false) {
        if let reader, let named = ReaderHeartbeat.read(in: folder)?.readerID, named != reader.id { return }
        do {
            try heartbeat.beat(
                in: folder, now: now(), read: read, queue: queue.filter(isWaiting), reading: reading, unreadable: unreadable,
                syncing: syncing, model: settings.model
            )
        } catch {
            log.error("Heartbeat not written: \(Self.kind(error), privacy: .public)")
        }
    }

    /// Still to be read: not read yet (or mid-read after a restart), or asked to be read again. A photo is done once its PDF exists.
    private func isWaiting(_ id: DocumentID) -> Bool {
        if let details = known[id] { return details.state == .reading || isAskedToReadAgain(details) }
        return !known.values.contains { $0.originalImage?.sha256 == id }
    }

    /// The ID a waiting Inbox file goes by; `nil` for one whose details can't be read, which is left alone.
    private func waitingID(_ url: URL) -> DocumentID? {
        if let details = try? knownInInbox(url) { return details.id }
        guard let hash = try? idCache.id(for: url) else { return nil }
        return known[hash] == nil && exists(folder.detailsURL(for: hash)) ? nil : hash
    }

    /// Left alone until a later pass, once iCloud has brought the newer version of its details.
    private func waitForICloud(_ id: DocumentID) {
        log.notice("\(id.short, privacy: .public) waiting for iCloud; left alone")
        if !passSyncing.contains(id) { passSyncing.append(id) }
    }

    /// Tells the apps which letter is being read now; `stopReading` ends it.
    private func startReading(_ id: DocumentID) {
        reading = id
        beat()
    }

    private func stopReading() {
        reading = nil
        beat()
    }

    private func continueKnown(_ details: DocumentDetails, at url: URL) async throws {
        switch details.state {
        case .reading: try await read(url, details: details)
        case .ready: try await finish(details, at: url)
        case .needsLook, .filed: return
        }
    }

    /// A photo becomes a PDF in Inbox; the photo moves into `.dom/originals/`. Found again by its hash, never its name.
    private func processImage(_ url: URL, hash: DocumentID) async throws {
        let earlier = known.values.filter { $0.originalImage?.sha256 == hash }
        if let made = earlier.first(where: { exists(recordedURL(of: $0)) }) {
            return try moveToOriginals(url, details: made)
        }
        guard !hasUnreadableDetails(hash, at: url) else { return }
        _ = try await requireModel()

        let fileManager = FileManager.default
        let scratch = try fileManager.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: folder.inbox, create: true)
        defer { try? fileManager.removeItem(at: scratch) }
        let pdfName = url.deletingPathExtension().lastPathComponent + "." + Self.pdfExtension
        let made = scratch.appending(path: pdfName, directoryHint: .notDirectory)
        do {
            try ImageToPDF.makePDF(from: [url], to: made)
        } catch {
            _ = try recordFailure(newDetails(id: hash, at: url, originalFileName: url.lastPathComponent), .unreadable, at: url)
            return
        }

        let id = try DocumentID.of(fileAt: made)
        let planned = FileMover.uniqueURL(for: folder.inbox.appending(path: pdfName, directoryHint: .notDirectory), movingFrom: made)
        var details = newDetails(id: id, at: made, originalFileName: url.lastPathComponent)
        details.fileName = planned.lastPathComponent
        details.originalImage = OriginalImage(file: "originals/\(id.hex).\(url.pathExtension.lowercased())", sha256: hash)
        for stale in earlier where stale.state == .reading {
            try store.delete(stale.id)
            known[stale.id] = nil
        }
        try save(details)

        let pdf = try FileMover.move(made, to: planned)
        if pdf.lastPathComponent != details.fileName {
            details.fileName = pdf.lastPathComponent
            try save(details)
        }
        try moveToOriginals(url, details: details)
        log.info("\(id.short, privacy: .public) photo made into a PDF")
        try await read(pdf, details: details)
    }

    private func moveToOriginals(_ image: URL, details: DocumentDetails) throws {
        guard let original = details.originalImage else { return }
        try FileManager.default.createDirectory(at: folder.originalsFolder, withIntermediateDirectories: true)
        // The path comes from the ID, not the stored text, so it always stays inside `.dom/originals/`.
        let target = folder.originalURL(for: details.id, pathExtension: URL(filePath: original.file).pathExtension)
        try FileMover.move(image, to: target)
    }

    private func read(_ url: URL, details: DocumentDetails) async throws {
        let model = try await requireModel()
        passPosition += 1
        publish(.reading(current: passPosition, total: max(passTotal, passPosition)))
        startReading(details.id)
        defer { stopReading() }

        let text: ReadText
        do {
            text = try await textReader.read(pdfAt: url)
        } catch TextReadingError.locked {
            return try markNeedsLook(details, .locked, at: url)
        } catch TextReadingError.unreadable {
            return try markNeedsLook(details, .unreadable, at: url)
        } catch {
            _ = try recordFailure(details, .unreadable, at: url)
            return
        }
        try store.writeText(text.text, for: details.id)

        let fileDate = (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? now()
        guard let result = try await ask(model, text: text.text, id: details.id, fileDate: fileDate, giveUp: {
            try recordFailure(details, $0, at: url)
        }) else { return }

        var ready = details
        ready.state = .ready
        ready.needsLookReason = nil
        ready.pageCount = text.pageCount
        ready.readAt = now()
        ready.readWith = ReadWith(model: model, ocr: text.usedOCR)
        ready.apply(result)
        attempts[details.id] = nil
        try save(ready)
        log.info("\(details.id.short, privacy: .public) read")
        reading = nil
        beat(read: true)
        try await finish(ready, at: url)
        try await factsStep(details.id)
    }

    /// The model's checked answer; an invalid one is sent back once with what was wrong. `nil` when there is none
    /// this time: `giveUp` hears each failure and says whether to stop asking.
    private func ask(
        _ model: String, text: String, id: DocumentID, fileDate: Date, giveUp: (NeedsLookReason) throws -> Bool
    ) async throws -> ReadResult? {
        // Read for each letter, so a topic or rule changed on the iPhone counts on the next one.
        let topics = TopicStore(folder: folder).read()
        let rules = RuleStore(folder: folder).read()
        let request = ReadingRequest(
            topics: topics,
            folders: try folder.folderPaths(),
            labels: Library.labelUses(in: Array(known.values)).map(\.name),
            today: Day(date: now())
        )
        var messages: [ChatMessage] = [.system(request.systemPrompt), .user(request.userMessage(text: text))]
        while true {
            let answer: String
            do {
                answer = try await documentReader.answer(
                    model: model, messages: messages, format: request.schema, timeout: settings.answerTimeout
                )
            } catch OllamaError.unreachable {
                throw Blocked(activity: .waitingForOllama)
            } catch OllamaError.timeout {
                _ = try giveUp(.modelTimeout)
                return nil
            } catch {
                log.error("\(id.short, privacy: .public) model call failed: \(Self.kind(error), privacy: .public)")
                _ = try giveUp(.modelAnswer)
                return nil
            }

            let result: ReadResult
            do {
                result = try ModelAnswer.validate(
                    answer, places: request.places, employerArea: request.employerArea, folders: request.folders,
                    labels: request.labels, today: request.today, fallbackDate: Day(date: fileDate)
                )
            } catch let error as ModelAnswerError {
                if try giveUp(.modelAnswer) { return nil }
                messages += [.assistant(answer), .user(request.retryMessage(problem: error.problem))]
                continue
            }
            return await applyRules(rules, to: result, topics: topics, folders: request.folders, text: text, model: model)
        }
    }

    // MARK: Rules

    /// The first rule that fits sets the suggestion, whatever the model picked; the model's sender and addressee are
    /// what it matches.
    private func applyRules(
        _ rules: SortingRules, to result: ReadResult, topics: TopicList, folders: [String], text: String, model: String
    ) async -> ReadResult {
        guard let rule = rules.firstMatch(sender: result.sender, senderFull: result.senderFull, addressee: result.addressee, folders: folders)
        else { return result }
        let suggestion: String
        switch RuleSuggestion.target(of: rule, suggested: result.suggestedFolder, topics: topics, folders: folders) {
        case .folder(let path):
            suggestion = path
        case .askTopic(let parent, let list):
            let topic = await RuleSuggestion.askTopic(
                list, sender: result.sender, type: result.type, subject: result.subject, text: text,
                reader: documentReader, model: model, timeout: settings.answerTimeout
            )
            suggestion = RuleSuggestion.folder(topic, in: parent, folders: folders)
        }
        var refiled = ModelAnswer.refiled(result, to: suggestion, employerArea: topics.employerArea)
        refiled.suggestedByRule = rule.id
        return refiled
    }

    /// When the rules changed since they were last applied, each ready letter in Inbox is checked once: a rule whose
    /// suggestion differs sets it (details read again right before the write, the folder tag moved while the file is
    /// in Inbox); a mark from a rule that no longer fits is dropped, the suggestion kept. Never renames, never asks
    /// the full question again; a topic question only while no new scan waits.
    private func ruleUpkeep() async {
        let rules = RuleStore(folder: folder).read()
        let fingerprint = rules.fingerprint
        guard fingerprint != appliedRules, let folders = try? folder.folderPaths() else { return }
        let topics = TopicStore(folder: folder).read()
        let letters = known.values
            .filter { $0.state == .ready && $0.folder == DomFolder.inboxName }
            .sorted { ($0.addedAt, $0.id.hex) < ($1.addedAt, $1.id.hex) }
        var complete = true
        var changed = 0
        for details in letters {
            guard !paused else {
                complete = false
                break
            }
            var suggestion = details.suggestedFolder
            let rule = rules.firstMatch(sender: details.sender, senderFull: details.senderFull, addressee: details.addressee, folders: folders)
            if let rule {
                // Already set by this rule, at its folder or inside it: nothing to ask again.
                if details.suggestedByRule == rule.id, RuleSuggestion.isAtOrInside(details.suggestedFolder, rule.folder) { continue }
                switch RuleSuggestion.target(of: rule, suggested: details.suggestedFolder, topics: topics, folders: folders) {
                case .folder(let path):
                    suggestion = path
                case .askTopic(let parent, let list):
                    guard !passRequested, let model = try? await requireModel() else {
                        complete = false
                        continue
                    }
                    let text = try? String(contentsOf: folder.textURL(for: details.id), encoding: .utf8)
                    let topic = await RuleSuggestion.askTopic(
                        list, sender: details.sender, type: details.type, subject: details.subject, text: text,
                        reader: documentReader, model: model, timeout: settings.answerTimeout
                    )
                    suggestion = RuleSuggestion.folder(topic, in: parent, folders: folders)
                }
            }
            let sameFolder = suggestion?.lowercased() == details.suggestedFolder?.lowercased()
            guard !sameFolder || rule?.id != details.suggestedByRule else { continue }
            do {
                guard var current = try store.read(details.id), current.state == .ready, current.folder == DomFolder.inboxName
                else { continue }
                let old = current.suggestedFolder
                if !sameFolder { current.suggestedFolder = suggestion }
                current.suggestedByRule = rule?.id
                try save(current)
                changed += 1
                let file = recordedURL(of: current)
                if !sameFolder, current.done.tagged, exists(file) {
                    if let old { try? SuggestionTag.remove(old, from: file) }
                    if let suggestion { try? SuggestionTag.add(suggestion, to: file) }
                }
            } catch let waiting as DetailsStore.WaitingForICloud {
                waitForICloud(waiting.id)
                complete = false
            } catch {
                log.error("\(details.id.short, privacy: .public) rule not applied this time: \(Self.kind(error), privacy: .public)")
                complete = false
            }
        }
        if complete { appliedRules = fingerprint }
        if changed > 0 { log.info("Rules: \(changed, privacy: .public) Inbox suggestions updated") }
    }

    // MARK: Read again

    private func isAskedToReadAgain(_ details: DocumentDetails) -> Bool {
        details.readAgain != nil && details.state != .reading
    }

    /// Oldest request first.
    private func askedToReadAgain() -> [DocumentDetails] {
        known.values.filter(isAskedToReadAgain).sorted { ($0.readAgain ?? .distantPast) < ($1.readAgain ?? .distantPast) }
    }

    /// Letters the owner asked to have read again, in any folder. Only downloaded files are read; a placeholder
    /// starts downloading and waits for a later pass. A letter that can't be found waits for path upkeep. Either
    /// wait ends after `readAgainPatience` with the reason, so the apps offer Try again.
    private func readAgainAsked() async {
        var found: [(DocumentDetails, URL)] = []
        for details in askedToReadAgain() {
            let url = recordedURL(of: details)
            let placeholder = CloudPlaceholder.placeholderURL(for: url)
            if exists(url) {
                found.append((details, url))
            } else if exists(placeholder) {
                found.append((details, placeholder))
            } else {
                stalled(details, .notFound)
            }
        }
        guard !found.isEmpty else { return }
        let states = await readiness.check(found.map(\.1))
        for ((details, url), state) in zip(found, states) {
            guard !paused else { break }
            guard state == .ready else {
                filesWaiting = true
                stalled(details, .notDownloaded)
                continue
            }
            readAgainStalled[details.id] = nil
            do {
                try await readAgain(details, at: url)
            } catch let blocked as Blocked {
                passBlock = blocked.activity
                break
            } catch let waiting as DetailsStore.WaitingForICloud {
                waitForICloud(waiting.id)
            } catch {
                log.error("\(details.id.short, privacy: .public) not read again this time: \(Self.kind(error), privacy: .public)")
            }
        }
    }

    /// The first time this run sees a request wait, notes when; after `readAgainPatience` it fails with the reason.
    /// A newer request, or a gap between passes longer than `readAgainGap` (asleep, paused), starts the wait again.
    private func stalled(_ details: DocumentDetails, _ failure: ReadAgainFailure) {
        guard let asked = details.readAgain else { return }
        let now = now()
        guard let waiting = readAgainStalled[details.id], waiting.asked == asked,
              now.timeIntervalSince(waiting.seen) <= Self.readAgainGap
        else {
            readAgainStalled[details.id] = (asked, now, now)
            log.notice("\(details.id.short, privacy: .public) read again waits: \(failure.rawValue, privacy: .public)")
            return
        }
        readAgainStalled[details.id]?.seen = now
        guard now.timeIntervalSince(waiting.since) >= Self.readAgainPatience else { return }
        do {
            try failReadAgain(details.id, asked: asked, because: failure)
            readAgainStalled[details.id] = nil
            log.notice("\(details.id.short, privacy: .public) read again: \(failure.rawValue, privacy: .public)")
        } catch let waiting as DetailsStore.WaitingForICloud {
            waitForICloud(waiting.id)
        } catch {
            log.error("\(details.id.short, privacy: .public) read again not given up this time: \(Self.kind(error), privacy: .public)")
        }
    }

    /// Asks the model again, using the text kept in `.dom/text/` when it is there, then writes the new fields and
    /// clears the request. A letter that needed a look and was never renamed in Inbox then finishes like a first
    /// read. Any other letter is never renamed or moved and gets no reminder or event added, changed or removed.
    /// A payment mark the owner switched, and the to-do with it, stay as they are.
    private func readAgain(_ details: DocumentDetails, at url: URL) async throws {
        guard let asked = details.readAgain else { return }
        let model = try await requireModel()
        passPosition += 1
        publish(.reading(current: passPosition, total: max(passTotal, passPosition)))
        startReading(details.id)
        defer { stopReading() }

        var pageCount = details.pageCount
        var usedOCR = details.readWith?.ocr ?? false
        let text: String
        if let kept = try? String(contentsOf: folder.textURL(for: details.id), encoding: .utf8), !kept.isEmpty {
            text = kept
        } else {
            do {
                let read = try await textReader.read(pdfAt: url)
                text = read.text
                pageCount = read.pageCount
                usedOCR = read.usedOCR
                try store.writeText(text, for: details.id)
            } catch {
                log.notice("\(details.id.short, privacy: .public) read again: no text")
                return try failReadAgain(details.id, asked: asked, because: .noText)
            }
        }

        let fileDate = (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? now()
        var failures = 0
        var lastFailure = ReadAgainFailure.noAnswer
        guard let result = try await ask(model, text: text, id: details.id, fileDate: fileDate, giveUp: { reason in
            failures += 1
            lastFailure = reason == .modelTimeout ? .tooSlow : .noAnswer
            return failures >= Self.maxAttempts
        }) else {
            log.notice("\(details.id.short, privacy: .public) read again: \(lastFailure.rawValue, privacy: .public)")
            return try failReadAgain(details.id, asked: asked, because: lastFailure)
        }

        guard var current = try store.read(details.id) else { return }
        let oldSuggestion = current.suggestedFolder
        let ownerMark = current.paymentByOwner == true ? (payment: current.payment, toDo: current.toDo) : nil
        current.apply(result)
        // The owner switched the mark: it and the to-do stay as the owner left them.
        if let ownerMark {
            current.payment = ownerMark.payment
            current.toDo = ownerMark.toDo
        }
        current.pageCount = pageCount
        current.readAt = now()
        current.rereadAt = now()
        current.readWith = ReadWith(model: model, ocr: usedOCR)
        current.readAgainFailed = nil
        // A newer request made while this one was read stays, for the next pass.
        if current.readAgain == asked { current.readAgain = nil }
        current.readFactsAgain = nil
        // Never renamed in Inbox: this is its first real read, so it finishes like one.
        if current.state == .needsLook, current.folder == DomFolder.inboxName, !current.done.renamed {
            current.state = .ready
            current.needsLookReason = nil
            try save(current)
            log.info("\(details.id.short, privacy: .public) read again")
            reading = nil
            beat(read: true)
            try await finish(current, at: url)
            return try await factsStep(details.id)
        }
        if current.state == .needsLook {
            current.state = .ready
            current.needsLookReason = nil
            current.done = Done(renamed: true, tagged: current.done.tagged, reminder: true, event: true)
        }
        if current.state == .ready, current.folder == DomFolder.inboxName {
            if let oldSuggestion, oldSuggestion != current.suggestedFolder {
                try? SuggestionTag.remove(oldSuggestion, from: url)
            }
            if let suggested = current.suggestedFolder {
                try? SuggestionTag.add(suggested, to: url)
            }
        }
        if let written = try? LabelTags.mirror(current, at: url) {
            current.labelTags = written.isEmpty ? nil : written
        }
        current.done.tagged = true
        try save(current)
        log.info("\(details.id.short, privacy: .public) read again")
        reading = nil
        beat(read: true)
        makeThumbnail(details.id, from: url)
        try await factsStep(details.id)
    }

    /// Clears the request and says why, so the apps can offer Try again. Only the request this pass picked up;
    /// a newer one stays. The details stay as they were.
    private func failReadAgain(_ id: DocumentID, asked: Date, because failure: ReadAgainFailure) throws {
        guard var current = try store.read(id), current.readAgain == asked else { return }
        current.readAgain = nil
        current.readAgainFailed = failure
        try save(current)
    }

    // MARK: Facts and deadline reminders

    /// Letters with `factsPending`, in any folder, oldest first: left over from a crash, an iCloud wait or Ollama away.
    private func pendingFacts() async {
        let pending = known.values.filter { $0.factsPending != nil }.sorted { $0.addedAt < $1.addedAt }
        for details in pending {
            guard !paused else { break }
            do {
                try await factsStep(details.id)
            } catch let blocked as Blocked {
                passBlock = blocked.activity
                break
            } catch let waiting as DetailsStore.WaitingForICloud {
                waitForICloud(waiting.id)
            } catch {
                log.error("\(details.id.short, privacy: .public) facts not read this time: \(Self.kind(error), privacy: .public)")
            }
        }
    }

    /// Asks the model for the fields of the kind in `factsPending`. Success, a second failure or a timeout end the
    /// step (`factsPending` cleared); Ollama away keeps it for a later pass. The letter is never marked "needs a look"
    /// for this.
    private func factsStep(_ id: DocumentID) async throws {
        guard let details = known[id], let kind = details.factsPending else { return }
        // The owner fixed the facts meanwhile: nothing to ask.
        if details.factsEdited == true { return try endFactsStep(id, with: nil) }
        let model = try await requireModel()
        let text: String
        switch await factsText(of: details) {
        case .text(let found): text = found
        // Not on this Mac yet, or moved: path upkeep finds it, a later pass asks.
        case .notHere: return
        case .unreadable:
            log.notice("\(id.short, privacy: .public) facts: no text")
            return try endFactsStep(id, with: nil)
        }
        try endFactsStep(id, with: try await askFacts(kind, text: text, id: id, model: model))
    }

    private enum FactsText {
        case text(String)
        case notHere
        case unreadable
    }

    /// The text kept in `.dom/text/`, else read from the PDF.
    private func factsText(of details: DocumentDetails) async -> FactsText {
        if let kept = try? String(contentsOf: folder.textURL(for: details.id), encoding: .utf8), !kept.isEmpty {
            return .text(kept)
        }
        let url = recordedURL(of: details)
        guard exists(url) else { return .notHere }
        guard let read = try? await textReader.read(pdfAt: url) else { return .unreadable }
        return .text(read.text)
    }

    /// That kind's fields. An answer that doesn't check out is asked once more; `nil` after a second failure or a
    /// timeout. Ollama away throws `Blocked`.
    private func askFacts(_ kind: FactKind, text: String, id: DocumentID, model: String) async throws -> Facts? {
        let request = FactsRequest(kind: kind, library: Array(known.values), today: Day(date: now()))
        var messages: [ChatMessage] = [.system(request.systemPrompt), .user(request.userMessage(text: text))]
        for _ in 1...Self.maxAttempts {
            let answer: String
            do {
                answer = try await documentReader.answer(model: model, messages: messages, format: request.schema, timeout: settings.answerTimeout)
            } catch OllamaError.unreachable {
                throw Blocked(activity: .waitingForOllama)
            } catch OllamaError.timeout {
                return nil
            } catch {
                log.error("\(id.short, privacy: .public) facts call failed: \(Self.kind(error), privacy: .public)")
                continue
            }
            do {
                return try FactsAnswer.validate(answer, kind: kind, today: request.today)
            } catch let error as FactsAnswerError {
                messages += [.assistant(answer), .user(request.retryMessage(problem: error.problem))]
            }
        }
        return nil
    }

    /// Clears `factsPending` and writes the facts, read again just before the write; never over the owner's
    /// (`factsEdited`), and a step without facts never removes any.
    private func endFactsStep(_ id: DocumentID, with facts: Facts?) throws {
        guard var current = try store.read(id) else { return }
        let found = Self.found(facts)
        current.factsPending = nil
        if let found, current.factsEdited != true {
            current.facts = found
        }
        try save(current)
        log.info("\(id.short, privacy: .public) facts: \(found == nil ? "none" : "read", privacy: .public)")
    }

    /// An answer without a thing, a field or an extra fact counts as none.
    private static func found(_ facts: Facts?) -> Facts? {
        facts.flatMap { $0.thing != nil || !$0.fields.isEmpty || !$0.extra.isEmpty ? $0 : nil }
    }

    // MARK: Read folder again

    /// Letters with `readFactsAgain`, oldest document first, at most 3 per pass, after Inbox, full Read again requests
    /// and pending facts steps, so new scans and a single Read again never wait behind a whole folder.
    private func readFactsAgainAsked() async {
        let asked = known.values
            .filter { $0.readFactsAgain != nil && $0.state != .reading }
            .sorted { ($0.letterDay, $0.addedAt, $0.id.hex) < ($1.letterDay, $1.addedAt, $1.id.hex) }
        var read = 0
        for details in asked {
            guard !paused, read < Self.factsAgainPerPass else { break }
            do {
                if try await readFactsAgain(details) { read += 1 }
            } catch let blocked as Blocked {
                passBlock = blocked.activity
                break
            } catch let waiting as DetailsStore.WaitingForICloud {
                waitForICloud(waiting.id)
            } catch {
                log.error("\(details.id.short, privacy: .public) facts not read again this time: \(Self.kind(error), privacy: .public)")
            }
        }
    }

    /// Facts only: the kind, then that kind's fields. Writes only `facts` and clears the request. Never renames, moves,
    /// re-tags, makes a thumbnail, sets `rereadAt` or `readAgainFailed`, or touches to-dos, reminders or events, and
    /// isn't shown on the letter's card. A failure just clears the request. Returns whether the letter took a turn.
    private func readFactsAgain(_ details: DocumentDetails) async throws -> Bool {
        guard let asked = details.readFactsAgain else { return false }
        // The owner fixed the facts: theirs stay.
        if details.factsEdited == true {
            try endReadFactsAgain(details.id, asked: asked, with: nil)
            return false
        }
        let model = try await requireModel()
        let text: String
        switch await factsText(of: details) {
        case .text(let found):
            text = found
        case .notHere:
            // A placeholder starts downloading; a moved file is found by path upkeep. Either way, a later pass.
            let placeholder = CloudPlaceholder.placeholderURL(for: recordedURL(of: details))
            if exists(placeholder) { _ = await readiness.check([placeholder]) }
            return false
        case .unreadable:
            log.notice("\(details.id.short, privacy: .public) facts again: no text")
            try endReadFactsAgain(details.id, asked: asked, with: nil)
            return true
        }
        var facts: Facts?
        if let kind = try await askKind(text: text, id: details.id, model: model) {
            facts = try await askFacts(kind, text: text, id: details.id, model: model)
        }
        try endReadFactsAgain(details.id, asked: asked, with: facts)
        return true
    }

    /// What the letter keeps track of; `nil` for none, after a second failure or a timeout. Ollama away throws `Blocked`.
    private func askKind(text: String, id: DocumentID, model: String) async throws -> FactKind? {
        let request = FactsRequest.kindOnly(today: Day(date: now()))
        var messages: [ChatMessage] = [.system(request.systemPrompt), .user(request.userMessage(text: text))]
        for _ in 1...Self.maxAttempts {
            let answer: String
            do {
                answer = try await documentReader.answer(model: model, messages: messages, format: request.schema, timeout: settings.answerTimeout)
            } catch OllamaError.unreachable {
                throw Blocked(activity: .waitingForOllama)
            } catch OllamaError.timeout {
                return nil
            } catch {
                log.error("\(id.short, privacy: .public) kind call failed: \(Self.kind(error), privacy: .public)")
                continue
            }
            do {
                return try request.kind(from: answer)
            } catch let error as FactsAnswerError {
                messages += [.assistant(answer), .user(request.retryMessage(problem: error.problem))]
            }
        }
        return nil
    }

    /// Clears the request this pass picked up (a newer one stays, for a later pass) and writes the facts, read again
    /// just before the write; never over the owner's, and never removes any.
    private func endReadFactsAgain(_ id: DocumentID, asked: Date, with facts: Facts?) throws {
        guard var current = try store.read(id) else { return }
        let before = current
        let found = Self.found(facts)
        if current.readFactsAgain == asked { current.readFactsAgain = nil }
        if let found, current.factsEdited != true { current.facts = found }
        if current != before { try save(current) }
        log.info("\(id.short, privacy: .public) facts again: \(found == nil ? "none" : "read", privacy: .public)")
    }

    /// One deadline reminder per letter with facts, kept in line at the end of every pass.
    private func deadlineReminders() async {
        let outcome = await DeadlineReminders(store: store, writer: toDoWriter)
            .run(library: Array(known.values), today: Day(date: now()), now: now())
        for details in outcome.changed {
            known[details.id] = details
            log.info("\(details.id.short, privacy: .public) deadline reminder \(details.deadlineReminder?.completed == true ? "completed" : "saved", privacy: .public)")
        }
        for id in outcome.failed {
            log.error("\(id.short, privacy: .public) deadline reminder not saved this time")
        }
    }

    /// Each step once; its flag is written right after it succeeds. No access → no flag, tried again later.
    private func finish(_ details: DocumentDetails, at url: URL) async throws {
        var details = details
        let target = folder.inbox.appending(
            path: FileNamer.name(
                date: details.documentDate ?? Day(date: details.addedAt),
                sender: details.sender ?? "",
                type: details.type ?? "",
                subject: details.subject
            ),
            directoryHint: .notDirectory
        )
        let finalName = details.done.renamed ? url.lastPathComponent : FileMover.uniqueURL(for: target, movingFrom: url).lastPathComponent
        // A due date already past stays in the details; no overdue reminder or past event.
        let isPastDue = details.dueDate.map { $0 < Day(date: now()) } ?? false

        if !details.done.reminder {
            if !isPastDue, let item = ToDoItem.reminder(for: details, fileName: finalName) {
                if let saved = await saveToDo(details.id, \.noReminderAccount, { try await toDoWriter.saveReminder(item, now: now()) }) {
                    details.reminder = saved
                    details.done.reminder = true
                    try save(details)
                }
            } else {
                details.done.reminder = true
                try save(details)
            }
        }

        if !details.done.event {
            if !isPastDue, let item = ToDoItem.event(for: details, fileName: finalName) {
                if let saved = await saveToDo(details.id, \.noCalendarAccount, { try await toDoWriter.saveEvent(item) }) {
                    details.calendarEvent = saved
                    details.done.event = true
                    try save(details)
                }
            } else {
                details.done.event = true
                try save(details)
            }
        }

        var current = url
        if !details.done.renamed, !exists(url) {
            // The owner renamed or moved it while it was being read; found again by its ID next pass.
            details.done.renamed = true
            try save(details)
        } else if !details.done.renamed {
            current = try FileMover.move(url, to: target)
            details.fileName = current.lastPathComponent
            details.fileSize = Self.size(of: current)
            details.done.renamed = true
            try save(details)
            log.info("\(details.id.short, privacy: .public) renamed")
        }

        if !details.done.tagged, exists(current) {
            if let suggested = details.suggestedFolder {
                try SuggestionTag.add(suggested, to: current)
            }
            let written = try LabelTags.mirror(details, at: current)
            details.labelTags = written.isEmpty ? nil : written
            details.done.tagged = true
            try save(details)
        }

        if exists(current) {
            makeThumbnail(details.id, from: current)
        }
    }

    /// A first-page picture for the apps; a PDF that gives none keeps the placeholder there.
    private func makeThumbnail(_ id: DocumentID, from url: URL) {
        do {
            if try ThumbnailMaker.makeIfMissing(for: id, fromPDFAt: url, in: folder) {
                log.info("\(id.short, privacy: .public) thumbnail")
            }
        } catch {
            log.error("\(id.short, privacy: .public) thumbnail not written: \(Self.kind(error), privacy: .public)")
        }
    }

    /// `noAccount` is the status flag set while no account takes this kind, and cleared by a write that doesn't fail.
    private func saveToDo(
        _ id: DocumentID, _ noAccount: WritableKeyPath<SorterStatus, Bool>, _ write: () async throws -> ExternalItem?
    ) async -> ExternalItem? {
        do {
            let saved = try await write()
            status[keyPath: noAccount] = false
            return saved
        } catch let error as ToDoWriterError {
            status[keyPath: noAccount] = true
            log.error("\(id.short, privacy: .public) to-do not saved: \(Self.kind(error), privacy: .public)")
            return nil
        } catch {
            log.error("\(id.short, privacy: .public) to-do not saved: \(Self.kind(error), privacy: .public)")
            return nil
        }
    }

    /// Ollama reachable and the chosen model installed and running on this Mac; otherwise the whole queue waits, files untouched.
    private func requireModel() async throws -> String {
        if let passBlock { throw Blocked(activity: passBlock) }
        guard let model = settings.model, !model.isEmpty else { throw Blocked(activity: .chooseModel) }
        guard !LocalModel.isCloud(model) else { throw Blocked(activity: .cloudModel(model)) }
        let installed: [String]
        do {
            installed = try await documentReader.installedModels()
        } catch {
            throw Blocked(activity: .waitingForOllama)
        }
        guard installed.contains(model) || installed.contains("\(model):latest") else {
            throw Blocked(activity: .modelNotInstalled(model))
        }
        return model
    }

    /// Counts a failed attempt. On the second, the file goes to "Needs a look" and keeps its name. Returns whether it gave up.
    private func recordFailure(_ details: DocumentDetails, _ reason: NeedsLookReason, at url: URL) throws -> Bool {
        let count = (attempts[details.id] ?? 0) + 1
        attempts[details.id] = count
        log.notice("\(details.id.short, privacy: .public) attempt \(count) failed: \(reason.rawValue, privacy: .public)")
        guard count >= Self.maxAttempts else { return false }
        try markNeedsLook(details, reason, at: url)
        return true
    }

    private func markNeedsLook(_ details: DocumentDetails, _ reason: NeedsLookReason, at url: URL) throws {
        var details = details
        details.state = .needsLook
        details.needsLookReason = reason
        details.folder = DomFolder.inboxName
        details.fileName = url.lastPathComponent
        details.fileSize = Self.size(of: url)
        attempts[details.id] = nil
        try save(details)
        log.notice("\(details.id.short, privacy: .public) needs a look: \(reason.rawValue, privacy: .public)")
    }

    // MARK: Helpers

    private func publish(_ activity: SorterActivity) {
        status.activity = activity
        continuation.yield(status)
    }

    private func save(_ details: DocumentDetails) throws {
        try store.write(details)
        known[details.id] = details
    }

    private func newDetails(id: DocumentID, at url: URL, originalFileName: String) -> DocumentDetails {
        DocumentDetails(
            id: id, state: .reading, folder: DomFolder.inboxName, fileName: url.lastPathComponent,
            fileSize: Self.size(of: url), originalFileName: originalFileName, addedAt: now()
        )
    }

    /// Visible files in Inbox, plus iCloud placeholders (hidden `.name.icloud`) so their download starts.
    private func inboxFiles() throws -> [URL] {
        try FileManager.default
            .contentsOfDirectory(at: folder.inbox, includingPropertiesForKeys: [.isDirectoryKey], options: [])
            .filter { url in
                if CloudPlaceholder.isPlaceholder(url) { return true }
                guard !url.lastPathComponent.hasPrefix(".") else { return false }
                return (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) != true
            }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    /// Details for the file at this Inbox name. A read document keeps its details even when its bytes change
    /// (the owner marked it up); one not yet read counts only when the bytes still match, so a new file
    /// that reuses the name of one the owner took out is read as new.
    private func knownInInbox(_ url: URL) throws -> DocumentDetails? {
        let named = known.values.filter { $0.folder == DomFolder.inboxName && $0.fileName == url.lastPathComponent }
        if let read = named.first(where: { $0.state == .ready || $0.state == .filed }) { return read }
        guard !named.isEmpty else { return nil }
        let hash = try idCache.id(for: url)
        return named.first { $0.id == hash }
    }

    private func needsReading(_ url: URL) -> Bool {
        if let details = try? knownInInbox(url) { return details.state == .reading }
        let ext = url.pathExtension.lowercased()
        guard ext == Self.pdfExtension || Self.imageExtensions.contains(ext), let hash = try? idCache.id(for: url) else { return false }
        if let details = known[hash] { return details.state == .reading }
        if Self.imageExtensions.contains(ext) {
            return !known.values.contains { $0.originalImage?.sha256 == hash && exists(recordedURL(of: $0)) }
        }
        return true
    }

    private func recordedURL(of details: DocumentDetails) -> URL {
        folder.root
            .appending(path: details.folder, directoryHint: .isDirectory)
            .appending(path: details.fileName, directoryHint: .notDirectory)
    }

    private func isDuplicate(_ details: DocumentDetails, of url: URL) -> Bool {
        let recorded = recordedURL(of: details)
        return exists(recorded) && recorded.standardizedFileURL.path != url.standardizedFileURL.path
    }

    /// A details file that exists but can't be read (a newer schema, broken): leave the document alone, say why in
    /// the log and tell the apps. One that reads now arrived during this pass and is handled on the next.
    private func hasUnreadableDetails(_ id: DocumentID, at url: URL) -> Bool {
        guard exists(folder.detailsURL(for: id)) else { return false }
        do {
            _ = try store.read(id)
        } catch {
            log.error("\(id.short, privacy: .public) details can't be read (\(Self.kind(error), privacy: .public)); left alone")
            passUnreadable.append(url.lastPathComponent)
        }
        return true
    }

    private func needsLookItems() -> [NeedsLookItem] {
        let fromDetails = known.values
            .filter { $0.state == .needsLook && $0.folder == DomFolder.inboxName }
            .map { NeedsLookItem(url: recordedURL(of: $0), cause: .details($0.needsLookReason ?? .unreadable)) }
            .filter { exists($0.url) }
        return (fromDetails + duplicates).sorted {
            $0.url.lastPathComponent.localizedStandardCompare($1.url.lastPathComponent) == .orderedAscending
        }
    }

    private func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
    }

    private static func size(of url: URL) -> Int64 {
        var url = url
        url.removeAllCachedResourceValues()
        return Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
    }

    /// Error kinds only: never a message, which could hold a file name.
    static func kind(_ error: Error) -> String {
        switch error {
        case let error as OllamaError: return "\(error)"
        case let error as TextReadingError: return "\(error)"
        case let error as ToDoWriterError: return "\(error)"
        case let error as DecodingError: return decodingKind(error)
        default:
            let error = error as NSError
            return "\(error.domain) \(error.code)"
        }
    }

    /// The field's name, never its value: "missing state", "bad addedAt", "bad JSON".
    static func decodingKind(_ error: DecodingError) -> String {
        let context: DecodingError.Context
        switch error {
        case .keyNotFound(let key, _): return "missing \(key.stringValue)"
        case .typeMismatch(_, let found), .valueNotFound(_, let found), .dataCorrupted(let found): context = found
        @unknown default: return "decoding"
        }
        let path = context.codingPath.map(\.stringValue).joined(separator: ".")
        return path.isEmpty ? "bad JSON" : "bad \(path)"
    }
}

private extension DocumentDetails {
    /// The fields the model fills in.
    mutating func apply(_ result: ReadResult) {
        sender = result.sender
        senderFull = result.senderFull
        addressee = result.addressee
        type = result.type
        subject = result.subject
        documentDate = result.documentDate
        amount = result.amount
        dueDate = result.dueDate
        toDo = result.toDo
        suggestedFolder = result.suggestedFolder
        suggestedByRule = result.suggestedByRule
        labels = result.labels.isEmpty ? nil : result.labels
        payment = result.payment
        // Asked next, unless the owner fixed the facts: theirs always win.
        if let kind = result.keepTrack, factsEdited != true {
            factsPending = kind
        }
    }
}
