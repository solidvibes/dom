import DomCore
import Foundation

public protocol TextReading: Sendable {
    func read(pdfAt url: URL) async throws -> ReadText
    /// The page count and whether a page needs recognition, without reading the text: for a letter whose text is saved.
    func layout(pdfAt url: URL) throws -> (pageCount: Int, needsOCR: Bool)
}

extension TextReader: TextReading {}

/// The model call.
public protocol DocumentReading: Sendable {
    func installedModels() async throws -> [String]
    func answer(model: String, messages: [ChatMessage], format: JSONValue, timeout: TimeInterval) async throws -> String
    /// How much of a request `model` takes.
    func budget(for model: String) -> ReadingBudget
}

extension DocumentReading {
    public func budget(for model: String) -> ReadingBudget { .full }
}

/// What Apple's AI (a reader in the app) throws, so the Sorter can tell a refused letter from a wait.
public enum AppleReaderError: Error, Equatable, Sendable {
    /// It won't answer this letter: its guardrails, a context too long even cut down, a schema or answer it can't keep.
    case refused
    /// It can't answer now: not ready, busy, or limited for a while. Not the letter's fault.
    case notReady
}

extension OllamaClient: DocumentReading {
    public func answer(model: String, messages: [ChatMessage], format: JSONValue, timeout: TimeInterval) async throws -> String {
        let think: Bool? = try await capabilities(of: model).contains("thinking") ? false : nil
        return try await chat(model: model, messages: messages, format: format, think: think, timeout: timeout)
    }
}

public protocol ToDoWriting: Sendable {
    var access: ToDoAccess { get }
    /// `nil`: not saved now (no access); try again later.
    func saveReminder(_ item: ToDoItem, now: Date) async throws -> ExternalItem?
    func saveEvent(_ item: ToDoItem) async throws -> ExternalItem?
    /// Finds the deadline reminder made already (same link and title), else creates it. `nil`: no access.
    func saveDeadlineReminder(_ item: DeadlineItem, now: Date) async throws -> ExternalItem?
    /// Moves the deadline reminder to a new title and day (made again if gone). `nil`: no access.
    func updateDeadlineReminder(_ item: DeadlineItem, now: Date) async throws -> ExternalItem?
    /// Ticks the deadline reminder done, never deletes it. `false`: no access, nothing changed.
    func completeDeadlineReminder(_ item: DeadlineItem) async throws -> Bool
}

extension ToDoWriter: ToDoWriting {}
