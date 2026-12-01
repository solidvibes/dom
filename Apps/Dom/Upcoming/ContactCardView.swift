#if os(iOS)
import Contacts
import ContactsUI
import SwiftUI

/// Apple's contact card, read live from Contacts. On the Mac a birthday opens the Contacts app instead.
struct ContactCardView: View {
    @Environment(\.dismiss) private var dismiss
    let contactID: String

    var body: some View {
        if let contact = Self.contact(contactID) {
            ContactCard(contact: contact) { dismiss() }
                .ignoresSafeArea()
        } else {
            NavigationStack {
                ContentUnavailableView(
                    "Contact not found",
                    systemImage: "person.crop.circle.badge.questionmark",
                    description: Text("It may have been deleted, or it isn't shared with \(Flavor.current.appName).")
                )
                .domScreen()
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
            }
        }
    }

    private static func contact(_ id: String) -> CNContact? {
        try? CNContactStore().unifiedContact(withIdentifier: id, keysToFetch: [CNContactViewController.descriptorForRequiredKeys()])
    }
}

private struct ContactCard: UIViewControllerRepresentable {
    let contact: CNContact
    let done: () -> Void

    func makeUIViewController(context: Context) -> UINavigationController {
        let card = CNContactViewController(for: contact)
        card.allowsEditing = false
        card.navigationItem.rightBarButtonItem = UIBarButtonItem(
            systemItem: .done, primaryAction: UIAction { _ in done() }
        )
        return UINavigationController(rootViewController: card)
    }

    func updateUIViewController(_ controller: UINavigationController, context: Context) {}
}
#endif
