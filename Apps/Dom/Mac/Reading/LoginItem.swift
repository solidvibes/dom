#if os(macOS)
import Observation
import ServiceManagement

/// "Open at login": off until the person turns it on. Debug builds never register, so test runs leave no login item behind.
@MainActor
@Observable
final class LoginItem {
    #if DEBUG
    static let isAvailable = false
    #else
    static let isAvailable = true
    #endif

    private(set) var status = SMAppService.mainApp.status
    private(set) var failed = false

    var isOn: Bool { status == .enabled || status == .requiresApproval }
    var needsApproval: Bool { status == .requiresApproval }

    func refresh() {
        status = SMAppService.mainApp.status
    }

    func set(_ on: Bool) {
        guard Self.isAvailable else { return }
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            failed = false
        } catch {
            failed = true
        }
        refresh()
    }

    func openLoginItems() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
#endif
