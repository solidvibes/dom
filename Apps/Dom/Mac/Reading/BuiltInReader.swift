#if os(macOS)
import DomCore
import DomSorting
import Foundation
import MLXGuidedGeneration
import MLXLLM
import MLXLMCommon
import Tokenizers

/// Runs the built-in model inside Dom with MLX, from its files in the app's own container. Nothing goes over the network:
/// the answer is kept to the reader's JSON schema, as Ollama's `format` does. The model stays loaded for 10 minutes
/// after its last answer, like Ollama's keep-alive, so a menu bar app doesn't hold gigabytes all day.
actor BuiltInReader: DocumentReading {
    static let keepLoaded = Duration.seconds(10 * 60)
    static let maxAnswerTokens = 2048

    private let files: ModelFiles
    private var container: ModelContainer?
    private var loading: Task<ModelContainer, Error>?
    private var unloadTask: Task<Void, Never>?
    private let validAnswer: AsyncStream<Void>.Continuation
    /// One element per valid answer, so the reader model knows this model works here.
    nonisolated let validAnswers: AsyncStream<Void>

    init(files: ModelFiles) {
        self.files = files
        (validAnswers, validAnswer) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(1))
    }

    func installedModels() async throws -> [String] {
        files.isComplete ? [files.model.id] : []
    }

    func answer(model: String, messages: [ChatMessage], format: DomCore.JSONValue, timeout: TimeInterval) async throws -> String {
        let deadline = Date.now.addingTimeInterval(timeout)
        let container = try await loaded()
        let schema = String(decoding: try JSONEncoder().encode(format), as: UTF8.self)
        let chat: [Chat.Message] = messages.map { message in
            switch message.role {
            case "system": .system(message.content)
            case "assistant": .assistant(message.content)
            default: .user(message.content)
            }
        }
        let answer = try await container.perform { context in
            let tokenizer = context.tokenizer
            let vocab = TokenizerVocabExtractor.extractForGrammar(from: tokenizer)
            let grammarTokenizer = try GrammarTokenizer(
                vocab: vocab.vocab, vocabType: vocab.vocabType, eosTokenId: Int32(tokenizer.eosTokenId ?? 0)
            )
            let constraint = try GrammarConstraint(
                tokenizer: grammarTokenizer, jsonSchema: schema, fastForward: true, hostTokenizer: tokenizer
            )
            let input = try await context.processor.prepare(input: UserInput(chat: chat))
            var output = ""
            var stopped = false
            try GuidedGenerationLoop.run(
                input: input, context: context, constraint: constraint, maxTokens: Self.maxAnswerTokens,
                vocabSize: grammarTokenizer.vocabSize
            ) { delta in
                output += delta
                stopped = Task.isCancelled || Date.now > deadline
                return !stopped
            }
            return stopped ? nil : output
        }
        keepLoadedForAWhile()
        try Task.checkCancellation()
        guard let answer else { throw OllamaError.timeout }
        if BuiltInModel.isValidAnswer(answer) { validAnswer.yield() }
        return answer
    }

    /// Lets go of the model, e.g. before its files are removed.
    func unload() {
        unloadTask?.cancel()
        container = nil
    }

    /// One load at a time: Sort this folder's Sorter asks beside the one for new letters, and two copies of the model
    /// wouldn't fit in memory.
    private func loaded() async throws -> ModelContainer {
        unloadTask?.cancel()
        if let container { return container }
        if let loading { return try await loading.value }
        let folder = files.folder
        let task = Task { try await LLMModelFactory.shared.loadContainer(from: folder, using: LocalTokenizerLoader()) }
        loading = task
        defer { loading = nil }
        let container = try await task.value
        self.container = container
        return container
    }

    private func keepLoadedForAWhile() {
        unloadTask?.cancel()
        unloadTask = Task {
            try? await Task.sleep(for: Self.keepLoaded)
            guard !Task.isCancelled else { return }
            container = nil
        }
    }
}

/// Loads the tokenizer from the model's folder with swift-transformers; reads only local files.
private struct LocalTokenizerLoader: MLXLMCommon.TokenizerLoader {
    func load(from directory: URL) async throws -> any MLXLMCommon.Tokenizer {
        TokenizerBridge(try await AutoTokenizer.from(modelFolder: directory))
    }
}

private struct TokenizerBridge: MLXLMCommon.Tokenizer {
    let upstream: any Tokenizers.Tokenizer

    init(_ upstream: any Tokenizers.Tokenizer) {
        self.upstream = upstream
    }

    func encode(text: String, addSpecialTokens: Bool) -> [Int] {
        upstream.encode(text: text, addSpecialTokens: addSpecialTokens)
    }

    func decode(tokenIds: [Int], skipSpecialTokens: Bool) -> String {
        upstream.decode(tokens: tokenIds, skipSpecialTokens: skipSpecialTokens)
    }

    func convertTokenToId(_ token: String) -> Int? { upstream.convertTokenToId(token) }
    func convertIdToToken(_ id: Int) -> String? { upstream.convertIdToToken(id) }

    var bosToken: String? { upstream.bosToken }
    var eosToken: String? { upstream.eosToken }
    var unknownToken: String? { upstream.unknownToken }

    func applyChatTemplate(
        messages: [[String: any Sendable]], tools: [[String: any Sendable]]?, additionalContext: [String: any Sendable]?
    ) throws -> [Int] {
        do {
            return try upstream.applyChatTemplate(messages: messages, tools: tools, additionalContext: additionalContext)
        } catch Tokenizers.TokenizerError.missingChatTemplate {
            throw MLXLMCommon.TokenizerError.missingChatTemplate
        }
    }
}
#endif
