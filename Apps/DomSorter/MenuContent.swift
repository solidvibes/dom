import DomSorting
import SwiftUI

struct MenuContent: View {
    let model: SorterModel
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        if Flavor.current == .test {
            Text("TEST: \(Flavor.current.appName)")
        }
        Text(model.activity.words)

        if !model.needsLook.isEmpty {
            Menu("Needs a look (\(model.needsLook.count))") {
                ForEach(model.needsLook) { item in
                    Button("\(item.url.lastPathComponent): \(item.cause.words)") {
                        model.revealInFinder(item.url)
                    }
                    .accessibilityHint("Shows the file in Finder")
                }
            }
        }

        if !model.access.reminders || !model.access.calendar {
            Divider()
            if !model.access.reminders {
                Text("Reminders access is off, so no to-dos are made.")
                Button("Open Privacy Settings for Reminders…") { model.openPrivacySettings(.reminders) }
            }
            if !model.access.calendar {
                Text("Calendar access is off, so no due dates are added.")
                Button("Open Privacy Settings for Calendar…") { model.openPrivacySettings(.calendars) }
            }
        }

        if model.noReminderAccount || model.noCalendarAccount {
            Divider()
            if model.noReminderAccount {
                Text("No account on this Mac takes reminders, so the \(Flavor.current.toDoName) list can't be made.")
            }
            if model.noCalendarAccount {
                Text("No account on this Mac takes events, so the \(Flavor.current.toDoName) calendar can't be made.")
            }
            Text("Turn on \(model.noReminderAccount && model.noCalendarAccount ? "Reminders and Calendars" : model.noReminderAccount ? "Reminders" : "Calendars") for iCloud in System Settings.")
        }

        Divider()
        Button("Open Inbox in Finder") { model.openInbox() }
        Button(model.isPaused ? "Resume sorting" : "Pause sorting") { model.togglePause() }
        Button("Settings…") {
            NSApp.activate()
            openSettings()
        }
        .keyboardShortcut(",")
        Divider()
        Button("Quit \(Flavor.current.appName)") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }
}
