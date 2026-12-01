import AppKit
import DomCore

/// Calls `onChange` when Inbox changes (debounced), every 60 s, after the Mac wakes, and when Dom on this Mac
/// asks for a read again.
@MainActor
final class InboxWatcher {
    private static let rescanInterval: TimeInterval = 60
    private static let debounce: TimeInterval = 1

    private let onChange: @MainActor () -> Void
    private var folder: URL?
    private var source: DispatchSourceFileSystemObject?
    private var timer: Timer?
    private var wakeObserver: NSObjectProtocol?
    private var sortSoonObserver: NSObjectProtocol?
    private var pending: DispatchWorkItem?

    init(onChange: @escaping @MainActor () -> Void) {
        self.onChange = onChange
        timer = Timer.scheduledTimer(withTimeInterval: Self.rescanInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        sortSoonObserver = DistributedNotificationCenter.default().addObserver(
            forName: ReaderHeartbeat.sortSoon, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    /// Watches this folder from now on, replacing the one before.
    func watch(_ folder: URL) {
        self.folder = folder
        startSource()
    }

    /// Inbox may not exist yet (the sorter makes it) or may have been replaced: watch it again.
    func watchAgainIfNeeded() {
        if source == nil { startSource() }
    }

    private func tick() {
        watchAgainIfNeeded()
        onChange()
    }

    private func startSource() {
        source?.cancel()
        source = nil
        guard let folder else { return }
        let descriptor = open(folder.path(percentEncoded: false), O_EVTONLY)
        guard descriptor >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: descriptor, eventMask: [.write, .delete, .rename], queue: .main
        )
        source.setEventHandler { [weak self, weak source] in
            MainActor.assumeIsolated {
                guard let self, let source else { return }
                if !source.data.isDisjoint(with: [.delete, .rename]) {
                    source.cancel()
                    self.source = nil
                }
                self.scheduleChange()
            }
        }
        source.setCancelHandler { close(descriptor) }
        source.resume()
        self.source = source
    }

    private func scheduleChange() {
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.tick() }
        }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.debounce, execute: work)
    }
}
