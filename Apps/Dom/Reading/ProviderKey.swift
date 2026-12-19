import DomCore
import Foundation
import Security

/// The owner's key for an online AI, only in the Keychain: synced through iCloud Keychain, readable while the device is
/// unlocked. Never in the defaults, a file, the Dom folder or a log. Dom and Dom Test each have their own.
struct ProviderKey: Sendable {
    enum Provider: Sendable {
        case claude, mistral
    }

    /// Whether a key is saved here, without reading it.
    enum State: Equatable, Sendable {
        case saved, none
        /// Saved, but the device is locked, so it can't be read now.
        case locked
    }

    enum Problem: Error {
        /// Not shaped like a key of this provider.
        case notAKey
        /// An admin key can manage the whole account; Dom refuses it.
        case adminKey
        case notSaved
    }

    private static let bundleID = Bundle.main.bundleIdentifier ?? "app.dom"

    /// Explain's service and account from before, so a saved key keeps working.
    static let claude = ProviderKey(provider: .claude, service: "\(bundleID).claude", isSynced: true)
    static let mistral = ProviderKey(provider: .mistral, service: "\(bundleID).mistral", isSynced: true)

    #if DOM_TEST
    /// UI tests' own items on this device only, so a fake key never replaces or syncs over a real one.
    static let fakeClaude = ProviderKey(provider: .claude, service: "\(bundleID).claude.fake", isSynced: false)
    static let fakeMistral = ProviderKey(provider: .mistral, service: "\(bundleID).mistral.fake", isSynced: false)
    #endif

    let provider: Provider
    private let service: String
    private let isSynced: Bool

    private init(provider: Provider, service: String, isSynced: Bool) {
        self.provider = provider
        self.service = service
        self.isSynced = isSynced
    }

    /// Every query names the synced item, so a synced and a local copy never both exist.
    private var query: [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: "api-key",
            kSecAttrSynchronizable as String: isSynced ? kCFBooleanTrue as Any : kCFBooleanFalse as Any,
        ]
        #if os(macOS)
        query[kSecUseDataProtectionKeychain as String] = true
        #endif
        return query
    }

    var state: State {
        switch SecItemCopyMatching(query as CFDictionary, nil) {
        case errSecSuccess: .saved
        case errSecInteractionNotAllowed: .locked
        default: .none
        }
    }

    /// Saved here, even while the device is locked.
    var hasKey: Bool { state != .none }

    func read() -> KeyLookup {
        var query = query
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        switch SecItemCopyMatching(query as CFDictionary, &result) {
        case errSecSuccess:
            guard let data = result as? Data, let key = String(data: data, encoding: .utf8) else { return .none }
            return .key(key)
        case errSecInteractionNotAllowed:
            return .locked
        default:
            return .none
        }
    }

    /// Trimmed, ASCII, no spaces inside. Claude: starts `sk-ant-`, not `sk-ant-admin`, 20–300 characters.
    /// Mistral: 20–200 characters, never a Claude key.
    func save(_ typed: String) throws(Problem) {
        let key = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.contains(where: \.isWhitespace), key.allSatisfy(\.isASCII) else { throw .notAKey }
        switch provider {
        case .claude:
            if key.hasPrefix("sk-ant-admin") { throw .adminKey }
            guard key.hasPrefix("sk-ant-"), (20...300).contains(key.count) else { throw .notAKey }
        case .mistral:
            guard !key.hasPrefix("sk-ant-"), (20...200).contains(key.count) else { throw .notAKey }
        }
        remove()
        var add = query
        add[kSecValueData as String] = Data(key.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlocked
        guard SecItemAdd(add as CFDictionary, nil) == errSecSuccess else { throw .notSaved }
    }

    func remove() {
        SecItemDelete(query as CFDictionary)
    }
}
