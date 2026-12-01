import DomCore
import SwiftUI

/// Which calendars, reminder lists and birthdays Upcoming shows, grouped by account like Apple's Calendar.
/// The choice is saved in the Dom folder, so the iPhone and the Mac show the same.
struct ShowInUpcomingView: View {
    @Environment(UpcomingModel.self) private var upcoming
    @Environment(\.dismiss) private var dismiss
    @State private var couldNotSave = false
    @State private var switched = 0

    private struct AccountGroup: Identifiable {
        let kind: UpcomingCalendar.Kind
        let account: String
        let calendars: [UpcomingCalendar]

        var id: String { "\(kind.rawValue)/\(account)" }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button("Show all") { setAll(shown: true) }
                        .frame(minHeight: 44)
                    Button("Hide all") { setAll(shown: false) }
                        .frame(minHeight: 44)
                }
                .domRows()
                Section {
                    Toggle(isOn: Binding(get: { upcoming.choices.birthdays }, set: setBirthdays)) {
                        Label("Birthdays", systemImage: "gift")
                    }
                    .frame(minHeight: 44)
                } footer: {
                    Text("Birthdays come from Contacts.")
                        .foregroundStyle(DomTheme.muted)
                }
                .domRows()
                ForEach(groups) { group in
                    Section {
                        ForEach(group.calendars) { row($0) }
                    } header: {
                        Text(header(group))
                            .foregroundStyle(DomTheme.muted)
                    }
                    .domRows()
                }
                Section {} footer: {
                    Text("Holidays and subscribed calendars start hidden.")
                        .foregroundStyle(DomTheme.muted)
                }
            }
            .domList()
            .sensoryFeedback(.selection, trigger: switched)
            .navigationTitle("Show in Upcoming")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .alert("Couldn't save your choice", isPresented: $couldNotSave) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Check that iCloud Drive is on, then try again.")
            }
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 480)
        #endif
    }

    @ViewBuilder
    private func row(_ calendar: UpcomingCalendar) -> some View {
        let label = HStack(spacing: 12) {
            Circle()
                .fill(calendar.color.map { Color(red: $0.red, green: $0.green, blue: $0.blue) } ?? DomTheme.accent)
                .frame(width: 12, height: 12)
                .accessibilityHidden(true)
            Text(calendar.title)
        }
        if calendar.title == Flavor.current.toDoName {
            LabeledContent {
                Text("Always shown")
                    .foregroundStyle(DomTheme.muted)
            } label: {
                label
            }
            .frame(minHeight: 44)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(calendar.title), \(calendar.account)")
            .accessibilityValue("Always shown")
        } else {
            Toggle(isOn: Binding(
                get: { upcoming.choices.shows(calendar, domName: Flavor.current.toDoName, otherName: Flavor.current.otherToDoName) },
                set: { shown in set(calendar, shown: shown) }
            )) {
                label
            }
            .frame(minHeight: 44)
            .accessibilityLabel("\(calendar.title), \(calendar.account)")
        }
    }

    private var groups: [AccountGroup] {
        [UpcomingCalendar.Kind.events, .reminders].flatMap { kind in
            let ofKind = upcoming.calendars.filter { $0.kind == kind }
            let accounts = Set(ofKind.map(\.account)).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            return accounts.map { account in
                AccountGroup(
                    kind: kind, account: account,
                    calendars: ofKind.filter { $0.account == account }
                        .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
                )
            }
        }
    }

    private func header(_ group: AccountGroup) -> String {
        switch group.kind {
        case .events: "Calendars · \(group.account)"
        case .reminders: "Reminder lists · \(group.account)"
        }
    }

    private func set(_ calendar: UpcomingCalendar, shown: Bool) {
        switched += 1
        Task {
            if !(await upcoming.set(calendar, shown: shown)) { couldNotSave = true }
        }
    }

    private func setAll(shown: Bool) {
        Task {
            if !(await upcoming.setAll(shown: shown)) { couldNotSave = true }
        }
    }

    private func setBirthdays(_ shown: Bool) {
        switched += 1
        Task {
            if !(await upcoming.setBirthdays(shown)) { couldNotSave = true }
        }
    }
}
