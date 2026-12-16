import Foundation
import FoundationModels

/// Whether Apple's AI can read on this device, in the words Settings gives for each case.
enum AppleAvailability: Equatable, Sendable {
    case ready
    case turnOnAppleIntelligence
    case notOnThisDevice
    case gettingReady

    static var current: AppleAvailability {
        switch SystemLanguageModel.default.availability {
        case .available: .ready
        case .unavailable(.appleIntelligenceNotEnabled): .turnOnAppleIntelligence
        case .unavailable(.deviceNotEligible): .notOnThisDevice
        case .unavailable(.modelNotReady): .gettingReady
        case .unavailable: .gettingReady
        }
    }
}

#if canImport(DomSorting)
import DomCore
import DomSorting

enum AppleReaderError: Error, Equatable {
    /// It won't answer this letter: its guardrails, a context too long even cut down, a schema or answer it can't keep.
    case refused
    /// It can't answer now: not ready, busy, or limited for a while. Not the letter's fault.
    case notReady
}

/// Reads with Apple's AI on this device (FoundationModels): nothing leaves it. The prompt is kept to the model's small
/// context: `budget(for:)` shrinks the request, and the answer is held to the reading's schema.
struct AppleReader: DocumentReading {
    static let id = "Apple's AI (on device)"
    static let reservedOutputTokens = 800

    func installedModels() async throws -> [String] {
        AppleAvailability.current == .ready ? [Self.id] : []
    }

    func budget(for model: String) -> ReadingBudget {
        .small(
            contextTokens: SystemLanguageModel.default.contextSize, reservedOutputTokens: Self.reservedOutputTokens,
            measure: Self.tokens
        )
    }

    /// The model's own count (iOS and macOS 26.4); older systems get an estimate that errs high.
    @Sendable static func tokens(in prompt: String) async -> Int {
        if #available(macOS 26.4, iOS 26.4, *), let count = try? await SystemLanguageModel.default.tokenCount(for: prompt) {
            return count
        }
        return (prompt.count + 2) / 3
    }

    func answer(model: String, messages: [ChatMessage], format: DomCore.JSONValue, timeout: TimeInterval) async throws -> String {
        guard AppleAvailability.current == .ready else { throw AppleReaderError.notReady }
        let schema: GenerationSchema
        do {
            schema = try AppleSchema.generationSchema(from: format)
        } catch {
            throw AppleReaderError.refused
        }
        let instructions = messages.filter { $0.role == "system" }.map(\.content).joined(separator: "\n\n")
        let prompt = messages.filter { $0.role == "user" }.map(\.content).joined(separator: "\n\n")
        let answer = try await withThrowingTaskGroup(of: String.self) { group in
            group.addTask { try await Self.generate(instructions: instructions, prompt: prompt, schema: schema) }
            group.addTask {
                try await Task.sleep(for: .seconds(timeout))
                throw OllamaError.timeout
            }
            defer { group.cancelAll() }
            return try await group.next() ?? ""
        }
        return AppleSchema.withNulls(answer, for: format)
    }

    private static func generate(instructions: String, prompt: String, schema: GenerationSchema) async throws -> String {
        let session = LanguageModelSession(model: .default, instructions: instructions)
        let options = GenerationOptions(samplingMode: .greedy, maximumResponseTokens: reservedOutputTokens)
        do {
            return try await session.respond(to: prompt, schema: schema, options: options).content.jsonString
        } catch {
            throw mapped(error)
        }
    }

    /// What a failed call means for the Sorter: this letter can't be read (`refused`), the model isn't there now
    /// (`notReady`), or a timeout. Anything else goes on as it is.
    static func mapped(_ error: any Error) -> any Error {
        if #available(macOS 27, iOS 27, *) {
            if let error = error as? LanguageModelError {
                switch error {
                case .rateLimited: return AppleReaderError.notReady
                case .timeout: return OllamaError.timeout
                default: return AppleReaderError.refused
                }
            }
            if error is SystemLanguageModel.Error { return AppleReaderError.notReady }
        }
        if let error = error as? LanguageModelSession.GenerationError {
            switch error {
            case .assetsUnavailable, .rateLimited, .concurrentRequests: return AppleReaderError.notReady
            default: return AppleReaderError.refused
            }
        }
        return error
    }
}
#endif
