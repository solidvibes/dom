#if os(macOS)
import DomSorting
import Foundation

/// The reader's settings in `UserDefaults`, read once at launch and written as each one changes. The keys are the
/// owner's stored settings: never rename them.
struct ReaderPreferences {
    private enum Key {
        static let installID = "readerInstallID"
        static let readingOn = "readingOn"
        static let model = "readerModel"
        static let answerTimeout = "readerAnswerTimeout"
        static let source = "readerSource"
    }

    private static let timeoutRange: ClosedRange<TimeInterval> = 30...3600
    private static let defaultTimeout: TimeInterval = 300

    private let defaults: UserDefaults
    let installID: String
    let readingOn: Bool
    let model: String?
    let source: ReadingSource?
    let answerTimeout: TimeInterval

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        installID = defaults.string(forKey: Key.installID) ?? UUID().uuidString
        defaults.set(installID, forKey: Key.installID)
        readingOn = defaults.bool(forKey: Key.readingOn)
        model = defaults.string(forKey: Key.model)
        source = defaults.string(forKey: Key.source).flatMap(ReadingSource.init(rawValue:))
        let stored = defaults.double(forKey: Key.answerTimeout)
        answerTimeout = stored > 0 ? min(max(stored, Self.timeoutRange.lowerBound), Self.timeoutRange.upperBound) : Self.defaultTimeout
    }

    func save(readingOn: Bool) { defaults.set(readingOn, forKey: Key.readingOn) }
    func save(model: String?) { defaults.set(model, forKey: Key.model) }
    func save(source: ReadingSource?) { defaults.set(source?.rawValue, forKey: Key.source) }
    func save(answerTimeout: TimeInterval) { defaults.set(answerTimeout, forKey: Key.answerTimeout) }
}
#endif
