import DomCore
import Foundation

/// What can read letters on this Mac. Never a cloud model.
public enum ReadingSource: String, CaseIterable, Sendable {
    /// Ollama on 127.0.0.1 with a model that runs here.
    case ollama
    /// The model Dom downloads and runs itself with MLX.
    case builtIn
}

/// What reading on this Mac needs next. Ollama is looked for by asking 127.0.0.1 first; only when nothing answers is
/// the Ollama app looked for.
public enum OllamaGuideState: Equatable, Sendable {
    case checking
    /// Nothing answers and the Ollama app isn't on this Mac.
    case notInstalled
    /// Nothing answers, but the Ollama app is here.
    case notRunning
    /// Ollama runs and has models, but none is chosen (or the chosen one isn't installed here).
    case chooseModel
    /// Ollama runs with no model installed.
    case getModel
    case ready(model: String)
}

/// What Ollama and the built-in model can do on this Mac. A model the Mac already has is never downloaded again: Get
/// model is offered only while neither can read. Which AI reads is the household's choice (`ReadingPlan`).
public enum ReadingEngine {
    /// What reading with Ollama needs next, for the guide in first run and Settings › Reading.
    public static func guide(checked: Bool, reachable: Bool, appInstalled: Bool, inUse: String?, installedCount: Int) -> OllamaGuideState {
        guard checked else { return .checking }
        guard reachable else { return appInstalled ? .notRunning : .notInstalled }
        if let inUse { return .ready(model: inUse) }
        return installedCount == 0 ? .getModel : .chooseModel
    }

    /// The Ollama model to read with: the chosen one when installed, else the suggested one (Gemma) when installed,
    /// else the first local one; `nil` when Ollama doesn't answer (`installed` is `nil`) or has no local model.
    public static func ollamaModel(installed: [String]?, chosen: String?) -> String? {
        guard let local = installed?.filter({ !LocalModel.isCloud($0) }) else { return nil }
        if let chosen, !LocalModel.isCloud(chosen), let name = LocalModel.installedName(of: chosen, in: local) { return name }
        return LocalModel.installedName(of: LocalModel.recommended.name, in: local) ?? local.first
    }

    /// What can read now, in the order Dom prefers them.
    public static func available(ollamaModel: String?, builtInReady: Bool) -> [ReadingSource] {
        [ollamaModel != nil ? .ollama : nil, builtInReady ? .builtIn : nil].compactMap { $0 }
    }

    /// Get model is offered only when nothing on this Mac can read: no Ollama model, none downloaded.
    public static func offersDownload(available: [ReadingSource]) -> Bool {
        available.isEmpty
    }
}

/// An online model id asked of a local-only router: nothing is sent.
public struct OnlineNotAllowed: Error, Equatable, Sendable {}

/// The model call, routed by Dom's own model ids: the models Dom runs itself, Apple's AI, Mistral, Claude, every
/// other name to Ollama on this Mac. A `localOnly` router has no online readers and throws `OnlineNotAllowed` for an
/// online id, so the steps that get it can never send a letter out.
public struct ModelRouter: DocumentReading {
    public struct Local: Sendable {
        let id: String
        let ready: @Sendable () -> Bool
        let reader: DocumentReading

        public init(id: String, ready: @escaping @Sendable () -> Bool, reader: DocumentReading) {
            self.id = id
            self.ready = ready
            self.reader = reader
        }
    }

    let locals: [Local]
    let apple: DocumentReading?
    let mistral: DocumentReading?
    let claude: DocumentReading?
    let ollama: DocumentReading
    let localOnly: Bool

    /// The full router: only the Sorter's first read and Read again get it, after the gate.
    public init(
        locals: [Local], apple: DocumentReading? = nil, mistral: DocumentReading? = nil, claude: DocumentReading? = nil,
        ollama: DocumentReading
    ) {
        self.locals = locals
        self.apple = apple
        self.mistral = mistral
        self.claude = claude
        self.ollama = ollama
        localOnly = false
    }

    private init(locals: [Local], apple: DocumentReading?, ollama: DocumentReading) {
        self.locals = locals
        self.apple = apple
        mistral = nil
        claude = nil
        self.ollama = ollama
        localOnly = true
    }

    /// For every step that never goes online.
    public static func localOnly(locals: [Local], apple: DocumentReading? = nil, ollama: DocumentReading) -> ModelRouter {
        ModelRouter(locals: locals, apple: apple, ollama: ollama)
    }

    /// The models that can read now, plus Ollama's when it answers. Throws only when none is there.
    public func installedModels() async throws -> [String] {
        var ready = locals.filter { $0.ready() }.map(\.id)
        for reader in [apple, mistral, claude].compactMap({ $0 }) {
            ready += (try? await reader.installedModels()) ?? []
        }
        do {
            return ready + (try await ollama.installedModels())
        } catch {
            guard !ready.isEmpty else { throw error }
            return ready
        }
    }

    public func answer(model: String, messages: [ChatMessage], format: JSONValue, timeout: TimeInterval) async throws -> String {
        try await reader(for: model).answer(model: model, messages: messages, format: format, timeout: timeout)
    }

    public func budget(for model: String) -> ReadingBudget {
        (try? reader(for: model))?.budget(for: model) ?? .full
    }

    private func reader(for model: String) throws -> DocumentReading {
        switch ReaderKind(model: model) {
        case .mistral, .claude:
            guard !localOnly, let online = ReaderKind(model: model) == .mistral ? mistral : claude else { throw OnlineNotAllowed() }
            return online
        case .apple:
            guard let apple else { throw AppleReaderError.notReady }
            return apple
        case .builtIn, .ollama:
            return locals.first { $0.id == model }?.reader ?? ollama
        }
    }
}
