#if os(iOS)
import AppIntents

/// "Scan mail in Dom": opens Dom on Apple's scanner.
struct ScanMailIntent: AppIntent {
    static let title: LocalizedStringResource = "Scan Mail"
    static let description = IntentDescription("Opens the scanner to scan paper letters into Inbox.")
    static let openAppWhenRun = true

    @Dependency private var model: AppModel

    @MainActor
    func perform() async throws -> some IntentResult {
        await model.startScan()
        return .result()
    }
}
#endif
