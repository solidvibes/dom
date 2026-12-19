#if DOM_TEST
import DomCore
import Foundation
import Synchronization

/// Dom Test only (`DOM_TEST`): UI tests and screenshots explain without the network (`-DomExplainFake YES`).
/// `-DomExplainFakeFailOnce YES` makes the first call fail as if offline.
final class FakeExplainer: LetterExplaining {
    /// Shaped like a key so it passes the checks; it opens nothing.
    static let key = "sk-ant-test-made-up-key-for-ui-tests"
    /// Reading's fake Mistral key, for Settings › Reading tests.
    static let mistralKey = "made-up-mistral-key-for-ui-tests"

    static var isOn: Bool { UserDefaults.standard.bool(forKey: "DomExplainFake") }

    private let failures: Mutex<Int>

    init() {
        failures = Mutex(UserDefaults.standard.bool(forKey: "DomExplainFakeFailOnce") ? 1 : 0)
    }

    func explain(_ letter: CleanedLetter, language: ExplainLanguage, key: String) async throws(ExplainError) -> String {
        do {
            try await Task.sleep(for: .seconds(2))
        } catch {
            throw .failed(status: 0)
        }
        let fails = failures.withLock { left in
            defer { left = max(0, left - 1) }
            return left > 0
        }
        if fails { throw .offline }
        return """
        This is a made-up answer for testing. The letter asks [NAME 1] to pay the amount shown by the date printed in it.
        - Pay to [IBAN 1] if you agree with the bill.
        - More help: www.example.com/help
        """
    }
}
#endif
