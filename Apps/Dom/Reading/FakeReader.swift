#if DOM_TEST
import DomCore
import DomSorting
import Foundation

/// Dom Test only (`DOM_TEST`): UI tests and screenshots read on the iPhone without the network (`-DomReadingFake YES`).
/// It stands in for the online readers, answers every letter with the same made-up reading after a short pause (so the
/// "Reading on this iPhone…" line can be seen; `-DomReadingFakeDelay <seconds>` for screenshots) and never sees a key.
struct FakeReader: DocumentReading {
    /// Only with a fixture folder (`-DomFolderPath`), never on Dom Test's own folder.
    static var isOn: Bool {
        UserDefaults.standard.bool(forKey: "DomReadingFake") && UserDefaults.standard.string(forKey: "DomFolderPath") != nil
    }

    static let answer = """
    {"sender": "Example Energy", "senderFull": null, "addressee": null, "type": "Electricity bill", "subject": "Test", \
    "documentDate": "2026-12-01", "amount": null, "dueDate": null, "dueWithin": null, "toDo": null, \
    "suggestedFolder": "Other", "newSubfolder": null, "payment": "none", "appointmentStart": null, "appointmentEnd": null}
    """

    func installedModels() async throws -> [String] {
        [MistralReader.id, ClaudeReader.id]
    }

    func answer(model: String, messages: [ChatMessage], format: JSONValue, timeout: TimeInterval) async throws -> String {
        let delay = UserDefaults.standard.double(forKey: "DomReadingFakeDelay")
        try await Task.sleep(for: .seconds(delay > 0 ? delay : 3))
        return Self.answer
    }
}
#endif
