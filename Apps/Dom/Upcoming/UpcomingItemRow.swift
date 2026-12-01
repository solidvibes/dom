import DomCore
import SwiftUI

/// A thing coming up with what tapping it does: tick a reminder, open an event, a flight, a birthday's contact or a to-do's
/// letter.
/// Shared by List and Day.
struct UpcomingItemRow: View {
    @Environment(AppModel.self) private var model
    @Environment(UpcomingModel.self) private var upcoming
    @Environment(\.openURL) private var openURL
    @State private var contact: ContactID?
    let item: UpcomingItem
    var showsDay = true

    var body: some View {
        row
        #if os(iOS)
            .sheet(item: $contact) { ContactCardView(contactID: $0.id) }
        #endif
    }

    @ViewBuilder
    private var row: some View {
        switch item.kind {
        case .event(let event) where event.flight != nil:
            RouteLink(.flight(event)) { UpcomingRow(item: item, document: document(for: event.documentID), showsDay: showsDay) }
        case .birthday(let birthday, _):
            Button {
                #if os(iOS)
                contact = ContactID(id: birthday.contactID)
                #else
                if let url = URL(string: "addressbook://\(birthday.contactID)") { openURL(url) }
                #endif
            } label: {
                UpcomingRow(item: item, document: nil, showsDay: showsDay)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the contact.")
        case .reminder(let reminder) where Flavor.current.isTest && !reminder.isInDomList:
            // Dom Test ticks only its own list's reminders; the rest are shown, never changed.
            UpcomingRow(item: item, document: document(for: reminder.documentID), showsDay: showsDay)
        case .reminder(let reminder):
            UpcomingRow(item: item, document: document(for: reminder.documentID), showsDay: showsDay) {
                Task {
                    if !(await upcoming.complete(reminder)) {
                        model.notice = Notice(title: "Couldn't tick this reminder", message: "Check that Reminders works, then try again.")
                    }
                }
            }
        case .event(let event):
            Button {
                upcoming.eventSheet = .show(event)
            } label: {
                UpcomingRow(item: item, document: document(for: event.documentID), showsDay: showsDay)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows the event.")
        }
    }

    /// Only a letter that is in the folder gets a button.
    private func document(for id: DocumentID?) -> DocumentID? {
        guard let id, model.library?.item(for: id) != nil else { return nil }
        return id
    }
}

struct ContactID: Identifiable {
    let id: String
}
