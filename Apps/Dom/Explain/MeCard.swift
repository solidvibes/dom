#if os(macOS)
import Contacts

/// The owner's names and postal addresses from the Contacts "me" card, for the cleaner to hide. Only when Contacts
/// access is already allowed; this never asks for it.
enum MeCard {
    static func details() -> (names: [String], addresses: [String]) {
        guard CNContactStore.authorizationStatus(for: .contacts) == .authorized else { return ([], []) }
        let keys = [CNContactGivenNameKey, CNContactMiddleNameKey, CNContactFamilyNameKey, CNContactNicknameKey, CNContactPostalAddressesKey]
        guard let me = try? CNContactStore().unifiedMeContactWithKeys(toFetch: keys as [CNKeyDescriptor]) else { return ([], []) }
        let full = [me.givenName, me.middleName, me.familyName].filter { !$0.isEmpty }.joined(separator: " ")
        let names = [full, me.nickname].filter { !$0.isEmpty }
        let addresses = me.postalAddresses.map { address in
            let postal = address.value
            return [postal.street, "\(postal.postalCode) \(postal.city)"]
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
                .joined(separator: "\n")
        }.filter { !$0.isEmpty }
        return (names, addresses)
    }
}
#endif
