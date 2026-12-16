#if os(macOS)
import DomSorting
import Foundation

/// The reader's settings in `UserDefaults`, read once at launch and written as each one changes. The keys are the
/// owner's stored settings: never rename them. `readerModel` and `readerSource` are from before the household's choice:
/// read only for the first `reading.json`, never written again.
struct ReaderPreferences {
    private enum Key {
        static let installID = "readerInstallID"
        static let readingOn = "readingOn"
        static let model = "readerModel"
        static let answerTimeout = "readerAnswerTimeout"
        static let source = "readerSource"
        static let readingChoiceAsked = "readingChoiceAsked"
    }

    private static let timeoutRange: ClosedRange<TimeInterval> = 30...3600
    private static let defaultTimeout: TimeInterval = 300

    private let defaults: UserDefaults
    let installID: String
    let readingOn: Bool
    let model: String?
    let source: ReadingSource?
    let answerTimeout: TimeInterval
    /// "How should Dom read your letters?" was answered or closed on this Mac, once per device.
    let readingChoiceAsked: Bool

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        installID = defaults.string(forKey: Key.installID) ?? UUID().uuidString
        defaults.set(installID, forKey: Key.installID)
        readingOn = defaults.bool(forKey: Key.readingOn)
        model = defaults.string(forKey: Key.model)
        source = defaults.string(forKey: Key.source).flatMap(ReadingSource.init(rawValue:))
        readingChoiceAsked = defaults.bool(forKey: Key.readingChoiceAsked)
        let stored = defaults.double(forKey: Key.answerTimeout)
        answerTimeout = stored > 0 ? min(max(stored, Self.timeoutRange.lowerBound), Self.timeoutRange.upperBound) : Self.defaultTimeout
    }

    func save(readingOn: Bool) { defaults.set(readingOn, forKey: Key.readingOn) }
    func save(answerTimeout: TimeInterval) { defaults.set(answerTimeout, forKey: Key.answerTimeout) }
    func saveReadingChoiceAsked() { defaults.set(true, forKey: Key.readingChoiceAsked) }
}
#endif
