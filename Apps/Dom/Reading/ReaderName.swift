import DomCore
import DomSorting

extension ReaderKind {
    /// The plain name of the AI a model id belongs to: "Gemma 4", "Apple's AI", "Mistral", "Claude", or the Ollama model.
    static func name(of model: String) -> String {
        switch ReaderKind(model: model) {
        case .builtIn: [BuiltInModel.gemma4, .qwen3].first { $0.id == model }?.displayName ?? model
        case .ollama: model
        case let kind: kind.name
        }
    }

    /// "Dom's own AI", "Apple's AI", "Ollama", "Mistral", "Claude".
    var name: String {
        switch self {
        case .builtIn: "Dom's own AI"
        case .apple: "Apple's AI"
        case .ollama: "Ollama"
        case .mistral: "Mistral"
        case .claude: "Claude"
        }
    }
}
