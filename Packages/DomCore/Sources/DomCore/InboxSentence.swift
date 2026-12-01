/// The sentence under Inbox's title: a greeting by the local hour, then what is waiting.
/// "Good evening. 2 letters are ready to file, 1 needs a look." `nil` when Inbox is empty ("All sorted." instead).
public enum InboxSentence {
    public static func text(ready: Int, needsLook: Int, beingRead: Int, hour: Int) -> String? {
        guard ready + needsLook + beingRead > 0 else { return nil }
        return "\(greeting(hour: hour)) \(counts(ready: ready, needsLook: needsLook, beingRead: beingRead))"
    }

    /// Good morning 5–12, Good afternoon 12–18, Good evening otherwise.
    public static func greeting(hour: Int) -> String {
        switch hour {
        case 5..<12: "Good morning."
        case 12..<18: "Good afternoon."
        default: "Good evening."
        }
    }

    private static func counts(ready: Int, needsLook: Int, beingRead: Int) -> String {
        let look = needsLook == 1 ? "1 needs a look" : "\(needsLook) need a look"
        if ready > 0 {
            let start = ready == 1 ? "1 letter is ready to file" : "\(ready) letters are ready to file"
            return needsLook > 0 ? "\(start), \(look)." : "\(start)."
        }
        if needsLook > 0 {
            return needsLook == 1 ? "1 letter needs a look." : "\(needsLook) letters need a look."
        }
        return beingRead == 1 ? "Nothing to file yet. 1 letter is being read." : "Nothing to file yet. \(beingRead) letters are being read."
    }
}
