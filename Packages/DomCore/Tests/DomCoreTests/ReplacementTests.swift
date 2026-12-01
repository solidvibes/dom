@testable import DomCore
import Testing

struct ReplacementTests {
    typealias S = FactsSample
    let y2024 = Day(year: 2024, month: 11, day: 10)
    let y2025 = Day(year: 2025, month: 11, day: 10)
    let y2026 = Day(year: 2026, month: 11, day: 12)

    @Test func theNewestOlderLetterWithTheSameKey() {
        let older = S.letter(1, folder: "Car/Insurance", date: y2024, facts: S.insurance())
        let old = S.letter(2, folder: "Car/Insurance", date: y2025, facts: S.insurance(thing: "vw golf  K-AB1234"))
        let new = S.letter(3, folder: "Car/Insurance", date: y2026, facts: S.insurance())
        let otherCar = S.letter(4, folder: "Car/Insurance", date: y2025, facts: S.insurance(thing: "Fiat 500 · M-XY 1"))
        let library = [older, old, new, otherCar]
        #expect(Replacement.suggestion(for: new, among: library)?.id == old.id)
        #expect(Replacement.suggestion(for: older, among: library) == nil)
    }

    @Test func differentlyWordedCoversStillMatches() {
        let old = S.letter(1, folder: "Car/Insurance", date: y2025, facts: S.insurance(covers: "Kfz-Haftpflicht"))
        let new = S.letter(2, folder: "Inbox", date: y2026, facts: S.insurance(covers: "car liability"))
        #expect(Replacement.suggestion(for: new, among: [old, new])?.id == old.id)
    }

    @Test func tieBreakPicksTheSameCovers() {
        let liability = S.letter(1, folder: "Car/Insurance", date: y2025, facts: S.insurance(covers: "car"))
        let newer = S.letter(2, folder: "Car/Insurance", date: Day(year: 2025, month: 12, day: 1), facts: S.insurance(covers: "breakdown"))
        let new = S.letter(3, folder: "Inbox", date: y2026, facts: S.insurance(covers: "Car"))
        #expect(Replacement.suggestion(for: new, among: [liability, newer, new])?.id == liability.id)
    }

    @Test func noProviderNoMatch() {
        let old = S.letter(1, folder: "Car/Insurance", date: y2025, facts: S.insurance(insurer: nil))
        let new = S.letter(2, folder: "Car/Insurance", date: y2026, facts: S.insurance(insurer: nil))
        #expect(Replacement.suggestion(for: new, among: [old, new]) == nil)
    }

    @Test func keepsBothEitherWay() {
        let old = S.letter(1, folder: "Car/Insurance", date: y2025, facts: S.insurance())
        var new = S.letter(2, folder: "Car/Insurance", date: y2026, facts: S.insurance())
        new.keepsBoth = [old.id]
        #expect(Replacement.suggestion(for: new, among: [old, new]) == nil)
        var oldKeeping = old
        oldKeeping.keepsBoth = [new.id]
        new.keepsBoth = nil
        #expect(Replacement.suggestion(for: new, among: [oldKeeping, new]) == nil)
    }

    @Test func alreadyReplacedAndALetterThatReplacesGetNone() {
        let old = S.letter(1, folder: "Car/Insurance", date: y2025, facts: S.insurance())
        var other = S.letter(2, folder: "Inbox", date: Day(year: 2026, month: 1, day: 1), facts: S.insurance())
        other.replaces = old.id
        let new = S.letter(3, folder: "Car/Insurance", date: y2026, facts: S.insurance())
        #expect(Replacement.suggestion(for: new, among: [old, other, new])?.id == other.id)
        #expect(Replacement.suggestion(for: other, among: [old, other, new]) == nil)
    }

    @Test func chain() {
        let a = S.letter(1, folder: "Car/Insurance", date: Day(year: 2023, month: 11, day: 1), facts: S.insurance())
        var b = S.letter(2, folder: "Car/Insurance", date: y2024, facts: S.insurance())
        b.replaces = a.id
        var c = S.letter(3, folder: "Car/Insurance", date: y2025, facts: S.insurance())
        c.replaces = b.id
        let library = [a, b, c]
        #expect(Replacement.replacedBy(a.id, among: library)?.id == b.id)
        #expect(Replacement.replacedBy(b.id, among: library)?.id == c.id)
        #expect(library.filter { Replacement.isCurrent($0, among: library) }.map(\.id) == [c.id])
        let d = S.letter(4, folder: "Car/Insurance", date: y2026, facts: S.insurance())
        #expect(Replacement.suggestion(for: d, among: library + [d])?.id == c.id)
    }

    @Test func aReplacingLetterStillInInboxDoesntReplaceYet() {
        let old = S.letter(1, folder: "Car/Insurance", date: y2025, facts: S.insurance())
        var new = S.letter(2, folder: "Inbox", date: y2026, facts: S.insurance())
        new.replaces = old.id
        #expect(Replacement.replacedBy(old.id, among: [old, new]) == nil)
        #expect(Replacement.isCurrent(old, among: [old, new]))
        new.folder = "Car/Insurance"
        #expect(Replacement.replacedBy(old.id, among: [old, new])?.id == new.id)
        #expect(!Replacement.isCurrent(old, among: [old, new]))
    }
}
