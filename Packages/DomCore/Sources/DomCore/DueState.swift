/// Where a letter's due date stands today. "Has a reminder" means the details hold a reminder ID;
/// Dom keeps no copy of the reminder's own state.
public enum DueState: Equatable, Sendable {
    case none
    case upcoming
    case pastWithReminder
    case past

    /// Today counts as upcoming: the date has not passed yet.
    public static func of(due: Day?, today: Day, hasReminder: Bool) -> DueState {
        guard let due else { return .none }
        if due >= today { return .upcoming }
        return hasReminder ? .pastWithReminder : .past
    }

    public static func of(_ details: DocumentDetails, today: Day) -> DueState {
        of(due: details.dueDate, today: today, hasReminder: details.reminder != nil)
    }

    /// "This date has passed, so Dom made no reminder": a to-do, no reminder, not turned off, due before today.
    public static func showsPastLine(details: DocumentDetails, today: Day) -> Bool {
        guard details.toDo != nil, details.reminderOff != true else { return false }
        return of(details, today: today) == .past
    }
}
