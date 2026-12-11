import Foundation

/// A paper dated more than a year ago gets no to-do, To pay mark or appointment, unless it prints a deadline still
/// ahead. Pure, so the Mac's reader and the iPhone's early chips decide the same way.
public enum OldPaper {
    /// The letter's date. The model's date counts only when the text (or Vision's lines) prints it as a whole date
    /// with its year; else the first whole date printed; else `fallback` (the file's creation day). "17.12." alone
    /// never confirms a date. The iPhone passes `model: nil`.
    public static func letterDate(model: Day?, text: String, second: SecondReading?, fallback: Day) -> Day {
        let printed = LetterDates.days(in: text) + LetterDates.days(in: second?.vision ?? "")
        if let model, printed.contains(model) { return model }
        return printed.first ?? fallback
    }

    /// Dated before today minus one year.
    public static func isOld(_ letterDate: Day, today: Day) -> Bool {
        letterDate < today.adding(years: -1)
    }

    /// Whether the paper keeps its to-do: a deadline it prints is still ahead.
    public static func keepsDeadline(_ dueDate: Day?, today: Day) -> Bool {
        dueDate.map { $0 >= today } ?? false
    }
}

extension TextFindings {
    /// What an old paper still shows early: its labelled total and pay-by day only while that day is still ahead; no
    /// time to object (it is counted from the scan day, not printed).
    public func forOldPaper(today: Day) -> TextFindings {
        var findings = self
        findings.objectBy = nil
        if !OldPaper.keepsDeadline(payBy, today: today) {
            findings.total = nil
            findings.payBy = nil
        }
        return findings
    }
}
