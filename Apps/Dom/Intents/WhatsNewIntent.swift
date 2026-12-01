import AppIntents
import DomCore
import Foundation

/// "What's new in Dom": how many letters are ready to file and the next Dom to-do, without opening the app.
struct WhatsNewIntent: AppIntent {
    static let title: LocalizedStringResource = "What's New"
    static let description = IntentDescription("Tells you how many letters are ready to file and your next to-do.")
    /// The next to-do can name a bill and its amount, so a locked device asks to be unlocked first.
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Dependency private var model: AppModel

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let flavor = Flavor.current
        guard model.access == .ready else {
            return .result(dialog: "Open \(flavor.appName) and choose your \(flavor.folderName) folder first.")
        }
        await model.refresh()
        guard model.load == .loaded, let library = model.library else {
            return .result(dialog: "\(flavor.appName) can't open your folder. Check that iCloud Drive is on.")
        }
        let reminders = await CalendarSource(
            domListName: flavor.toDoName, hiding: flavor.otherToDoName, writesOnlyTo: flavor.isTest ? flavor.toDoName : nil,
            choices: UpcomingChoices.read(in: library.folder)
        )
            .reminders(dueBefore: .now.addingTimeInterval(Double(UpcomingFeed.windowDays) * 86_400))
        let summary = Self.summary(ready: library.count(.ready), next: Self.next(of: reminders))
        return .result(dialog: "\(summary)")
    }

    /// The Dom reminder due first; undated ones come last. Reminders keeps whether it's done, so it is read live.
    static func next(of reminders: [ReminderItem]) -> ReminderItem? {
        reminders.filter(\.isInDomList).min { a, b in
            switch (a.dueDay, b.dueDay) {
            case let (a?, b?): a < b
            case (_?, nil): true
            case (nil, _): false
            }
        }
    }

    /// "3 letters ready to file. Next: Pay Lichtwerke €84.20 by 15 November."
    static func summary(ready: Int, next: ReminderItem?) -> String {
        let letters = switch ready {
        case 0: "No letters to file."
        case 1: "1 letter ready to file."
        default: "\(ready) letters ready to file."
        }
        guard let next else { return letters }
        guard let day = next.dueDay,
              let date = Calendar.current.date(from: DateComponents(year: day.year, month: day.month, day: day.day))
        else { return "\(letters) Next: \(next.title)." }
        return "\(letters) Next: \(next.title) by \(date.formatted(.dateTime.day().month(.wide)))."
    }
}
