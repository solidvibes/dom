import DomCore
import DomSorting

extension ReaderKind {
    /// The plain name of the AI a model id belongs to: "Gemma 4", "Apple's AI", "Mistral", "Claude", or the Ollama model.
    static func name(of model: String) -> String {
        switch ReaderKind(model: model) {
        case .builtIn: [BuiltInModel.gemma4, .qwen3].first { $0.id == model }?.displayName ?? model
        case .apple: "Apple's AI"
        case .mistral: "Mistral"
        case .claude: "Claude"
        case .ollama: model
        }
    }
}
