import Foundation
import Security

/// The owner's Claude key, only in the Keychain: synced through iCloud Keychain, readable while the device is unlocked.
/// Never in the defaults, a file, the Dom folder or a log. Dom and Dom Test each have their own.
struct ClaudeKey {
    enum Problem: Error {
        /// Not shaped like a Claude API key.
        case notAKey
        /// An admin key can manage the whole account; Dom refuses it.
        case adminKey
        case notSaved
    }

    private let service: String
    private let isSynced: Bool

    init() {
        service = "\(Bundle.main.bundleIdentifier ?? "app.dom").claude"
        isSynced = true
    }

    #if DOM_TEST
    /// UI tests' own item on this device only, so a fake key never replaces or syncs over a real one.
    static let fake = ClaudeKey(service: "\(Bundle.main.bundleIdentifier ?? "app.dom").claude.fake")

    private init(service: String) {
        self.service = service
        isSynced = false
    }
    #endif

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

    var hasKey: Bool {
        SecItemCopyMatching(query as CFDictionary, nil) == errSecSuccess
    }

    func read() -> String? {
        var query = query
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Trimmed; must start `sk-ant-`, not `sk-ant-admin`, 20–300 characters with no spaces inside.
    func save(_ typed: String) throws(Problem) {
        let key = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        if key.hasPrefix("sk-ant-admin") { throw .adminKey }
        guard key.hasPrefix("sk-ant-"), (20...300).contains(key.count), !key.contains(where: \.isWhitespace), key.allSatisfy(\.isASCII)
        else { throw .notAKey }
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
