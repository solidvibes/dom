import DomCore
import Foundation
import Observation

/// The household's choice of AI (`.dom/reading.json`), with this device's keys and Apple's AI. Keys stay in the
/// Keychain (`ProviderKey`); only whether one is saved is kept here.
@MainActor
@Observable
final class ReadingChoiceModel {
    /// `nil`: no `reading.json` yet, or one this build can't read now (still in iCloud, broken, newer).
    private(set) var choice: ReadingChoice?
    private(set) var apple: AppleAvailability = .current
    private(set) var keys: [ReaderKind: ProviderKey.State] = [:]
    /// Called after the choice, a key or Apple's AI changed.
    @ObservationIgnored var changed: (@MainActor () -> Void)?
    @ObservationIgnored let claudeKey: ProviderKey
    @ObservationIgnored let mistralKey: ProviderKey
    @ObservationIgnored private var folder: DomFolder?

    init() {
        #if DOM_TEST
        claudeKey = FakeExplainer.isOn ? .fakeClaude : .claude
        #else
        claudeKey = .claude
        #endif
        mistralKey = .mistral
        keys = currentKeys
    }

    /// Top folders online AIs may not read.
    var excludedFolders: [String] { choice?.excludedFolders ?? ReadingChoice.defaultExcludedFolders }
    var mePapersExcluded: Bool { choice?.mePapersExcluded ?? true }

    func keyState(_ provider: ReaderKind) -> ProviderKey.State { keys[provider] ?? .none }

    func key(for provider: ReaderKind) -> ProviderKey? {
        switch provider {
        case .claude: claudeKey
        case .mistral: mistralKey
        case .builtIn, .apple, .ollama: nil
        }
    }

    /// The Dom folder picked in Dom; called at launch and after each pick.
    func use(_ folder: DomFolder?) {
        guard folder != self.folder else { return }
        self.folder = folder
        choice = nil
        Task { await refresh() }
    }

    /// Reads `reading.json` again, and this device's keys and Apple's AI.
    func refresh() async {
        let folder = folder
        let read = await Task.detached { folder.flatMap { ReadingChoiceStore(folder: $0).read() } }.value
        guard folder == self.folder else { return }
        show(read)
    }

    /// The household's choice, for every device that uses this Dom folder.
    func choose(_ reader: ReaderKind) {
        var next = choice ?? ReadingChoice()
        next.reader = reader
        write(next)
    }

    func chooseOllama(_ model: String?) {
        var next = choice ?? ReadingChoice()
        next.reader = .ollama
        next.ollamaModel = model
        write(next)
    }

    /// Writes the first `reading.json`, only when none is there, so another device's file is never replaced.
    func createFirst(_ first: ReadingChoice) {
        guard let folder else { return }
        Task {
            let written = await Task.detached { (try? ReadingChoiceStore(folder: folder).create(first)) ?? false }.value
            if written { await refresh() }
        }
    }

    func addKey(_ typed: String, for provider: ReaderKind) -> ProviderKey.Problem? {
        guard let key = key(for: provider) else { return .notAKey }
        do {
            try key.save(typed)
        } catch {
            return error
        }
        show(choice)
        return nil
    }

    /// While that AI is the choice, Apple's AI reads when it can on this device, else Dom's own AI.
    func removeKey(for provider: ReaderKind) {
        key(for: provider)?.remove()
        if let choice, choice.reader == provider {
            write(choice.removingKey(of: provider, appleReady: apple == .ready))
        }
        show(choice)
    }

    private var currentKeys: [ReaderKind: ProviderKey.State] {
        [.claude: claudeKey.state, .mistral: mistralKey.state]
    }

    /// Writes off the main actor; a file still coming from iCloud, broken or newer is left as it is.
    private func write(_ next: ReadingChoice) {
        guard let folder else { return }
        Task {
            let written = await Task.detached { (try? ReadingChoiceStore(folder: folder).write(next)) != nil }.value
            guard written, folder == self.folder else { return }
            show(next)
        }
    }

    private func show(_ read: ReadingChoice?) {
        let apple = AppleAvailability.current
        let keys = currentKeys
        guard read != choice || apple != self.apple || keys != self.keys else { return }
        choice = read
        self.apple = apple
        self.keys = keys
        changed?()
    }
}
