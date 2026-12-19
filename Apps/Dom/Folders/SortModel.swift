import DomCore
import DomSorting
import Foundation
import Observation

/// "Sort this folder": who reads, the confirm words, the run (on this device, else a Mac seen lately through Read
/// again), the list, Apply and Undo. Nothing moves before Apply; a letter's text goes only through the Sorter's gate.
@MainActor
@Observable
final class SortModel {
    enum Reader: Equatable {
        /// This device reads with this model.
        case here(model: String)
        /// A Mac reader seen in the last 30 minutes reads them through Read again.
        case mac
        /// Nobody can read now: why, in one line.
        case off(String)
    }

    enum Phase: Equatable {
        case confirm
        case reading(current: Int, total: Int)
        case list(SortList)
        case applying
        /// Applied or nothing to do: the sheet closes.
        case done
    }

    static let macPoll: Duration = .seconds(5)

    unowned let app: AppModel
    /// The folder path, such as `Car`.
    private(set) var path = ""
    private(set) var phase = Phase.confirm
    /// This run asked a Mac reader.
    private(set) var readsOnMac = false
    /// Rows the owner unticked.
    var unticked: Set<DocumentID> = []
    @ObservationIgnored private var sorter: Sorter?
    @ObservationIgnored private var progress: Task<Void, Never>?
    @ObservationIgnored private var macRun: Task<Void, Never>?
    @ObservationIgnored private var macAsked: (ids: [DocumentID], at: Date)?
    #if os(iOS)
    @ObservationIgnored private var time: BackgroundTime?
    #endif

    init(app: AppModel) {
        self.app = app
    }

    /// A new sort of this folder, when the sheet opens; the last one is stopped first.
    func open(_ path: String) {
        cancel()
        self.path = path
        phase = .confirm
        readsOnMac = false
        unticked = []
        sorter = nil
        progress = nil
        macRun = nil
        toRead = FolderSort.toRead(letters, now: .now)
    }

    var name: String { FolderPath(path: path)?.name ?? path }

    private var items: [LibraryItem] { app.library?.items(under: path) ?? [] }
    private var letters: [DocumentDetails] { FolderSort.letters(items) }
    /// Fixed when the sheet opens, so the count on the button is the one read.
    @ObservationIgnored private var toRead: [DocumentID] = []

    var reader: Reader {
        guard let choice = app.readingChoice.choice else { return .off("Choose how Dom reads in Settings › Reading first.") }
        #if os(iOS)
        if let model = app.phoneReader.sortModel { return .here(model: model) }
        let me: String? = app.phoneReader.installID
        #else
        if let model = app.reading.readingModel { return .here(model: model) }
        let me: String? = app.reading.identity.id
        #endif
        if FolderSort.macReads(app.heartbeat, except: me, now: .now) { return .mac }
        #if os(iOS)
        if let online = choice.reader, online.isOnline {
            return .off("Add your \(online.name) key on this iPhone, or open Dom on your Mac, to sort here.")
        }
        return .off("Open Dom on your Mac to sort here.")
        #else
        return .off("Choose how Dom reads in Settings › Reading to sort here.")
        #endif
    }

    var canStart: Bool {
        if case .off = reader { false } else { true }
    }

    /// "on this iPhone", "on this Mac", or "on your Mac" once a Mac reads them.
    var placeWords: String {
        #if os(iOS)
        readsOnMac ? "on your Mac" : "on this iPhone"
        #else
        readsOnMac ? "on your Mac" : "on this Mac"
        #endif
    }

    /// "Dom reads 24 letters again and suggests a name and a place for each. 20 go to Mistral; 4 stay on your devices.
    /// Nothing moves until you tap Apply."
    var confirmMessage: String {
        let count = toRead.count
        let end = "Nothing moves until you tap Apply."
        guard count > 0 else { return "Every letter here was read again in the last day. Dom suggests a name and a place for each. \(end)" }
        let head = count == 1
            ? "Dom reads 1 letter again and suggests a name and a place for it."
            : "Dom reads \(count) letters again and suggests a name and a place for each."
        return "\(head) \(whoReads(count)) \(end)"
    }

    /// Whose AI gets the text: the online split, or the local AI that reads them.
    private func whoReads(_ count: Int) -> String {
        let online: ReaderKind? = switch reader {
        case .here(let model): ReaderKind(model: model).isOnline ? ReaderKind(model: model) : nil
        case .mac: app.readingChoice.choice?.reader.flatMap { $0.isOnline ? $0 : nil }
        case .off: nil
        }
        guard let online, let choice = app.readingChoice.choice else {
            if case .here(let model) = reader {
                return "\(ReaderKind(model: model).name) reads \(count == 1 ? "it" : "them") \(placeWords)."
            }
            return count == 1 ? "Your Mac reads it." : "Your Mac reads them."
        }
        let ids = Set(toRead)
        let index = app.searchIndex
        let split = FolderSort.split(
            letters.filter { ids.contains($0.id) }, text: { index.text(for: $0) }, excluded: choice.excludedFolders,
            mePapers: choice.mePapersExcluded
        )
        switch (split.online, split.local) {
        case (_, 0): return count == 1 ? "Its text goes to \(online.name)." : "Their text goes to \(online.name)."
        case (0, _): return count == 1 ? "It stays on your devices." : "They stay on your devices."
        case let (sent, kept):
            let go = sent == 1 ? "1 goes" : "\(sent) go"
            let stay = kept == 1 ? "1 stays" : "\(kept) stay"
            return "\(go) to \(online.name); \(stay) on your devices."
        }
    }

