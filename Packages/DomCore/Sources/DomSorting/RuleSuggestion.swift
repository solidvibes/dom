import DomCore
import Foundation

/// Where a rule puts a letter. A rule to a folder with nothing under it on the list (a topic, an old folder, Other,
/// an area without topics) puts it there. A rule to the employer area keeps the model's pick inside it, else the area.
/// A rule to an employer folder or an area with topics keeps the model's pick when it is a place inside; otherwise
/// one small question picks a topic there.
enum RuleSuggestion {
    enum Target: Equatable {
        /// The folder, spelled as on disk.
        case folder(String)
        /// Ask which of `topics` inside `parent`; no answer means `parent` itself.
        case askTopic(in: FolderPath, topics: [String])
    }

    /// `suggested` is the model's pick (or the letter's current suggestion). `folders` come from `DomFolder.folderPaths()`.
    static func target(of rule: SortingRule, suggested: String?, topics: TopicList, folders: [String]) -> Target {
        let target = rule.folder.matched(in: folders)
        let places = topics.places(in: folders)
        func inside(placesOnly: Bool) -> String? {
            guard let suggested, let path = FolderPath(path: suggested), path.depth > target.depth, isAtOrInside(suggested, target),
                  !placesOnly || places.contains(where: { $0.path.caseInsensitiveCompare(path.path) == .orderedSame })
            else { return nil }
            return suggested
        }
        if topics.isEmployerArea(target.top) {
            switch target.depth {
            case 1:
                return .folder(inside(placesOnly: false) ?? target.path)
            case 2:
                if let kept = inside(placesOnly: false) { return .folder(kept) }
                return topics.listedWorkTopics.isEmpty ? .folder(target.path) : .askTopic(in: target, topics: topics.listedWorkTopics)
            default:
                return .folder(target.path)
            }
        }
        if target.depth == 1, let list = topics.topics(in: target), !list.isEmpty {
            if let kept = inside(placesOnly: true) { return .folder(kept) }
            return .askTopic(in: target, topics: list)
        }
        return .folder(target.path)
    }

    static func isAtOrInside(_ path: String?, _ folder: FolderPath) -> Bool {
        path.flatMap(FolderPath.init(path:)).map(folder.contains) ?? false
    }

    /// The topic folder the answer names, or `parent` for none.
    static func folder(_ topic: String?, in parent: FolderPath, folders: [String]) -> String {
        topic.flatMap { parent.appending($0) }.map { $0.matched(in: folders).path } ?? parent.path
    }

    /// One small question with the letter's sender, type, subject and the start of its text; one retry for an answer
    /// that doesn't check out. `nil` for none, a bad answer, a timeout or Ollama gone: never fails the read.
    static func askTopic(
        _ topics: [String], sender: String?, type: String?, subject: String?, text: String?,
        reader: DocumentReading, model: String, timeout: TimeInterval
    ) async -> String? {
        let request = TopicGuessRequest(topics: topics)
        var messages: [ChatMessage] = [
            .system(request.systemPrompt),
            .user(request.userMessage(sender: sender, type: type, subject: subject, text: text)),
        ]
        for _ in 1...2 {
            guard let answer = try? await reader.answer(model: model, messages: messages, format: request.schema, timeout: timeout)
            else { return nil }
            do {
                return try request.validate(answer)
            } catch let error as ModelAnswerError {
                messages += [.assistant(answer), .user(request.retryMessage(problem: error.problem))]
            } catch {
                return nil
            }
        }
        return nil
    }
}
