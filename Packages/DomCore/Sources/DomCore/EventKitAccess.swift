import EventKit
import Synchronization

/// Full access to Calendar or Reminders. After a yes to the system prompt, `EKEventStore.authorizationStatus` keeps
/// saying "not asked" until the app next comes to the front, so the yes is remembered here for the rest of the run.
public enum EventKitAccess {
    private static let allowedThisRun = Mutex<Set<UInt>>([])

    public static func status(_ type: EKEntityType) -> EKAuthorizationStatus {
        let status = EKEventStore.authorizationStatus(for: type)
        guard status == .notDetermined, allowedThisRun.withLock({ $0.contains(type.rawValue) }) else { return status }
        return .fullAccess
    }

    public static func isFull(_ type: EKEntityType) -> Bool { status(type) == .fullAccess }

    /// Shows the system prompt when not yet asked. `true` when full access is on.
    @discardableResult
    public static func request(_ type: EKEntityType, in store: EKEventStore) async -> Bool {
        guard status(type) == .notDetermined else { return isFull(type) }
        let allowed = switch type {
        case .event: (try? await store.requestFullAccessToEvents()) ?? false
        case .reminder: (try? await store.requestFullAccessToReminders()) ?? false
        @unknown default: false
        }
        if allowed { allowedThisRun.withLock { _ = $0.insert(type.rawValue) } }
        return isFull(type)
    }
}
