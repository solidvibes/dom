/// A provider key read from the Keychain. Never printed: its description names only the case.
public enum KeyLookup: Equatable, Sendable, CustomStringConvertible {
    case key(String)
    case none
    /// The device is locked; the key is there but can't be read until it is unlocked.
    case locked

    public var description: String {
        switch self {
        case .key: "key"
        case .none: "none"
        case .locked: "locked"
        }
    }
}