    /// "Read 24 Letters", or "Show Suggestions" when every letter was read again lately.
    var startTitle: String {
        switch toRead.count {
        case 0: "Show Suggestions"
        case 1: "Read 1 Letter"
        case let count: "Read \(count) Letters"
        }
    }

    // MARK: The run

    func start() {
        guard phase == .confirm else { return }
        let ids = toRead
        guard !ids.isEmpty else {
            Task { await showList(notRead: []) }
            return
        }
        switch reader {
        case .here: readHere(ids)
        case .mac: askMac(ids)
        case .off: return
        }
    }

    /// Reads them in this process; the Sorter ends on its own after the time limits.
    private func readHere(_ ids: [DocumentID]) {
        #if os(iOS)
        let sorter = app.phoneReader.sortSorter(ids: ids)
        #else
        let sorter = app.reading.sortSorter(ids: ids)
        #endif
        guard let sorter else { return }
        self.sorter = sorter
        phase = .reading(current: 0, total: ids.count)
        keepRunning(true)
        let updates = sorter.statusUpdates
        progress = Task { [weak self] in
            for await status in updates {
                guard let self, case .reading(let current, let total) = status.activity, case .reading = phase else { continue }
                phase = .reading(current: current, total: total)
            }
        }
        Task {
            let outcome = await sorter.sortRun()
            guard self.sorter === sorter else { return }
            progress?.cancel()
            await showList(notRead: Set(outcome.notRead))
        }
    }

    /// Asks the Mac reader with Read again requests, then waits for their answers within the same limits.
    private func askMac(_ ids: [DocumentID]) {
        guard let folder = app.folder else { return }
        let asked = Date.now
        let requested: [DocumentID]
        do {
            requested = try DetailsEditor(folder: folder).requestReadAgain(for: ids, now: asked)
        } catch {
            app.notice = Notice(title: "Couldn't ask your Mac", message: "Check that iCloud Drive is on, then try again.")
            return
        }
        macAsked = (requested, asked)
        readsOnMac = true
        let skipped = Set(ids).subtracting(requested)
        phase = .reading(current: 0, total: requested.count)
        keepRunning(true)
        macRun = Task { await waitForMac(requested, asked: asked, skipped: skipped) }
    }

    private func waitForMac(_ ids: [DocumentID], asked: Date, skipped: Set<DocumentID>) async {
        let started = Date.now
        var lastProgress = started
        var read: Set<DocumentID> = []
        var failed: Set<DocumentID> = []
        while read.count + failed.count < ids.count, !SortLimits.isOver(started: started, lastProgress: lastProgress, now: .now) {
            try? await Task.sleep(for: Self.macPoll)
            guard !Task.isCancelled else { return }
            await app.refresh()
            for id in ids where !read.contains(id) && !failed.contains(id) {
                guard let details = app.library?.item(for: id)?.details, details.readAgain != asked else { continue }
                if details.readAgain == nil, details.readAgainFailed == nil {
                    read.insert(id)
                    lastProgress = .now
                } else {
                    failed.insert(id)
                }
            }
            phase = .reading(current: read.count + failed.count, total: ids.count)
        }
        let open = ids.filter { !read.contains($0) && !failed.contains($0) }
        withdraw(open, asked: asked)
        macAsked = nil
        await showList(notRead: skipped.union(failed).union(open))
    }

    private func withdraw(_ ids: [DocumentID], asked: Date) {
        guard !ids.isEmpty, let folder = app.folder else { return }
        try? DetailsEditor(folder: folder).withdrawReadAgain(for: ids, asked: asked)
    }

    private func showList(notRead: Set<DocumentID>) async {
        keepRunning(false)
        await app.refresh()
        unticked = []
        phase = .list(FolderSort.list(items, folderPaths: app.library?.folderPaths ?? [], notRead: notRead))
    }

    /// Leaving the sheet: a read here stops after the letter being read; requests the Mac hasn't answered are taken back.
    func cancel() {
        keepRunning(false)
        if let sorter { Task { await sorter.stopSortRun() } }
        progress?.cancel()
        macRun?.cancel()
        if let macAsked {
            withdraw(macAsked.ids, asked: macAsked.at)
            self.macAsked = nil
        }
    }

    /// While reading on the iPhone, a little background time so a letter being read finishes when the app goes away.
    private func keepRunning(_ on: Bool) {
        #if os(iOS)
        if on, time == nil {
            time = BackgroundTime(name: "Sort a folder")
        } else if !on {
            time?.end()
            time = nil
        }
        #endif
    }

    // MARK: Apply

    func apply() async {
        guard case .list(let list) = phase, let folder = app.folder else { return }
        let ticked = list.proposals.filter { !unticked.contains($0.id) }
        guard !ticked.isEmpty else { return }
        let items = items
        phase = .applying
        let result = await Task.detached { Filer(folder: folder).apply(ticked, items: items) }.value
        await app.refresh()
        if result.filings.isEmpty {
            app.notice = Notice(title: "Nothing was moved", message: result.message)
        } else {
            app.filedCount += 1
            app.filing.offerUndo(UndoOffer(filings: result.filings, message: result.message))
        }
        phase = .done
    }
}
