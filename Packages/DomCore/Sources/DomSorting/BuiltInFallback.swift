import DomCore
import Foundation
import Synchronization

/// Gemma 4 with Qwen3 4B behind it, until Gemma has given one valid answer on this Mac. When Gemma fails to load or
/// answer, that letter is read with Qwen3 and Gemma counts as failed: Qwen3 reads until Dom opens again (`retry`
/// after a fresh download). With Qwen3 gone, Gemma reads alone.
public final class BuiltInFallback: DocumentReading {
    private struct State {
        var failed = false
        var proven = false
    }

    private let own: DocumentReading
    private let qwen3: DocumentReading
    private let qwen3Complete: @Sendable () -> Bool
    private let state = Mutex(State())
    private let failure: AsyncStream<Void>.Continuation
    /// One element when Gemma fails and Qwen3 takes over.
    public let failures: AsyncStream<Void>

    public init(own: DocumentReading, qwen3: DocumentReading, qwen3Complete: @escaping @Sendable () -> Bool) {
        self.own = own
        self.qwen3 = qwen3
        self.qwen3Complete = qwen3Complete
        (failures, failure) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(1))
    }

    public var failed: Bool { state.withLock { $0.failed } }

    /// Gemma gets another chance, e.g. after its files were fetched again.
    public func retry() {
        state.withLock { $0.failed = false }
    }

    public func installedModels() async throws -> [String] {
        try await own.installedModels()
    }

    public func budget(for model: String) -> ReadingBudget {
        own.budget(for: model)
    }

    public func answer(model: String, messages: [ChatMessage], format: JSONValue, timeout: TimeInterval) async throws -> String {
        let (failed, proven) = state.withLock { ($0.failed, $0.proven) }
        let canFallBack = !proven && qwen3Complete()
        if canFallBack, failed {
            return try await qwen3.answer(model: BuiltInModel.qwen3.id, messages: messages, format: format, timeout: timeout)
        }
        guard canFallBack else { return try await own.answer(model: model, messages: messages, format: format, timeout: timeout) }
        do {
            let answer = try await own.answer(model: model, messages: messages, format: format, timeout: timeout)
            if BuiltInModel.isValidAnswer(answer) {
                state.withLock { $0.proven = true }
                return answer
            }
        } catch let error as CancellationError {
            throw error
        } catch {}
        try Task.checkCancellation()
        state.withLock { $0.failed = true }
        failure.yield()
        return try await qwen3.answer(model: BuiltInModel.qwen3.id, messages: messages, format: format, timeout: timeout)
    }
}
