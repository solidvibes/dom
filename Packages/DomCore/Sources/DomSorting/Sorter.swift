import DomCore
import Foundation
import os

/// Reads, names and tags each file in Dom › Inbox, one at a time. Renames only inside Inbox, at most once;
/// never deletes or overwrites a document. Each finished step is recorded in the details, so a restart
/// does only what is missing.
public actor Sorter {
    static let pdfExtension = "pdf"
    static let imageExtensions: Set<String> = ["jpg", "jpeg", "png", "heic", "heif", "tif", "tiff"]
    static let maxAttempts = 2
    static let cardsAgainPerPass = 3
    static let quickRetry = Duration.seconds(5)
    static let longestOllamaWait = Duration.seconds(60)
    static let upkeepInterval: TimeInterval = 10 * 60
    static let tidyInterval: TimeInterval = 10 * 60
    /// While an iPhone reads (an online AI or Apple's AI), the Mac leaves an unclaimed new letter alone this long from
    /// when this run first saw it, so a claim still syncing arrives first.
    static let claimGrace: TimeInterval = 2 * 60

    public nonisolated let statusUpdates: AsyncStream<SorterStatus>
    public private(set) var status: SorterStatus

    private let continuation: AsyncStream<SorterStatus>.Continuation
    private let textReader: TextReading
    /// The household's reader, online ones included: only the first read and Read again ask it, after the gate.
    private let documentReader: DocumentReading
    /// Never online (a local-only `ModelRouter`): numbers, cards, tidy guesses and topic questions ask only it.
    private let localReader: DocumentReading
    private let toDoWriter: ToDoWriting
    private let readiness: FileReadiness
    private let now: @Sendable () -> Date
    private let sleep: @Sendable (Duration) async -> Void
    private let scope: SorterScope
    private let oldSorterRunning: @Sendable () async -> Bool
    private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "DomSorting", category: "sorter")

    private var settings: SorterSettings
    private var nextSettings: SorterSettings?
    private var folder: DomFolder
    private var store: DetailsStore
    private var cardStore: CardStore
    private var paused = false
    private var pauseReason = PauseReason.paused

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
    /// The links tidy upkeep found in filed letters' texts, until the cards' numbers change.
    private var tidyNumbers: [DocumentID: TidyUpkeep.NumberCheck] = [:]
    private var unrenderable: Set<DocumentID> = []
    /// Inbox files whose details couldn't be read in the last whole pass, for the apps; collected in `passUnreadable`.
    private var unreadable: [String] = []
    private var passUnreadable: [String] = []
    /// Letters left alone in the last whole pass until iCloud brings a newer version of their details.
    private var syncing: [DocumentID] = []
    private var passSyncing: [DocumentID] = []
    /// Letters this pass will read, for the apps; each leaves the heartbeat's queue once it no longer waits.
    private var queue: [DocumentID] = []
    /// Inbox letters this pass reads for the first time; a request on any other letter not read yet goes through Read again.
    private var firstReads: Set<DocumentID> = []
    private var reading: DocumentID?
    private var readAgainWait = ReadAgainWait()
    /// The fingerprint of the rules last applied to ready Inbox letters; `nil` after a restart, so the first pass checks them.
    private var appliedRules: String?
    /// When this run first saw an unclaimed new letter, for the claim grace period.
    private var firstSeen: [DocumentID: Date] = [:]
    /// Letters the gate keeps local this pass while nothing local reads here; they wait, the others are read.
    private var heldForLocal: Set<DocumentID> = []
    /// Sort this folder: stop after the letter being read.
    private var sortStopped = false

    public init(
        settings: SorterSettings,
        documentReader: DocumentReading,
        localReader: DocumentReading,
        toDoWriter: ToDoWriting,
        textReader: TextReading = TextReader(),
        readiness: FileReadiness = FileReadiness(),
        now: @escaping @Sendable () -> Date = { Date() },
        sleep: @escaping @Sendable (Duration) async -> Void = { try? await Task.sleep(for: $0) },
        scope: SorterScope = .everyLetter,
        oldSorterRunning: @escaping @Sendable () async -> Bool = { false },
        paused: PauseReason? = nil
    ) {
        self.settings = settings
        self.documentReader = documentReader
        self.localReader = localReader
        self.toDoWriter = toDoWriter
        self.textReader = textReader
        self.readiness = readiness
        self.now = now
        self.sleep = sleep
        self.scope = scope
        self.oldSorterRunning = oldSorterRunning
        self.paused = paused != nil
        self.pauseReason = paused ?? .paused
        // The iPhone writes no heartbeat, and asking iOS for the host name blocks on the network.
        let hostName: String = switch scope {
        case .namedReader(let reader): reader.name
        case .claimed, .sortRun: ""
        case .everyLetter: SorterHeartbeat.currentHostName
        }
        let named: ReaderIdentity? = if case .namedReader(let reader) = scope { reader } else { nil }
        heartbeat = SorterHeartbeat(hostName: hostName, reader: named)
        folder = DomFolder(root: settings.folder)
        store = DetailsStore(folder: folder)
        cardStore = CardStore(folder: folder)
        status = SorterStatus(activity: .allSorted, needsLook: [], access: toDoWriter.access)
        (statusUpdates, continuation) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(1))
    }

    /// Dom on the Mac: only the named reader reads.
    private var reader: ReaderIdentity? {
        if case .namedReader(let reader) = scope { reader } else { nil }
    }

    /// Sort this folder: no passes, heartbeat, claims or cards.
    private var isSortRun: Bool {
        if case .sortRun = scope { true } else { false }
    }

    /// Dom on the iPhone: its install ID, for its claims.
    private var phoneID: String? {
        if case .claimed(let installID) = scope { installID } else { nil }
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

    /// The file being read is finished; nothing else starts until `resume()`. Writes the state once, and only when
    /// this Mac is already the named reader: a pause never claims the role.
    public func pause(_ reason: PauseReason) {
        paused = true
        pauseReason = reason
        followUp?.cancel()
        followUp = nil
        publish(.paused)
        beatWhilePaused()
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
        guard !isSortRun else { return }
        applyNextSettings()
        guard !paused else {
            beatWhilePaused()
            return publish(.paused)
        }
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
            if phoneID == nil { upkeepIfDue() }
            files = try inboxFiles()
            known = Dictionary(try store.all().map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        } catch {
            log.error("Can't open the Dom folder: \(Self.kind(error), privacy: .public)")
            return publish(.cannotOpenFolder)
        }

        let states = await readiness.check(files)
        var ready = zip(files, states).filter { $0.1 == .ready }.map(\.0)
        filesWaiting = ready.count < files.count
        if let phoneID {
            ready = phoneLetters(ready, me: phoneID)
            // Files still downloading are the Mac's letters; the iPhone doesn't poll for them.
            filesWaiting = false
            queue = ready.compactMap(waitingID)
            firstReads = Set(queue)
        } else {
            let firstRead = ready.filter(needsReading).compactMap(waitingID)
            firstReads = Set(firstRead)
            queue = firstRead + askedToReadAgain().map(\.id)
        }
        passTotal = queue.count
        heldForLocal = []
        beat()

        for url in ready {
            guard !paused else { break }
            do {
                try await process(url)
            } catch let blocked as SorterBlocked {
                passBlock = blocked.activity
            } catch let waiting as DetailsStore.WaitingForICloud {
                waitForICloud(waiting.id)
            } catch {
                log.error("A file was skipped this time: \(Self.kind(error), privacy: .public)")
            }
        }
        if !paused, phoneID != nil {
            unreadable = passUnreadable
            syncing = passSyncing
        } else if !paused {
            linkWaitingNumbers()
            await ruleUpkeep()
            await readAgainAsked()
            await readFiledForCards()
            await readCardsAgainAsked()
            await applyCardQuestions()
            await deadlineReminders()
            unreadable = passUnreadable
            syncing = passSyncing
            if passPosition == 0, passBlock == nil { await checkModelWhenIdle() }
            beat(state: passEnd.readerState(pauseReason: pauseReason))
        }

        status.needsLook = needsLookItems()
        publish(paused ? .paused : passEnd)
        await tidyIfIdle()
    }

    /// What the pass ended with: a block, else letters kept for a local reader, else all sorted.
    private var passEnd: SorterActivity {
        passBlock ?? (heldForLocal.isEmpty ? .allSorted : .waitingForLocalReader(letters: heldForLocal.count))
    }

    // MARK: Sort this folder

    /// Sort this folder (scope `.sortRun`): reads each filed letter again, in order, as Read again does but without a
    /// request: the gate per letter, this device's reader (a letter kept local with no local reader here isn't read),
    /// the owner's corrections laid over before the write, never renamed, moved or given a reminder. A letter not filed,
    /// with a Read again waiting, or whose text or details are still coming from iCloud isn't read. Ends when all are
    /// done, on `stopSortRun`, on a block (no key, the AI away) or after `SortLimits`, checked between letters. Logs
    /// hold counts and short IDs only.
    public func sortRun() async -> SortRunOutcome {
        guard case .sortRun(let ids) = scope else { return SortRunOutcome() }
        var outcome = SortRunOutcome()
        do {
            known = Dictionary(try store.all().map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        } catch {
            log.error("Can't open the Dom folder: \(Self.kind(error), privacy: .public)")
            outcome.notRead = ids
            outcome.end = .blocked(.cannotOpenFolder)
            return outcome
        }
        passTotal = ids.count
        passPosition = 0
        let started = now()
        var lastProgress = started
        for (index, id) in ids.enumerated() {
            if sortStopped {
                outcome.end = .stopped
            } else if SortLimits.isOver(started: started, lastProgress: lastProgress, now: now()) {
                outcome.end = .timeLimit
            }
            guard outcome.end == .done else {
                outcome.notRead += ids[index...]
                break
            }
            do {
                if try await sortRead(id) {
                    outcome.read.append(id)
                    lastProgress = now()
                } else {
                    outcome.notRead.append(id)
                }
            } catch let blocked as SorterBlocked {
                outcome.notRead += ids[index...]
                outcome.end = .blocked(blocked.activity)
                break
            } catch let waiting as DetailsStore.WaitingForICloud {
                log.notice("\(waiting.id.short, privacy: .public) sort: waiting for iCloud; not read")
                outcome.notRead.append(id)
            } catch {
                log.error("\(id.short, privacy: .public) sort: not read: \(Self.kind(error), privacy: .public)")
                outcome.notRead.append(id)
            }
        }
        log.info("Sort run: \(outcome.read.count, privacy: .public) read again, \(outcome.notRead.count, privacy: .public) not")
        publish(.allSorted)
        return outcome
    }

    /// Stops a sort run after the letter being read.
    public func stopSortRun() {
        sortStopped = true
    }

    /// One letter of a sort run; whether it was read again.
    private func sortRead(_ id: DocumentID) async throws -> Bool {
        guard let details = try store.read(id), details.state == .filed, details.readAgain == nil else {
            log.notice("\(id.short, privacy: .public) sort: not filed, or Read again waits; not read")
            return false
        }
        known[id] = details
        let url = recordedURL(details)
        switch store.savedText(for: id) {
        case .downloading:
            log.notice("\(id.short, privacy: .public) sort: text downloading; not read")
            return false
        case .text(let text) where !text.isEmpty:
            break
        case .text, .none:
            guard exists(url) else {
                // A placeholder starts downloading for a later run.
                let placeholder = CloudPlaceholder.placeholderURL(for: url)
                if exists(placeholder) { _ = await readiness.check([placeholder]) }
                log.notice("\(id.short, privacy: .public) sort: file not here; not read")
                return false
            }
        }
        guard try await requireModel() != nil else { return false }
        return try await reread(details, at: url, asked: nil) == .read
    }

    // MARK: Tidy guesses

    /// After the pass, only when nothing waits and the local model answers: guesses where account numbers and To rules put filed
    /// letters and topics for letters in old folders (numbers without the model), the model asked about at most 20
    /// letters per 10 minutes. Moves nothing. Stops between letters as soon as a new scan is asked for or the sorter is
    /// paused.
    private func tidyIfIdle() async {
        guard phoneID == nil, !paused, !passRequested, passBlock == nil, !filesWaiting, !queue.contains(where: isWaiting),
              !known.values.contains(where: waitsForCards),
              let localModel = settings.localModel, !localModel.isEmpty
        else { return }
        let now = now()
        if let lastTidy, now.timeIntervalSince(lastTidy) < Self.tidyInterval { return }
        let previous = lastTidy
        lastTidy = now
        var failed = tidyFailed
        var checked = tidyNumbers
        let upkeep = TidyUpkeep(folder: folder, store: store, reader: localReader)
        do {
            let outcome = try await upkeep.run(
                model: { try? await self.localModel() }, timeout: settings.answerTimeout, failed: &failed, checked: &checked,
                shouldStop: { await self.tidyShouldStop() }
            )
            tidyFailed = failed
            tidyNumbers = checked
            if outcome.waitingForModel { lastTidy = previous }
            if outcome.guessed + outcome.none + outcome.failed + outcome.pruned + outcome.ruled + outcome.numbered > 0 {
                log.info("Tidy guesses: \(outcome.guessed, privacy: .public) made, \(outcome.none, privacy: .public) none, \(outcome.ruled, privacy: .public) by rules, \(outcome.numbered, privacy: .public) by numbers, \(outcome.failed, privacy: .public) failed, \(outcome.pruned, privacy: .public) dropped")
            }
        } catch {
            tidyFailed = failed
            tidyNumbers = checked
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

    /// Waiting for Ollama or the chosen AI: try again after 5 s, doubling up to 60 s. Files still arriving: again after 5 s.
    private func scheduleFollowUp() {
        guard !paused else { return }
        let delay: Duration
        if status.activity.isWaiting {
            ollamaWait = ollamaWait == .zero ? Self.quickRetry : min(ollamaWait * 2, Self.longestOllamaWait)
            delay = ollamaWait
        } else {
            ollamaWait = .zero
            guard filesWaiting else { return }
            delay = Self.quickRetry
        }
        followUp = Task {
            await sleep(delay)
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
            cardStore = CardStore(folder: folder)
            idCache = IDCache()
            attempts = [:]
            known = [:]
            heartbeat = SorterHeartbeat(hostName: heartbeat.hostName, reader: reader)
            lastUpkeep = nil
            lastTidy = nil
            tidyFailed = []
            tidyNumbers = [:]
            appliedRules = nil
            unrenderable = []
            unreadable = []
            syncing = []
            readAgainWait = ReadAgainWait()
            firstSeen = [:]
        }
        settings = next
    }

    // MARK: Pipeline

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
        if let phoneID {
            // Dom Sorter names nobody and claims nothing, so while it reads the iPhone reads nothing.
            let me = ReaderIdentity(id: phoneID, name: "")
            return ReaderRole.verdict(ReaderHeartbeat.read(in: folder), me: me, oldSorterRunning: false, now: now()) == .oldSorter
                ? .oldSorterReading : nil
        }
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

    /// With nothing to read, "idle" in the file means the model answered: one local call, no letter is sent.
    private func checkModelWhenIdle() async {
        do {
            _ = try await requireModel()
        } catch let blocked as SorterBlocked {
            passBlock = blocked.activity
        } catch {
            return
        }
    }

    /// Pausing, stopping, or launching paused: one write, only when this Mac is already the named reader, never as
    /// the first heartbeat. No sign of life while paused.
    private func beatWhilePaused() {
        let state = SorterActivity.paused.readerState(pauseReason: pauseReason)
        guard let reader, heartbeat.state != state,
              ReaderRole.verdict(ReaderHeartbeat.read(in: folder), me: reader, oldSorterRunning: false, now: now()) == .thisMac
        else { return }
        beat(state: state)
    }

    /// Writes only when something changed, or as the 10-minute sign of life. Never over another Mac that took the role
    /// meanwhile; this one stops at its next pass. `state` is the pass's final state at its end; in between, the
    /// letter being read, else what was written last.
    private func beat(read: Bool = false, state: ReaderState? = nil) {
        guard phoneID == nil, !isSortRun else { return }
        if let reader, let named = ReaderHeartbeat.read(in: folder)?.readerID, named != reader.id { return }
        let current: ReaderState?
        if reading != nil {
            current = .reading(current: passPosition, total: max(passTotal, passPosition))
        } else if !paused, heartbeat.state == .paused || heartbeat.state == .off {
            current = nil
        } else {
            current = heartbeat.state
        }
        do {
            try heartbeat.beat(
                in: folder, now: now(), read: read, queue: queue.filter(isWaiting), reading: reading, unreadable: unreadable,
                syncing: syncing, model: settings.model, state: state ?? current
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
        status.reading = id
        continuation.yield(status)
        beat()
    }

    private func stopReading() {
        reading = nil
        status.reading = nil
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
        if let made = earlier.first(where: { exists(recordedURL($0)) }) {
            return try moveToOriginals(url, details: made)
        }
        guard !hasUnreadableDetails(hash, at: url), try await requireModel() != nil else { return }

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
        guard try await requireModel() != nil else { return leaveForMac(details.id) }
        guard try mayRead(details.id) else { return }
        let saved = store.savedText(for: details.id)
        let savedSecond = saved == .none ? .none : store.savedSecondText(for: details.id)
        if saved == .downloading || savedSecond == .downloading {
            // The iPhone read it first; its text or second reading is on its way from iCloud.
            filesWaiting = true
            log.notice("\(details.id.short, privacy: .public) text downloading; read on a later pass")
            return
        }
        passPosition += 1
        publish(.reading(current: passPosition, total: max(passTotal, passPosition)))
        startReading(details.id)
        defer { stopReading() }

        let text: ReadText
        do {
            text = try await letterText(saved, savedSecond, at: url, id: details.id)
        } catch TextReadingError.locked {
            return try markNeedsLook(details, .locked, at: url)
        } catch TextReadingError.unreadable {
            return try markNeedsLook(details, .unreadable, at: url)
        } catch {
            _ = try recordFailure(details, .unreadable, at: url)
            return
        }

        let doors = try doors()
        let first = doors.certain(text: text.text)
        let step = FirstStep(first.path)
        log.info("\(details.id.short, privacy: .public) first step: \(step.rawValue, privacy: .public)")
        let fileCreated = try? url.resourceValues(forKeys: [.creationDateKey]).creationDate
        var result: ReadResult
        var answeredBy: String?
        if let asIs = first.path.asIs {
            result = AsIsReading.result(
                asIs, path: first.path, text: text.text, second: text.second, number: first.number, doors: doors,
                labels: Library.labelUses(in: Array(known.values)).map(\.name), today: Day(date: now()), fileCreated: fileCreated,
                addedAt: details.addedAt
            )
        } else {
            guard let model = try await plannedModel(details.id, text: text.text, knownFolder: nil, certainFolder: first.path.folder)
            else { return leaveForMac(details.id) }
            let asked: (result: ReadResult, path: DoorWalk.Path)?
            do {
                asked = try await ask(
                    model, text: text.text, second: text.second, id: details.id, fileCreated: fileCreated, addedAt: details.addedAt,
                    doors: doors, within: first.path.folder, giveUp: { try recordFailure(details, $0, at: url) }
                )
            } catch is RefusedOnPhone {
                return leaveForMac(details.id)
            }
            guard let answered = asked else { return }
            let linked = await numbered(
                answered.result, text: text.text, id: details.id, inInbox: true, model: try await localModel(),
                firstStep: first.path.cardDoor == nil ? nil : first.number
            )
            result = RuleUpkeep.labelled(linked, by: answered.path)
            answeredBy = model
        }

        result = try corrected(result, for: details.id)
        var ready = details
        ready.state = .ready
        ready.needsLookReason = nil
        ready.pageCount = text.pageCount
        ready.readAt = now()
        // A Read again asked while it waited for this first read is answered by it.
        ready.readAgain = nil
        ready.readAgainFailed = nil
        ready.apply(result)
        if result.reminderOff { ready.reminderOff = true }
        if result.readByRule == nil {
            ready.readWith = answeredBy.map { ReadWith(model: $0, ocr: text.usedOCR, place: settings.place) }
            askIfNotForYou(&ready)
        } else {
            // Named by the rule: no card step and no "Not for you?".
            ready.cardsRead = now()
        }
        attempts[details.id] = nil
        try save(ready)
        log.info("\(details.id.short, privacy: .public) read")
        reading = nil
        beat(read: true)
        try await finish(ready, at: url)
    }

    /// The owner's corrections laid over the answer, read right before the details are written, so one made while the
    /// model was answering still counts. While the file is still coming from iCloud the letter is left for a later pass.
    private func corrected(_ result: ReadResult, for id: DocumentID) throws -> ReadResult {
        switch CorrectionStore(folder: folder).find(id) {
        case .downloading: throw DetailsStore.WaitingForICloud(id: id)
        case .none, .unreadable: return result
        case .corrections(let corrections): return corrections.applied(to: result, today: Day(date: now()))
        }
    }

    /// The saved text when there is one (the iPhone may have read the letter first), with its second reading when
    /// that device saved one, and the page count and OCR flag from the PDF's layout; else the PDF read now, its text
    /// and second reading saved unless another device saved a text meanwhile. A saved text never gets a second reading.
    private func letterText(
        _ saved: DetailsStore.SavedText, _ savedSecond: DetailsStore.SavedSecondReading, at url: URL, id: DocumentID
    ) async throws -> ReadText {
        if case .text(let text) = saved, !text.isEmpty {
            let layout = try textReader.layout(pdfAt: url)
            var second: SecondReading?
            if case .reading(let reading) = savedSecond { second = reading }
            return ReadText(text: text, pageCount: layout.pageCount, usedOCR: layout.needsOCR, second: second)
        }
        let read = try await textReader.read(pdfAt: url)
        if try store.addText(read.text, for: id), let second = read.second {
            try store.addSecondText(second, for: id)
        }
        return read
    }

    /// A first read of a letter addressed to someone else asks "Not for you?"; only the answer is logged.
    private func askIfNotForYou(_ details: inout DocumentDetails) {
        guard details.forYou == nil else { return }
        let names = Profile(cards: cardStore.cards(), letters: Array(known.values), today: Day(date: now())).names
        guard AddresseeCheck.isSomeoneElse(addressee: details.addressee, names: names, rules: RuleStore(folder: folder).read()) else { return }
        details.forYou = .asking
        let short = details.id.short
        log.info("\(short, privacy: .public) forYou: \(ForYou.asking.rawValue, privacy: .public)")
    }

    /// The owner's doors and the card doors, read for each letter so a door, topic or card changed on the iPhone counts
    /// on the next one.
    private func doors() throws -> Doors {
        Doors(
            rules: RuleStore(folder: folder).read(), cards: cardStore.cards(), letters: Array(known.values),
            topics: TopicStore(folder: folder).read(), folders: try folder.folderPaths()
        )
    }

    /// The model's checked answer, asked inside `within` (the folder the doors reached before the model), with the
    /// doors walked on it; an invalid one is sent back once with what was wrong. `nil` when there is none this time:
    /// `giveUp` hears each failure and says whether to stop asking. A reader that can't be asked now (no working key,
    /// the device locked, busy, offline, Apple's AI not ready) blocks the queue without counting an attempt; a refusal
    /// or an answer that isn't one counts as a failed answer.
    private func ask(
        _ model: String, text: String, second: SecondReading?, id: DocumentID, fileCreated: Date?, addedAt: Date,
        doors: Doors, within: FolderPath?, giveUp: (NeedsLookReason) throws -> Bool
    ) async throws -> (result: ReadResult, path: DoorWalk.Path)? {
        let budget = documentReader.budget(for: model)
        let isOnline = ReaderKind(model: model).isOnline
        let request = ReadingRequest(
            topics: doors.topics,
            folders: doors.folders,
            labels: Library.labelUses(in: Array(known.values)).map(\.name),
            today: Day(date: now()),
            within: within,
            budget: budget,
            placeUses: budget.ranksPlacesByUse ? Dictionary(known.values.map { ($0.folder, 1) }, uniquingKeysWith: +) : [:],
            excluded: isOnline ? settings.choice.map { exclusions($0).folders } ?? [] : [],
            readsEverything: isOnline
        )
        let opening: [ChatMessage] = [.system(request.systemPrompt), .user(await request.fittedUserMessage(text: text))]
        var messages = opening
        var isRetry = false
        while true {
            let answer: String
            do {
                answer = try await documentReader.answer(
                    model: model, messages: messages, format: request.schema, timeout: settings.answerTimeout
                )
            } catch OllamaError.unreachable {
                throw SorterBlocked(activity: .waitingForOllama)
            } catch OllamaError.timeout, OnlineReaderError.timeout {
                _ = try giveUp(.modelTimeout)
                return nil
            } catch OnlineReaderError.noKey, OnlineReaderError.keyRejected, OnlineReaderError.noCredit {
                throw SorterBlocked(activity: .needsKey)
            } catch OnlineReaderError.keyLocked {
                throw SorterBlocked(activity: .waitingForAI(.keyLocked))
            } catch OnlineReaderError.busy, OnlineReaderError.offline {
                throw SorterBlocked(activity: .waitingForAI(.unreachable))
            } catch AppleReaderError.notReady {
                throw SorterBlocked(activity: .waitingForAI(.appleNotReady))
            } catch AppleReaderError.refused where phoneID != nil {
                throw RefusedOnPhone()
            } catch {
                log.error("\(id.short, privacy: .public) model call failed: \(Self.kind(error), privacy: .public)")
                _ = try giveUp(.modelAnswer)
                return nil
            }

            let result: ReadResult
            do {
                result = try ModelAnswer.validate(
                    answer, places: request.places, topicAreas: request.topicAreas, employerArea: request.employerArea, folders: request.folders,
                    labels: request.labels, today: request.today, fallbackDate: Day(date: fileCreated ?? now()),
                    scanDay: { TextFindings.scanDay(fileCreated: fileCreated, letterDate: $0, addedAt: addedAt) },
                    text: text, second: second, isRetry: isRetry, readsEverything: request.readsEverything
                )
            } catch let error as ModelAnswerError {
                if try giveUp(.modelAnswer) { return nil }
                let retry = ChatMessage.user(request.retryMessage(problem: error.problem))
                messages = budget.retryRebuilds ? opening + [retry] : messages + [.assistant(answer), retry]
                isRetry = true
                continue
            }
            return await rulesUpkeep.apply(doors, to: result, text: text, model: try await localModel())
        }
    }

    // MARK: Numbers

    private var numberReader: NumberReader {
        NumberReader(folder: folder, store: store, cards: cardStore, asker: cardReader)
    }

    /// The number step after the model's answer, with the number of a card door the first step passed taken as is;
    /// only its outcome is logged.
    private func numbered(
        _ result: ReadResult, text: String, id: DocumentID, inInbox: Bool, model: String?, firstStep: (shown: String, slot: NumberSlot)? = nil
    ) async -> ReadResult {
        let read = await numberReader.read(
            result, text: text, letters: Array(known.values), inInbox: inInbox, model: model, today: Day(date: now()), firstStep: firstStep
        )
        log.info("\(id.short, privacy: .public) number: \(read.outcome.rawValue, privacy: .public)")
        return read.result
    }

    /// Open questions whose number a card or an answer on another letter has settled, every pass.
    private func linkWaitingNumbers() {
        let outcome = numberReader.linkWaiting(Array(known.values))
        for details in outcome.written {
            known[details.id] = details
        }
        for id in outcome.waitingForICloud {
            waitForICloud(id)
        }
        for failure in outcome.failed {
            log.error("\(failure.id.short, privacy: .public) number not linked this time: \(Self.kind(failure.error), privacy: .public)")
        }
        if !outcome.written.isEmpty {
            // Their card doors decide the folder: the doors' upkeep walks them this pass.
            appliedRules = nil
            log.info("Numbers: \(outcome.written.count, privacy: .public) waiting letters settled")
        }
    }

    // MARK: Rules

    private var rulesUpkeep: RuleUpkeep {
        RuleUpkeep(folder: folder, store: store, reader: localReader, timeout: settings.answerTimeout, recordedURL: recordedURL)
    }

    /// When the doors (the owner's or the cards') changed since they were last applied, each ready letter in Inbox is
    /// walked once. Never renames, never asks the full question again; a topic question only while no new scan waits.
    private func ruleUpkeep() async {
        guard let doors = try? doors() else { return }
        let fingerprint = doors.fingerprint
        guard fingerprint != appliedRules else { return }
        let letters = known.values
            .filter { $0.state == .ready && $0.folder == DomFolder.inboxName }
            .sorted { ($0.addedAt, $0.id.hex) < ($1.addedAt, $1.id.hex) }
        let outcome = await rulesUpkeep.run(
            doors, letters: letters, isPaused: { await self.paused },
            mayAskTopic: { await !self.passRequested }, model: { try? await self.localModel() }
        )
        for details in outcome.written {
            known[details.id] = details
        }
        for id in outcome.waitingForICloud {
            waitForICloud(id)
        }
        for failure in outcome.failed {
            log.error("\(failure.id.short, privacy: .public) rule not applied this time: \(Self.kind(failure.error), privacy: .public)")
        }
        if outcome.complete { appliedRules = fingerprint }
        if !outcome.written.isEmpty { log.info("Rules: \(outcome.written.count, privacy: .public) Inbox suggestions updated") }
    }

    // MARK: Read again

    /// Never a letter this pass reads for the first time, so it is read once; a letter not read yet that this pass
    /// doesn't read (moved out of Inbox, only a placeholder) goes through Read again.
    private func isAskedToReadAgain(_ details: DocumentDetails) -> Bool {
        details.readAgain != nil && !firstReads.contains(details.id)
    }

    /// Oldest request first.
    private func askedToReadAgain() -> [DocumentDetails] {
        known.values.filter(isAskedToReadAgain).sorted { ($0.readAgain ?? .distantPast) < ($1.readAgain ?? .distantPast) }
    }

    /// Letters the owner asked to have read again, in any folder. Only downloaded files are read; a placeholder
    /// starts downloading and waits for a later pass. A letter that can't be found waits for path upkeep. Either
    /// wait ends after `ReadAgainWait.patience` with the reason, so the apps offer Try again.
    private func readAgainAsked() async {
        var found: [(DocumentDetails, URL)] = []
        for details in askedToReadAgain() {
            let url = recordedURL(details)
            let placeholder = CloudPlaceholder.placeholderURL(for: url)
            if exists(url), details.state == .reading, (try? idCache.id(for: url)) != details.id {
                // Not read yet and its file now holds other bytes: those are read as a new letter, so this one waits.
                stalled(details, .notFound)
            } else if exists(url) {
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
            readAgainWait.end(details.id)
            do {
                try await readAgain(details, at: url)
            } catch let blocked as SorterBlocked {
                passBlock = blocked.activity
                break
            } catch let waiting as DetailsStore.WaitingForICloud {
                waitForICloud(waiting.id)
            } catch {
                log.error("\(details.id.short, privacy: .public) not read again this time: \(Self.kind(error), privacy: .public)")
            }
        }
    }

    /// The first time this run sees a request wait, notes when; after `ReadAgainWait.patience` it fails with the reason.
    private func stalled(_ details: DocumentDetails, _ failure: ReadAgainFailure) {
        guard let asked = details.readAgain else { return }
        switch readAgainWait.note(details.id, asked: asked, now: now()) {
        case .started:
            log.notice("\(details.id.short, privacy: .public) read again waits: \(failure.rawValue, privacy: .public)")
        case .waiting:
            return
        case .givesUp:
            do {
                try failReadAgain(details.id, asked: asked, because: failure)
                readAgainWait.end(details.id)
                log.notice("\(details.id.short, privacy: .public) read again: \(failure.rawValue, privacy: .public)")
            } catch let waiting as DetailsStore.WaitingForICloud {
                waitForICloud(waiting.id)
            } catch {
                log.error("\(details.id.short, privacy: .public) read again not given up this time: \(Self.kind(error), privacy: .public)")
            }
        }
    }

    /// The owner's Read again: the letter read again, or the request cleared with why it failed.
    private func readAgain(_ details: DocumentDetails, at url: URL) async throws {
        guard let asked = details.readAgain, try await requireModel() != nil else { return }
        if case .failed(let failure) = try await reread(details, at: url, asked: asked) {
            try failReadAgain(details.id, asked: asked, because: failure)
        }
    }

    enum Reread: Equatable {
        case read
        /// Another device or a local reader not here reads it; nothing changed.
        case left
        case failed(ReadAgainFailure)
    }

    /// Asks the model again, using the text kept in `.dom/text/` when it is there, then writes the new fields; `asked`,
    /// the owner's request, is cleared (`nil` for Sort this folder). A letter that needed a look and was never renamed
    /// in Inbox then finishes like a first read. Any other letter is never renamed or moved and gets no reminder or
    /// event added, changed or removed. A payment mark the owner switched, and the to-do with it, stay as they are.
    private func reread(_ details: DocumentDetails, at url: URL, asked: Date?) async throws -> Reread {
        passPosition += 1
        publish(.reading(current: passPosition, total: max(passTotal, passPosition)))
        startReading(details.id)
        defer { stopReading() }

        var pageCount = details.pageCount
        var usedOCR = details.readWith?.ocr ?? false
        let text: String
        var second: SecondReading?
        if let kept = try? String(contentsOf: folder.textURL(for: details.id), encoding: .utf8), !kept.isEmpty {
            text = kept
            if case .reading(let reading) = store.savedSecondText(for: details.id) { second = reading }
        } else {
            do {
                let read = try await textReader.read(pdfAt: url)
                text = read.text
                second = read.second
                pageCount = read.pageCount
                usedOCR = read.usedOCR
                try store.writeText(text, for: details.id)
                if let second { _ = try store.addSecondText(second, for: details.id) }
            } catch {
                log.notice("\(details.id.short, privacy: .public) read again: no text")
                return .failed(.noText)
            }
        }

        let fileCreated = try? url.resourceValues(forKeys: [.creationDateKey]).creationDate
        var failures = 0
        var lastFailure = ReadAgainFailure.noAnswer
        let doors = try doors()
        let first = doors.certain(text: text)
        guard let model = try await plannedModel(
            details.id, text: text, knownFolder: Self.knownFolder(details), certainFolder: first.path.folder
        ) else { return .left }
        guard let answered = try await ask(
            model, text: text, second: second, id: details.id, fileCreated: fileCreated, addedAt: details.addedAt,
            doors: doors, within: first.path.folder, giveUp: { reason in
                failures += 1
                lastFailure = reason == .modelTimeout ? .tooSlow : .noAnswer
                return failures >= Self.maxAttempts
            }
        ) else {
            log.notice("\(details.id.short, privacy: .public) read again: \(lastFailure.rawValue, privacy: .public)")
            return .failed(lastFailure)
        }
        let linked = await numbered(
            answered.result, text: text, id: details.id, inInbox: details.folder == DomFolder.inboxName, model: try await localModel(),
            firstStep: first.path.cardDoor == nil ? nil : first.number
        )
        let result = try corrected(RuleUpkeep.labelled(linked, by: answered.path), for: details.id)

        guard let before = try store.read(details.id) else { return .left }
        let oldSuggestion = before.suggestedFolder
        let update = ReadAgainUpdate(
            result: result, asked: asked, model: model, pageCount: pageCount, usedOCR: usedOCR, now: now(), place: settings.place,
            cards: cardStore.cards()
        ).applied(to: before)
        var current = update.details
        if update.firstRead {
            if result.reminderOff { current.reminderOff = true }
            askIfNotForYou(&current)
            try save(current)
            log.info("\(details.id.short, privacy: .public) read again")
            reading = nil
            beat(read: true)
            try await finish(current, at: url, fileRequest: false)
            return .read
        }
        #if os(macOS)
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
        #endif
        try save(current)
        log.info("\(details.id.short, privacy: .public) read again")
        reading = nil
        beat(read: true)
        makeThumbnail(details.id, from: url)
        // A filed letter is read for cards again at once; it replaces its own earlier values. A sort run leaves that to
        // the reading Mac's next pass.
        if !isSortRun, current.readCardsAgain != nil, await readForCards(current) == nil, let passBlock {
            throw SorterBlocked(activity: passBlock)
        }
        return .read
    }

    /// Clears the request and says why, so the apps can offer Try again. Only the request this pass picked up;
    /// a newer one stays. The details stay as they were.
    private func failReadAgain(_ id: DocumentID, asked: Date, because failure: ReadAgainFailure) throws {
        guard var current = try store.read(id), current.readAgain == asked else { return }
        current.readAgain = nil
        current.readAgainFailed = failure
        try save(current)
    }

    // MARK: Cards and deadline reminders

    private var cardReader: CardReader {
        CardReader(
            folder: folder, store: store, cards: cardStore, reader: localReader, textReader: textReader,
            timeout: settings.answerTimeout, recordedURL: recordedURL
        )
    }

    /// Letters brought in from `cardsSince` on are read for cards once filed; older ones only through Read folder again.
    private var cardsSince: Date {
        heartbeat.cardsSince(in: folder) {
            known.values.filter { $0.folder == DomFolder.inboxName }.map(\.addedAt).min() ?? now()
        }
    }

    private func isFiled(_ details: DocumentDetails) -> Bool {
        CardsWaiting.isFiled(details)
    }

    private func waitsForCards(_ details: DocumentDetails) -> Bool {
        CardsWaiting.isWaiting(details, cardsSince: cardsSince)
    }

    /// Filed letters not yet read for cards, oldest first, after Inbox and full Read again requests.
    private func readFiledForCards() async {
        guard (try? await localModel()) != nil else { return }
        let since = cardsSince
        let waiting = known.values
            .filter { isFiled($0) && $0.readCardsAgain == nil && $0.cardsRead == nil && $0.addedAt >= since }
            .sorted { CardLetter(details: $0) < CardLetter(details: $1) }
        for details in waiting {
            guard !paused, await readForCards(details) != nil else { break }
        }
    }

    /// Letters with `readCardsAgain`, oldest letter first, at most 3 per pass, after new filed letters, so new scans
    /// and a single Read again never wait behind a whole folder.
    private func readCardsAgainAsked() async {
        guard (try? await localModel()) != nil else { return }
        let asked = known.values
            .filter { isFiled($0) && $0.readCardsAgain != nil }
            .sorted { CardLetter(details: $0) < CardLetter(details: $1) }
        var read = 0
        for details in asked {
            guard !paused, read < Self.cardsAgainPerPass else { break }
            guard let tookTurn = await readForCards(details) else { break }
            if tookTurn { read += 1 }
        }
    }

    /// One letter's card step with its failures logged: whether it took a turn (its text was there), `nil` when the
    /// pass should stop (Ollama away, a block).
    private func readForCards(_ details: DocumentDetails) async -> Bool? {
        do {
            return try await cardStep(details.id)
        } catch let blocked as SorterBlocked {
            passBlock = blocked.activity
            return nil
        } catch let waiting as DetailsStore.WaitingForICloud {
            waitForICloud(waiting.id)
        } catch let waiting as CardStore.WaitingForICloud {
            log.notice("\(details.id.short, privacy: .public) card \(waiting.id.short, privacy: .public) waiting for iCloud; left alone")
        } catch {
            log.error("\(details.id.short, privacy: .public) not read for cards this time: \(Self.kind(error), privacy: .public)")
        }
        return true
    }

    /// Question 1 picks the card and section, question 2 its values; the card is filled, or a question for the owner
    /// saved on the letter. Ollama away throws `SorterBlocked`; a letter not here yet, or no local model now, waits
    /// for a later pass. Returns whether it took a turn.
    @discardableResult
    private func cardStep(_ id: DocumentID) async throws -> Bool {
        guard let details = known[id], isFiled(details), let model = try await localModel() else { return false }
        let ended = try await cardReader.read(details, model: model, today: Day(date: now()), now: now())
        for error in ended.failedCalls {
            log.error("\(id.short, privacy: .public) card call failed: \(Self.kind(error), privacy: .public)")
        }
        if ended.ollamaAway { throw SorterBlocked(activity: .waitingForOllama) }
        if let written = ended.written { known[id] = written }
        switch ended.result {
        case .filled(let card, let section, let madeMe):
            log.info("\(id.short, privacy: .public) cards: \(madeMe ? "made" : "filled", privacy: .public) \(card.short, privacy: .public) \(section, privacy: .public)")
        case .asked:
            log.info("\(id.short, privacy: .public) cards: question")
        case .nothing:
            log.info("\(id.short, privacy: .public) cards: none")
        case .noText:
            log.notice("\(id.short, privacy: .public) cards: no text")
        case .notWritable:
            log.notice("\(id.short, privacy: .public) cards: card not writable by this Dom")
        case .notHere:
            // A placeholder starts downloading; a moved file is found by path upkeep. Either way, a later pass.
            let placeholder = CloudPlaceholder.placeholderURL(for: recordedURL(details))
            if exists(placeholder) { _ = await readiness.check([placeholder]) }
            return false
        }
        return true
    }

    /// A waiting question whose identity a card now matches (made by an answer or by hand) is filled there and cleared.
    private func applyCardQuestions() async {
        for details in known.values where details.cardQuestion != nil {
            guard !paused else { break }
            do {
                guard let applied = try cardReader.applyQuestion(details, now: now()) else { continue }
                known[details.id] = applied.written
                log.info("\(details.id.short, privacy: .public) cards: question applied to \(applied.card.short, privacy: .public)")
            } catch let waiting as DetailsStore.WaitingForICloud {
                waitForICloud(waiting.id)
            } catch {
                log.error("\(details.id.short, privacy: .public) question not applied this time: \(Self.kind(error), privacy: .public)")
            }
        }
    }

    /// Deadline reminders from the cards' sections; old letter reminders ticked done first, kept in line at the end
    /// of every pass.
    private func deadlineReminders() async {
        let outcome = await DeadlineReminders(store: store, cardStore: cardStore, writer: toDoWriter)
            .run(library: Array(known.values), cards: cardStore.cards(), cardsSince: cardsSince, today: Day(date: now()), now: now())
        for details in outcome.completedLetters {
            known[details.id] = details
            log.info("\(details.id.short, privacy: .public) letter deadline reminder completed")
        }
        for section in outcome.sections {
            log.info("\(section.card.short, privacy: .public) \(section.section, privacy: .public) deadline reminders saved")
        }
        for id in outcome.failedLetters {
            log.error("\(id.short, privacy: .public) letter deadline reminder not completed this time")
        }
        for failure in outcome.failedCards {
            log.error("\(failure.card.short, privacy: .public) deadline reminders not saved this time: \(Self.kind(failure.error), privacy: .public)")
        }
    }

    /// Each step once; its flag is written right after it succeeds. No access → no flag, tried again later. Then the
    /// owner's filing request, if any, once the letter has its name and its to-dos; Read again (`fileRequest: false`)
    /// never acts on one. A to-do not saved keeps the letter in Inbox, so this runs again next pass.
    private func finish(_ details: DocumentDetails, at url: URL, fileRequest: Bool = true) async throws {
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
        // A due date already past stays in the details; no overdue reminder or past event. A letter that asks "Not for
        // you?" or isn't the owner's gets neither; both count as done, so a filing request goes on.
        // A rule's "No reminder" (`reminderOff` on a first read) makes neither.
        let isPastDue = details.dueDate.map { $0 < Day(date: now()) } ?? false
        let makesToDos = !isPastDue && !details.isHeld && details.reminderOff != true

        if !details.done.reminder {
            if makesToDos, let item = ToDoItem.reminder(for: details, fileName: finalName, now: now()) {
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
            if makesToDos, let item = ToDoItem.event(for: details, fileName: finalName, now: now()) {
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

        if fileRequest, details.done.renamed, details.done.reminder, details.done.event, exists(current), let carried = try carryOutFileRequest(details.id, at: current) {
            details = carried.details
            current = carried.url
        }

        // Tags are Finder metadata, only the Mac's: a letter the iPhone read keeps `tagged` open for the Mac's next pass.
        #if os(macOS)
        if phoneID == nil, !details.done.tagged, exists(current) {
            if let suggested = details.suggestedFolder {
                try SuggestionTag.add(suggested, to: current)
            }
            let written = try LabelTags.mirror(details, at: current)
            details.labelTags = written.isEmpty ? nil : written
            details.done.tagged = true
            try save(details)
        }
        #endif

        if exists(current) {
            makeThumbnail(details.id, from: current)
        }
    }

    private var requestFiling: RequestFiling {
        RequestFiling(folder: folder, store: store, cards: cardStore)
    }

    /// The letter's details and place after its filing request; `nil` when there is none to carry out now. A request
    /// still on its way from iCloud waits for a later pass. Only the outcome is logged, never the folder.
    private func carryOutFileRequest(_ id: DocumentID, at url: URL) throws -> (details: DocumentDetails, url: URL)? {
        switch try requestFiling.carryOut(id, at: url, letters: Array(known.values)) {
        case .nothing:
            return nil
        case .downloading:
            filesWaiting = true
            log.notice("\(id.short, privacy: .public) filing request downloading; carried out on a later pass")
            return nil
        case .done(let outcome, let details, let url):
            known[id] = details
            log.info("\(id.short, privacy: .public) filing request: \(outcome.rawValue, privacy: .public)")
            return (details, url)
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

    /// The reader for a letter with this gate verdict, from the list of what is ready (no letter is sent); `nil` when
    /// another device reads it. With no household choice: the chosen model, local, installed and running on this Mac.
    /// Nothing to read with: the whole queue waits, files untouched.
    private func requireModel(_ verdict: OnlineGate.Verdict = .allowed) async throws -> String? {
        if let passBlock { throw SorterBlocked(activity: passBlock) }
        if let choice = settings.choice {
            let ready = ReadingPlan.Ready(installed: (try? await documentReader.installedModels()) ?? [], ollamaChosen: choice.ollamaModel)
            switch ReadingPlan.reader(choice: choice.reader, place: settings.place, ready: ready, gate: verdict) {
            case .read(let model): return model
            case .leave: return nil
            case .wait(.ollama): throw SorterBlocked(activity: .waitingForOllama)
            case .wait: throw SorterBlocked(activity: .noLocalReader)
            }
        }
        guard let model = settings.model, !model.isEmpty else { throw SorterBlocked(activity: .chooseModel) }
        guard !LocalModel.isCloud(model) else { throw SorterBlocked(activity: .cloudModel(model)) }
        // Online reading needs the household's choice: its exclusions are what the gate checks.
        guard !ReaderKind(model: model).isOnline else { throw SorterBlocked(activity: .chooseModel) }
        let installed: [String]
        do {
            installed = try await documentReader.installedModels()
        } catch {
            throw SorterBlocked(activity: .waitingForOllama)
        }
        guard installed.contains(model) || installed.contains("\(model):latest") else {
            throw SorterBlocked(activity: .modelNotInstalled(model))
        }
        return model
    }

    /// The local model for the steps that never go online, when `localReader` has it now; `nil`: they skip this pass.
    /// Never an online or cloud model.
    private func localModel() async throws -> String? {
        if let passBlock { throw SorterBlocked(activity: passBlock) }
        guard let model = settings.localModel, !model.isEmpty, !LocalModel.isCloud(model), !ReaderKind(model: model).isOnline,
              let installed = try? await localReader.installedModels(),
              installed.contains(model) || installed.contains("\(model):latest")
        else { return nil }
        return model
    }

    // MARK: Gate and claims

    /// The reader for this letter now: the gate first (the folder it is in or was suggested, the certain walk's folder,
    /// then the word stems, with the household's exclusions), then `ReadingPlan`. `nil`: another device reads it. Only
    /// the gate's reason is logged, with the short ID.
    private func plannedModel(_ id: DocumentID, text: String, knownFolder: FolderPath?, certainFolder: FolderPath?) async throws -> String? {
        guard let choice = settings.choice else { return try await requireModel() }
        let excluded = exclusions(choice)
        let verdict = OnlineGate.check(
            knownFolder: knownFolder, certainFolder: certainFolder, text: text, excluded: excluded.folders, mePapers: excluded.mePapers
        )
        if case .local(let reason) = verdict, choice.reader?.isOnline == true {
            log.info("\(id.short, privacy: .public) local: \(reason.rawValue, privacy: .public)")
        }
        do {
            return try await requireModel(verdict)
        } catch let blocked as SorterBlocked where verdict != .allowed && blocked.activity == .noLocalReader && passBlock == nil {
            // Only this letter needs a local reader; the others are still read.
            heldForLocal.insert(id)
            log.notice("\(id.short, privacy: .public) waits for a local reader")
            return nil
        }
    }

    /// The settings' exclusions joined with those in `reading.json` now, so a folder kept offline on another device
    /// counts before this one's settings catch up.
    private func exclusions(_ choice: ReadingChoice) -> (folders: [String], mePapers: Bool) {
        let choices = [choice, ReadingChoiceStore(folder: folder).read()].compactMap { $0 }
        return (choices.flatMap(\.excludedFolders), choices.contains(where: \.mePapersExcluded))
    }

    /// Where a letter read again is, for the gate: its folder, or in Inbox the folder it was suggested for.
    static func knownFolder(_ details: DocumentDetails) -> FolderPath? {
        (details.folder == DomFolder.inboxName ? details.suggestedFolder : details.folder).flatMap(FolderPath.init(path:))
    }

    /// Before a first read, when the household has a choice: whether this device may read the letter. A fresh claim of
    /// another device, one this build can't read, or one still downloading leaves it alone. While an iPhone reads (an
    /// online AI or Apple's AI), the Mac first waits `claimGrace` from when this run first saw an unclaimed letter. Then
    /// it writes its own claim; another device that got there first wins. A stale claim lets the named Mac read; the
    /// iPhone reads only its own fresh claims, and never a letter given up. With no reader identity (Dom Sorter) there
    /// are no claims. Only the outcome is logged.
    private func mayRead(_ id: DocumentID) throws -> Bool {
        guard let choice = settings.choice else { return phoneID == nil }
        let me: String
        switch scope {
        case .everyLetter: return true
        case .namedReader(let reader): me = reader.id
        case .claimed(let installID): me = installID
        case .sortRun: return false
        }
        let onPhone = phoneID != nil
        let claims = ReadClaimStore(folder: folder)
        func allows(_ found: ReadClaimStore.Found) -> Bool {
            switch found {
            case .claim(let claim) where claim.installID == me:
                if onPhone, !phoneMayResume(claim) {
                    log.notice("\(id.short, privacy: .public) claim: stale; left for the Mac")
                    return false
                }
                return true
            case .claim(let claim) where claim.isFresh(now: now()) || onPhone:
                log.notice("\(id.short, privacy: .public) claim: another device reads it")
                return false
            case .claim:
                return true
            case .none:
                // Only a released claim's file blocks `create` and still finds none. The Mac reads it; the iPhone that
                // gave it up, or saw another give it up, leaves it.
                return !onPhone
            case .downloading:
                filesWaiting = true
                log.notice("\(id.short, privacy: .public) claim: downloading")
                return false
            case .unreadable:
                log.notice("\(id.short, privacy: .public) claim: unreadable; left alone")
                return false
            }
        }
        let found = claims.find(id)
        guard found == .none else { return allows(found) }
        if settings.place == .mac, choice.reader == .apple || choice.reader?.isOnline == true {
            let seen = firstSeen[id] ?? now()
            firstSeen[id] = seen
            if now().timeIntervalSince(seen) < Self.claimGrace {
                filesWaiting = true
                log.notice("\(id.short, privacy: .public) claim: grace")
                return false
            }
        }
        firstSeen[id] = nil
        if try claims.create(ReadClaim(installID: me, device: settings.place, claimedAt: now()), for: id) { return true }
        return allows(claims.find(id))
    }

    /// On the iPhone: gives a letter up to the Mac by marking its own claim released (Apple's AI refused it, or the gate
    /// needs a reader this iPhone lacks). Nothing to do elsewhere, or when the winning claim isn't its own.
    private func leaveForMac(_ id: DocumentID) {
        guard let phoneID else { return }
        let claims = ReadClaimStore(folder: folder)
        guard case .claim(let claim) = claims.find(id), claim.installID == phoneID else { return }
        do {
            try claims.release(claim, for: id)
            log.notice("\(id.short, privacy: .public) claim: released for the Mac")
        } catch {
            log.error("\(id.short, privacy: .public) claim not released: \(Self.kind(error), privacy: .public)")
        }
    }

    /// The iPhone starts a read on its own claim only while the claim stays fresh until the read ends (two answers at
    /// most), so the Mac never takes it over a stale claim mid-read.
    private func phoneMayResume(_ claim: ReadClaim) -> Bool {
        claim.isFresh(now: now().addingTimeInterval(settings.answerTimeout * Double(Self.maxAttempts)))
    }

    /// On the iPhone, the new letters in Inbox it may read, in order: its own fresh claims, then unclaimed ones while no
    /// Mac reader is on. A letter with details (or their iCloud placeholder), a photo or another file type is the Mac's.
    private func phoneLetters(_ files: [URL], me: String) -> [URL] {
        let claims = ReadClaimStore(folder: folder)
        let named = ReaderHeartbeat.read(in: folder).flatMap { $0.readerID == nil ? nil : $0 }
        let macReads = named.map { ReaderStatus($0, now: now()).isOn && $0.state != .paused && $0.state != .off } ?? false
        var own: [URL] = []
        var unclaimed: [URL] = []
        for url in files where url.pathExtension.lowercased() == Self.pdfExtension {
            guard let id = try? idCache.id(for: url), known[id] == nil, !exists(folder.detailsURL(for: id)),
                  !exists(CloudPlaceholder.placeholderURL(for: folder.detailsURL(for: id)))
            else { continue }
            switch claims.find(id) {
            case .claim(let claim) where claim.installID == me && phoneMayResume(claim):
                own.append(url)
            case .none where !macReads && !exists(folder.claimURL(for: id)):
                unclaimed.append(url)
            default:
                continue
            }
        }
        return own + unclaimed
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
            return !known.values.contains { $0.originalImage?.sha256 == hash && exists(recordedURL($0)) }
        }
        return true
    }

    /// Where the details say the file is.
    private var recordedURL: @Sendable (DocumentDetails) -> URL {
        { [root = folder.root] details in
            root
                .appending(path: details.folder, directoryHint: .isDirectory)
                .appending(path: details.fileName, directoryHint: .notDirectory)
        }
    }

    private func isDuplicate(_ details: DocumentDetails, of url: URL) -> Bool {
        let recorded = recordedURL(details)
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
            .map { NeedsLookItem(url: recordedURL($0), cause: .details($0.needsLookReason ?? .unreadable)) }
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
        case let error as OnlineReaderError: return "\(error)"
        case let error as AppleReaderError: return "\(error)"
        case is OnlineNotAllowed: return "onlineNotAllowed"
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

/// What a sort run did: the letters read again, the ones not (kept for a local reader this device lacks, waiting for
/// iCloud, no answer, stopped or out of time), and why it ended.
public struct SortRunOutcome: Equatable, Sendable {
    public enum End: Equatable, Sendable {
        case done, stopped, timeLimit
        case blocked(SorterActivity)
    }

    public var read: [DocumentID] = []
    public var notRead: [DocumentID] = []
    public var end = End.done
}

/// Apple's AI refused a letter on the iPhone: it is left for the Mac, with no attempt counted.
struct RefusedOnPhone: Error {}

/// What the doors decided before the model, for the log: a folder, file as-is, or nothing.
enum FirstStep: String {
    case door, asIs, none

    init(_ path: DoorWalk.Path) {
        if path.asIs != nil {
            self = .asIs
        } else {
            self = path.folder == nil ? .none : .door
        }
    }
}

extension DocumentDetails {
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
        readByRule = result.readByRule
        labels = result.labels.isEmpty ? nil : result.labels
        payment = result.payment
        accountNumber = result.accountNumber
        paymentDetails = result.paymentDetails
        appointment = result.appointment
        objectBy = result.objectBy
        summary = result.summary
    }
}
