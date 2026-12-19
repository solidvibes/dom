import DomCore
import Foundation

extension ReaderKind {
    /// Dom's name for Apple's AI as a model id; the reader itself lives in the app.
    public static let appleModel = "Apple's AI (on device)"

    /// The reader a model id belongs to: Dom's own names, else an Ollama name (Ollama names have no spaces).
    public init(model: String) {
        switch model {
        case BuiltInModel.gemma4.id, BuiltInModel.qwen3.id: self = .builtIn
        case Self.appleModel: self = .apple
        case MistralReader.id: self = .mistral
        case ClaudeReader.id: self = .claude
        default: self = .ollama
        }
    }

    public var isOnline: Bool { self == .mistral || self == .claude }
}

extension ReadingChoice {
    /// The first `reading.json`, on a Mac from before the choice: what reads there today (the owner's pick while it
    /// can read, else Ollama, then the built-in model), else the owner's pick, else Dom's own AI.
    public static func first(preferred: ReadingSource?, available: [ReadingSource], ollamaModel: String?) -> ReadingChoice {
        let today = preferred.flatMap { available.contains($0) ? $0 : nil } ?? available.first ?? preferred
        return ReadingChoice(reader: today == .ollama ? .ollama : .builtIn, ollamaModel: ollamaModel)
    }
}

/// Who reads a letter now: the household's choice, this device, what is ready here and the gate's verdict decide.
public enum ReadingPlan {
    public struct Ready: Equatable, Sendable {
        /// Dom's own model when its files are complete, Gemma 4 before Qwen3 4B.
        public var builtIn: String?
        public var apple: Bool
        /// The Ollama model that reads: the chosen one when installed, else as `ReadingEngine.ollamaModel` picks.
        public var ollama: String?
        /// Online readers with a key saved on this device (a locked device too: it waits when asked).
        public var keys: Set<ReaderKind>

        public init(builtIn: String? = nil, apple: Bool = false, ollama: String? = nil, keys: Set<ReaderKind> = []) {
            self.builtIn = builtIn
            self.apple = apple
            self.ollama = ollama
            self.keys = keys
        }

        /// From the model ids a full `ModelRouter` lists as ready.
        public init(installed: [String], ollamaChosen: String?) {
            builtIn = [BuiltInModel.gemma4.id, BuiltInModel.qwen3.id].first(where: installed.contains)
            apple = installed.contains(ReaderKind.appleModel)
            ollama = ReadingEngine.ollamaModel(installed: installed.filter { ReaderKind(model: $0) == .ollama }, chosen: ollamaChosen)
            keys = Set(installed.map(ReaderKind.init(model:)).filter(\.isOnline))
        }
    }

    public enum Wait: Equatable, Sendable {
        case noLocalReader, appleUnavailable, download, ollama
    }

    public enum Outcome: Equatable, Sendable {
        case read(model: String)
        /// Another device reads it.
        case leave
        case wait(Wait)
    }

    /// `choice` `nil`: not chosen yet, or a reader this build doesn't know; read locally.
    public static func reader(choice: ReaderKind?, place: ReadPlace, ready: Ready, gate: OnlineGate.Verdict) -> Outcome {
        switch choice {
        case .mistral?, .claude?:
            if gate == .allowed, let choice, ready.keys.contains(choice) {
                return .read(model: choice == .mistral ? MistralReader.id : ClaudeReader.id)
            }
            return local(place, ready)
        case .apple?:
            if ready.apple { return .read(model: ReaderKind.appleModel) }
            return place == .iPhone ? .leave : .wait(.appleUnavailable)
        case .builtIn?:
            guard place == .mac else { return .leave }
            if let builtIn = ready.builtIn { return .read(model: builtIn) }
            return ready.apple ? .read(model: ReaderKind.appleModel) : .wait(.download)
        case .ollama?:
            guard place == .mac else { return .leave }
            return ready.ollama.map { .read(model: $0) } ?? .wait(.ollama)
        case nil:
            return local(place, ready)
        }
    }

    /// The local reader in Dom's order, also the one for the steps that never go online (`SorterSettings.localModel`):
    /// on the Mac Dom's own AI, else Ollama, else Apple's AI; on the iPhone Apple's AI.
    public static func localReader(place: ReadPlace, ready: Ready) -> String? {
        let apple = ready.apple ? ReaderKind.appleModel : nil
        return switch place {
        case .mac: ready.builtIn ?? ready.ollama ?? apple
        case .iPhone: apple
        }
    }

    private static func local(_ place: ReadPlace, _ ready: Ready) -> Outcome {
        if let model = localReader(place: place, ready: ready) { return .read(model: model) }
        return place == .iPhone ? .leave : .wait(.noLocalReader)
    }
}
