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

/// Which model reads (owner, 2026-12-01): Ollama when it runs a local model, else the built-in model once downloaded.
/// The owner may pick the other while it can read. A model the Mac already has is never downloaded again: Get model
/// is offered only while neither can read.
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

    /// The owner's pick when it can read now, else the first that can; `nil` when none can and the setup shows.
    public static func choose(preferred: ReadingSource?, available: [ReadingSource]) -> ReadingSource? {
        if let preferred, available.contains(preferred) { return preferred }
        return available.first
    }

    /// Get model is offered only when nothing on this Mac can read: no Ollama model, none downloaded.
    public static func offersDownload(available: [ReadingSource]) -> Bool {
        available.isEmpty
    }

    /// The model the reader is set to. With nothing to read with, the Ollama choice stays, so the reader says what it
    /// waits for.
    public static func model(
        for source: ReadingSource?, ollamaModel: String?, chosen: String?, builtIn: BuiltInModel = .qwen3
    ) -> String? {
        switch source {
        case .ollama: ollamaModel
        case .builtIn: builtIn.id
        case nil: chosen
        }
    }
}

/// The model call for Dom on the Mac: the model Dom runs itself by its id, every other name to Ollama on this Mac.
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
    let ollama: DocumentReading

    public init(locals: [Local], ollama: DocumentReading) {
        self.locals = locals
        self.ollama = ollama
    }

    /// The local models that are ready, plus Ollama's when it answers. Throws only when none is there.
    public func installedModels() async throws -> [String] {
        let ready = locals.filter { $0.ready() }.map(\.id)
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
        reader(for: model).budget(for: model)
    }

    private func reader(for model: String) -> DocumentReading {
        locals.first { $0.id == model }?.reader ?? ollama
    }
}
