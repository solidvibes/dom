import DomCore
import Foundation

/// Prod sorts the real Dom folder; test has its own folder, list and calendar so it never touches the real ones.
enum Flavor: String {
    case prod, test

    static let current: Flavor = {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: "DomFlavor") as? String, let flavor = Flavor(rawValue: raw) else {
            fatalError("Info.plist DomFlavor must be prod or test")
        }
        return flavor
    }()

    var appName: String {
        switch self {
        case .prod: "Dom Sorter"
        case .test: "Dom Sorter Test"
        }
    }

    /// The Reminders list and the calendar.
    var toDoName: String {
        switch self {
        case .prod: "Dom"
        case .test: "Dom Test"
        }
    }

    var defaultRoot: URL {
        switch self {
        case .prod: DomFolder.defaultRoot
        case .test: URL.documentsDirectory.appending(path: "Dom Test", directoryHint: .isDirectory)
        }
    }
}
