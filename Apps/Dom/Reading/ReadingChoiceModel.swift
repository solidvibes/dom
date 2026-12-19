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
    /// The last change still being written; the next one waits for it, so quick changes never read the same file.
    @ObservationIgnored private var lastWrite: Task<Void, Never>?

    init() {
        #if DOM_TEST
        if FakeExplainer.isOn {
            claudeKey = .fakeClaude
            mistralKey = .fakeMistral
            Self.prepareFakeKeys(claude: claudeKey, mistral: mistralKey)
        } else {
            claudeKey = .claude
            mistralKey = .mistral
        }
        #else
        claudeKey = .claude
        mistralKey = .mistral
        #endif
        keys = currentKeys
    }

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

    /// The household's choice, for every device that uses this Dom folder. Dom's own AI and Ollama are also kept as the
    /// Mac's own reader, so "Your Mac" on the iPhone picks the same one again.
    func choose(_ reader: ReaderKind) {
        update {
            $0.reader = reader
            if reader == .builtIn || reader == .ollama { $0.macReader = reader }
        }
    }

    func chooseOllama(_ model: String?) {
        update {
            $0.reader = .ollama
            $0.macReader = .ollama
            $0.ollamaModel = model
        }
    }

    /// Online AIs may not read letters of this top folder.
    func exclude(_ folder: String) {
        update { if !$0.excludedFolders.contains(folder) { $0.excludedFolders.append(folder) } }
    }

    /// Online AIs may read this top folder again.
    func include(_ folder: String) {
        update { $0.excludedFolders.removeAll { $0 == folder } }
    }

    func excludeMePapers(_ excluded: Bool) {
        update { $0.mePapersExcluded = excluded }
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
        let appleReady = apple == .ready
        update { $0 = $0.removingKey(of: provider, appleReady: appleReady) }
        show(choice)
    }

    #if DOM_TEST
    /// UI tests: a fake Claude key unless `-DomExplainNoKey YES`; a fake Mistral key only with `-DomMistralKey YES`.
    /// Both are device-only items of Dom Test, never a real key.
    private static func prepareFakeKeys(claude: ProviderKey, mistral: ProviderKey) {
        let defaults = UserDefaults.standard
        if defaults.bool(forKey: "DomExplainNoKey") { claude.remove() } else { try? claude.save(FakeExplainer.key) }
        if defaults.bool(forKey: "DomMistralKey") { try? mistral.save(FakeExplainer.mistralKey) } else { mistral.remove() }
    }
    #endif

    private var currentKeys: [ReaderKind: ProviderKey.State] {
        [.claude: claudeKey.state, .mistral: mistralKey.state]
    }

    /// Changes the file as it is now, off the main actor, so another device's newer fields (its exclusions) are never
    /// replaced by what this device read earlier. A file still coming from iCloud, broken or newer is left as it is.
    private func update(_ change: @escaping @Sendable (inout ReadingChoice) -> Void) {
        guard let folder else { return }
        let previous = lastWrite
        lastWrite = Task {
            await previous?.value
            let written = await Task.detached { () -> ReadingChoice? in
                let store = ReadingChoiceStore(folder: folder)
                let current = store.read() ?? ReadingChoice()
                var next = current
                change(&next)
                guard next != current, (try? store.write(next)) != nil else { return nil }
                return next
            }.value
            guard let written, folder == self.folder else { return }
            show(written)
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
