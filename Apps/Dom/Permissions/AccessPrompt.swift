import AVFoundation
import DomCore
import EventKit
import Foundation

/// Asks for Reminders, Calendar, Contacts or the camera at the moment Dom needs it; when the answer was no, the owner
/// is sent to Settings with the exact place to switch it on.
enum AccessKind: String, Identifiable {
    case reminders, calendar, contacts, camera

    var id: String { rawValue }

    var appName: String {
        switch self {
        case .reminders: "Reminders"
        case .calendar: "Calendar"
        case .contacts: "Contacts"
        case .camera: "Camera"
        }
    }

    var isGranted: Bool {
        switch self {
        case .reminders: EventKitAccess.isFull(.reminder)
        case .calendar: EventKitAccess.isFull(.event)
        case .contacts: BirthdaySource().access.canRead
        case .camera: AVCaptureDevice.authorizationStatus(for: .video) == .authorized
        }
    }

    var isUndecided: Bool {
        switch self {
        case .reminders: EventKitAccess.status(.reminder) == .notDetermined
        case .calendar: EventKitAccess.status(.event) == .notDetermined
        case .contacts: BirthdaySource().access == .notAsked
        case .camera: AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined
        }
    }

    /// Shows the system question the first time; afterwards only reports the answer.
    func ensure() async -> Bool {
        if isUndecided {
            switch self {
            case .reminders: await EventKitAccess.request(.reminder, in: EKEventStore())
            case .calendar: await EventKitAccess.request(.event, in: EKEventStore())
            case .contacts: _ = await BirthdaySource().requestAccess()
            case .camera: _ = await AVCaptureDevice.requestAccess(for: .video)
            }
        }
        return isGranted
    }

    var deniedTitle: String { "\(Flavor.current.appName) can't reach \(appName)" }

    var deniedMessage: String {
        if isUndecided { return "Allow \(Flavor.current.appName) to use \(appName), then try again." }
        #if os(iOS)
        if self == .camera {
            return "Turn on Camera in Settings › Apps › \(Flavor.current.appName), then try again."
        }
        return "Turn on Full Access in Settings › Apps › \(Flavor.current.appName) › \(appName), then try again."
        #else
        return "Turn on \(Flavor.current.appName) in System Settings › Privacy & Security › \(appName), then try again."
        #endif
    }

    var settingsURL: URL {
        #if os(iOS)
        URL(string: "app-settings:")!
        #else
        let pane = switch self {
        case .reminders: "Privacy_Reminders"
        case .calendar: "Privacy_Calendars"
        case .contacts: "Privacy_Contacts"
        case .camera: "Privacy_Camera"
        }
        return URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!
        #endif
    }
}
