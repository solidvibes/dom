import DomCore
import Foundation

/// Asks the model what a letter keeps track of and that kind's fields, and writes the facts. Never renames, moves or
/// tags. Pause, `SorterBlocked` and the log stay with the sorter: each question returns its failed calls, and each
/// write returns what it wrote.
struct FactsReader {
    enum Text {
        case text(String)
        case notHere
        case unreadable
    }

    /// One question's end: the value (`nil`: none this time), or Ollama away; each failed call is kept for the log.
    struct Asked<Value: Sendable>: Sendable {
        var value: Value?
        var ollamaAway = false
        var failedCalls: [any Error] = []
    }

    struct Ended: Sendable {
        /// The details as written; `nil` when nothing changed.
        var written: DocumentDetails?
        var found: Bool
    }

    let folder: DomFolder
    let store: DetailsStore
    let reader: DocumentReading
    let textReader: TextReading
    let timeout: TimeInterval
    let recordedURL: @Sendable (DocumentDetails) -> URL

    /// The text kept in `.dom/text/`, else read from the PDF.
    func text(of details: DocumentDetails) async -> Text {
        if let kept = try? String(contentsOf: folder.textURL(for: details.id), encoding: .utf8), !kept.isEmpty {
            return .text(kept)
        }
        let url = recordedURL(details)
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return .notHere }
        guard let read = try? await textReader.read(pdfAt: url) else { return .unreadable }
        return .text(read.text)
    }

    /// That kind's fields. An answer that doesn't check out is asked once more; `nil` after a second failure or a
    /// timeout.
    func askFacts(_ kind: FactKind, text: String, library: [DocumentDetails], today: Day, model: String) async throws -> Asked<Facts> {
        let request = FactsRequest(kind: kind, library: library, today: today)
        var asked = Asked<Facts>()
        var messages: [ChatMessage] = [.system(request.systemPrompt), .user(request.userMessage(text: text))]
        for _ in 1...Sorter.maxAttempts {
            let answer: String
            do {
                answer = try await reader.answer(model: model, messages: messages, format: request.schema, timeout: timeout)
            } catch OllamaError.unreachable {
                asked.ollamaAway = true
                return asked
            } catch OllamaError.timeout {
                return asked
            } catch {
                asked.failedCalls.append(error)
                continue
            }
            do {
                asked.value = try FactsAnswer.validate(answer, kind: kind, today: request.today)
                return asked
            } catch let error as FactsAnswerError {
                messages += [.assistant(answer), .user(request.retryMessage(problem: error.problem))]
            }
        }
        return asked
    }

    /// What the letter keeps track of; `nil` for none, after a second failure or a timeout.
    func askKind(text: String, today: Day, model: String) async throws -> Asked<FactKind> {
        let request = FactsRequest.kindOnly(today: today)
        var asked = Asked<FactKind>()
        var messages: [ChatMessage] = [.system(request.systemPrompt), .user(request.userMessage(text: text))]
        for _ in 1...Sorter.maxAttempts {
            let answer: String
            do {
                answer = try await reader.answer(model: model, messages: messages, format: request.schema, timeout: timeout)
            } catch OllamaError.unreachable {
                asked.ollamaAway = true
                return asked
            } catch OllamaError.timeout {
                return asked
            } catch {
                asked.failedCalls.append(error)
                continue
            }
            do {
                asked.value = try request.kind(from: answer)
                return asked
            } catch let error as FactsAnswerError {
                messages += [.assistant(answer), .user(request.retryMessage(problem: error.problem))]
            }
        }
        return asked
    }

    /// Clears `factsPending` and writes the facts, read again just before the write; never over the owner's
    /// (`factsEdited`), and a step without facts never removes any. `nil` when the details are gone.
    func endFactsStep(_ id: DocumentID, with facts: Facts?) throws -> Ended? {
        guard var current = try store.read(id) else { return nil }
        let found = Self.found(facts)
        current.factsPending = nil
        if let found, current.factsEdited != true {
            current.facts = found
        }
        try store.write(current)
        return Ended(written: current, found: found != nil)
    }

    /// Clears the request this pass picked up (a newer one stays, for a later pass) and writes the facts, read again
    /// just before the write; never over the owner's, and never removes any. `nil` when the details are gone.
    func endReadFactsAgain(_ id: DocumentID, asked: Date, with facts: Facts?) throws -> Ended? {
        guard var current = try store.read(id) else { return nil }
        let before = current
        let found = Self.found(facts)
        if current.readFactsAgain == asked { current.readFactsAgain = nil }
        if let found, current.factsEdited != true { current.facts = found }
        guard current != before else { return Ended(written: nil, found: found != nil) }
        try store.write(current)
        return Ended(written: current, found: found != nil)
    }

    /// An answer without a thing, a field or an extra fact counts as none.
    private static func found(_ facts: Facts?) -> Facts? {
        facts.flatMap { $0.thing != nil || !$0.fields.isEmpty || !$0.extra.isEmpty ? $0 : nil }
    }
}
