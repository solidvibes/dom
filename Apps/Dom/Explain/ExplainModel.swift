import DomCore
import Foundation
import Observation

/// Explain a letter with Claude: the switch, the key, the answer language, and one request at a time. Answers live in
/// memory for this app session only; nothing is written. A request goes only from `confirm` or `tryAgain`, both on the
/// owner's tap.
@MainActor
@Observable
final class ExplainModel {
    struct Answer: Equatable {
        let text: String
        let date: Date
    }

    enum Preparation: Equatable {
        case noKey, noText, downloading, tooLong
        case ready(CleanedLetter)
    }

    enum TextState: Equatable {
        case ready, downloading, missing
    }

    enum Outcome: Equatable {
        case answer(Answer)
        case failed(ExplainError)
        case cancelled
    }

    static let isOnKey = "explainOn"
    static let languageKey = "explainLanguage"

    unowned let app: AppModel
    var isOn: Bool {
        didSet { app.defaults.set(isOn, forKey: Self.isOnKey) }
    }
    var language: ExplainLanguage {
        didSet { app.defaults.set(language.rawValue, forKey: Self.languageKey) }
    }
    private(set) var hasKey: Bool
    private(set) var answers: [DocumentID: Answer] = [:]
    private(set) var isSending = false
    @ObservationIgnored private let explainer: any LetterExplaining
    @ObservationIgnored private let key: ProviderKey
    /// The cleaned letter the owner confirmed, kept for Try Again.
    @ObservationIgnored private var attempt: (id: DocumentID, attempt: ExplainAttempt)?
    @ObservationIgnored private var sending: Task<Result<String, ExplainError>, Never>?

    init(app: AppModel) {
        self.app = app
        isOn = app.defaults.bool(forKey: Self.isOnKey)
        language = app.defaults.string(forKey: Self.languageKey).flatMap(ExplainLanguage.init(rawValue:)) ?? .english
        key = app.readingChoice.claudeKey
        #if DOM_TEST
        if FakeExplainer.isOn {
            explainer = FakeExplainer()
            if UserDefaults.standard.bool(forKey: "DomExplainNoKey") { key.remove() } else { try? key.save(FakeExplainer.key) }
        } else {
            explainer = ClaudeClient()
        }
        #else
        explainer = ClaudeClient()
        #endif
        hasKey = key.hasKey
    }

    /// The same key reads letters when Claude is the household's AI.
    func saveKey(_ typed: String) -> ProviderKey.Problem? {
        if let problem = app.readingChoice.addKey(typed, for: .claude) { return problem }
        hasKey = true
        return nil
    }

    /// When Claude reads the household's letters, another AI takes over (`ReadingChoiceModel.removeKey`).
    func removeKey() {
        app.readingChoice.removeKey(for: .claude)
        hasKey = key.hasKey
    }

    func textState(of id: DocumentID) async -> TextState {
        guard let folder = app.folder else { return .missing }
        return await Task.detached {
            switch DetailsStore(folder: folder).savedText(for: id) {
            case .text: .ready
            case .downloading: .downloading
            case .none: .missing
            }
        }.value
    }

    /// Cleans the letter's own saved text on this device; nothing is sent.
    func prepare(_ details: DocumentDetails) async -> Preparation {
        guard hasKey else { return .noKey }
        guard let folder = app.folder else { return .noText }
        let id = details.id
        let addressees = Set(app.library?.items.compactMap { $0.details?.addressee } ?? []).sorted()
        let keep = [details.sender, details.senderFull].compactMap { $0 }
        return await Task.detached {
            var known = KnownDetails(names: addressees, keep: keep)
            #if os(macOS)
            let me = MeCard.details()
            known.names += me.names
            known.addresses += me.addresses
            #endif
            switch DetailsStore(folder: folder).savedText(for: id) {
            case .none: return .noText
            case .downloading: return .downloading
            case .text(let text):
                let letter = LetterCleaner.clean(text, known: known)
                return ClaudeMessages.fits(letter) ? .ready(letter) : .tooLong
            }
        }.value
    }

    /// The owner tapped Send and explain on the preview of exactly this letter.
    func confirm(_ letter: CleanedLetter, for id: DocumentID) async -> Outcome {
        guard !isSending else { return .cancelled }
        attempt = (id, ExplainAttempt(letter: letter))
        return await send()
    }

    /// Sends the same confirmed letter again; it is never cleaned again.
    func tryAgain() async -> Outcome {
        await send()
    }

    /// Stops waiting; the request may already have reached Claude.
    func cancel() {
        sending?.cancel()
    }

    private func send() async -> Outcome {
        guard !isSending, let current = attempt else { return .cancelled }
        let key: String
        switch self.key.read() {
        case .key(let saved): key = saved
        case .none: return .failed(.keyRefused)
        case .locked: return .failed(.keyLocked)
        }
        isSending = true
        defer { isSending = false }
        let explainer = explainer
        let language = language
        let letter = current.attempt.letter
        let task = Task { () -> Result<String, ExplainError> in
            do throws(ExplainError) {
                return .success(try await explainer.explain(letter, language: language, key: key))
            } catch {
                return .failure(error)
            }
        }
        sending = task
        let result = await task.value
        sending = nil
        if task.isCancelled { return .cancelled }
        switch result {
        case .success(let text):
            let answer = Answer(text: letter.restore(text), date: .now)
            answers[current.id] = answer
            attempt = nil
            return .answer(answer)
        case .failure(let error):
            attempt?.attempt.failed()
            return .failed(error)
        }
    }
}
