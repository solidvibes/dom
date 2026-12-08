import Foundation

/// What the doors' conditions alone say, without any letter, pure: a door that never fires because a door ranked
/// before it at its level fits every letter it fits, and a door that never fits because every door of a folder above
/// it excludes it.
public enum DoorLogic {
    /// Why a folder above lets no letter in that this door fits: its door asks for another payment, or an amount
    /// that can't be this door's.
    public enum Exclusion: Equatable, Sendable {
        case payment(SortingRule.Payment)
        case amount(SortingRule.AmountBound)
    }

    /// A rival ranked before `door` at its level that fits every letter `door` fits. Rivals are at one level and lead
    /// to different folders, as for an overlap; card doors are left out, since they fit by the card's link.
    public static func shadow(of door: SortingRule, among doors: [SortingRule]) -> SortingRule? {
        guard !door.isCardDoor else { return nil }
        let level = key(levelParent(of: door, among: doors))
        return doors.filter { other in
            other.id != door.id && !other.isCardDoor && key(other.folder) != key(door.folder)
                && key(levelParent(of: other, among: doors)) == level && SortingRule.ranks(other, before: door)
        }
        .sorted(by: SortingRule.ranks)
        .first { implies(door.when, $0.when) }
    }

    /// The nearest folder above `door` whose doors all exclude it, with the exclusion when it has one door.
    public static func contradiction(of door: SortingRule, among doors: [SortingRule]) -> (folder: FolderPath, exclusion: Exclusion?)? {
        guard !door.isCardDoor else { return nil }
        for depth in stride(from: door.folder.depth - 1, through: 1, by: -1) {
            let above = door.folder.prefix(depth)
            let own = doors.filter { $0.folder.depth == depth && key($0.folder) == key(above) }
            guard !own.isEmpty else { continue }
            let exclusions = own.map { exclusion(of: door.when, by: $0.when) }
            guard exclusions.allSatisfy({ $0 != nil }) else { continue }
            return (above, own.count == 1 ? exclusions[0] : nil)
        }
        return nil
    }

    /// The deepest folder above the door that has doors of its own: the level the door is tried at. `nil` is the top.
    static func levelParent(of door: SortingRule, among doors: [SortingRule]) -> FolderPath? {
        stride(from: door.folder.depth - 1, through: 1, by: -1).lazy.map { door.folder.prefix($0) }.first { folder in
            doors.contains { $0.folder.depth == folder.depth && key($0.folder) == key(folder) }
        }
    }

    /// Every letter that fits `narrow` fits `wide`: each of `wide`'s conditions follows from one of `narrow`'s. A text
    /// run inside a longer run, the same number, an amount bound inside the other, the same payment.
    static func implies(_ narrow: SortingRule.Conditions, _ wide: SortingRule.Conditions) -> Bool {
        guard wide.count > 0 else { return false }
        func contained(_ wide: String?, _ narrow: String?) -> Bool {
            guard let wide else { return true }
            guard let narrow else { return false }
            return SortingRule.run(wide, in: narrow)
        }
        let addressee = wide.addressee.map { wide in
            narrow.addressee.map { SortingRule.run(LegalForm.strip(wide), in: LegalForm.strip($0)) } ?? false
        } ?? true
        let number = wide.number.map { wide in
            narrow.number.map { AccountNumbers.normalised($0) == AccountNumbers.normalised(wide) } ?? false
        } ?? true
        let amount = wide.amount.map { wide in narrow.amount.map { inside($0, wide) } ?? false } ?? true
        let payment = wide.payment.map { $0 == narrow.payment } ?? true
        return contained(wide.words, narrow.words) && contained(wide.sender, narrow.sender) && contained(wide.type, narrow.type)
            && addressee && number && amount && payment
    }

    /// Every amount past `narrow` is past `wide` too.
    private static func inside(_ narrow: SortingRule.AmountBound, _ wide: SortingRule.AmountBound) -> Bool {
        guard narrow.side == wide.side, sameCurrency(narrow, wide) else { return false }
        return narrow.side == .over ? narrow.amount.minor >= wide.amount.minor : narrow.amount.minor <= wide.amount.minor
    }

    /// Why no letter fits both: payments that differ, or amounts that can't meet (another currency, or no cent between).
    private static func exclusion(of door: SortingRule.Conditions, by parent: SortingRule.Conditions) -> Exclusion? {
        if let mine = door.payment, let theirs = parent.payment, mine != theirs { return .payment(theirs) }
        if let mine = door.amount, let theirs = parent.amount {
            guard sameCurrency(mine, theirs) else { return .amount(theirs) }
            guard mine.side != theirs.side else { return nil }
            let (over, under) = mine.side == .over ? (mine, theirs) : (theirs, mine)
            if under.amount.minor <= over.amount.minor + 1 { return .amount(theirs) }
        }
        return nil
    }

    private static func sameCurrency(_ a: SortingRule.AmountBound, _ b: SortingRule.AmountBound) -> Bool {
        a.amount.currency.caseInsensitiveCompare(b.amount.currency) == .orderedSame
    }

    private static func key(_ folder: FolderPath?) -> String {
        folder?.path.lowercased() ?? ""
    }
}
