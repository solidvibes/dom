import Foundation

/// Prod shows the real Dom folder; test has its own folder, list, calendar and App Group so it never touches the real ones.
enum Flavor: String {
    case prod, test

    static let current: Flavor = {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: "DomFlavor") as? String, let flavor = Flavor(rawValue: raw) else {
            fatalError("Info.plist DomFlavor must be prod or test")
        }
        return flavor
    }()

    /// Debug builds only: `-DomStoreLook YES` makes Dom Test show Dom's own names and no TEST badge, for the store
    /// screenshots. Only the badge, the app's name and the list's label change: folder, list, calendar and App Group
    /// stay the test ones.
    static let storeLook: Bool = {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "DomStoreLook")
        #else
        false
        #endif
    }()

    private var shown: Flavor { Self.storeLook ? .prod : self }

    var appName: String {
        switch shown {
        case .prod: "Dom"
        case .test: "Dom Test"
        }
    }

    /// Set from the build setting `DOM_APP_GROUP`, the same value the entitlements use.
    var appGroup: String {
        Bundle.main.object(forInfoDictionaryKey: "DomAppGroup") as! String
    }

    /// The folder's name in iCloud Drive › Documents.
    var folderName: String {
        switch self {
        case .prod: "Dom"
        case .test: "Dom Test"
        }
    }

    /// The Reminders list and the calendar.
    var toDoName: String {
        switch self {
        case .prod: "Dom"
        case .test: "Dom Test"
        }
    }

    /// The list's name in words on screen; the store look never changes which list is written.
    var toDoLabel: String { shown.toDoName }

    /// The other flavor's list and calendar, hidden here so neither app shows or ticks the other's.
    var otherToDoName: String {
        (isTest ? Flavor.prod : Flavor.test).toDoName
    }

    var isTest: Bool { self == .test }
}
