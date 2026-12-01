import DomCore
import Testing

struct BirthdayTests {
    static func birthday(_ month: Int, _ day: Int, year: Int? = nil) -> Birthday {
        Birthday(contactID: "c", name: "Mia Example", month: month, day: day, year: year)
    }

    @Test func nextOccurrenceThisYearOrNext() {
        let today = Day(year: 2026, month: 11, day: 4)!
        #expect(Self.birthday(11, 4).nextOccurrence(from: today) == today)
        #expect(Self.birthday(11, 20).nextOccurrence(from: today) == Day(year: 2026, month: 11, day: 20))
        #expect(Self.birthday(1, 5).nextOccurrence(from: today) == Day(year: 2027, month: 1, day: 5))
        #expect(Self.birthday(11, 3).nextOccurrence(from: today) == Day(year: 2027, month: 11, day: 3))
    }

    @Test func leapDayFallsOnTwentyEighthInOtherYears() {
        let leapDay = Self.birthday(2, 29, year: 2000)
        #expect(leapDay.nextOccurrence(from: Day(year: 2027, month: 1, day: 10)!) == Day(year: 2027, month: 2, day: 28))
        #expect(leapDay.nextOccurrence(from: Day(year: 2027, month: 3, day: 1)!) == Day(year: 2028, month: 2, day: 29))
        #expect(leapDay.nextOccurrence(from: Day(year: 2028, month: 2, day: 29)!) == Day(year: 2028, month: 2, day: 29))
    }

    @Test func occurrencesInARange() {
        let range = Day(year: 2026, month: 11, day: 1)!...Day(year: 2028, month: 1, day: 31)!
        #expect(Self.birthday(11, 20).occurrences(in: range) == [Day(year: 2026, month: 11, day: 20)!, Day(year: 2027, month: 11, day: 20)!])
        #expect(Self.birthday(1, 5).occurrences(in: range) == [Day(year: 2027, month: 1, day: 5)!, Day(year: 2028, month: 1, day: 5)!])
        #expect(Self.birthday(10, 31).occurrences(in: range) == [Day(year: 2027, month: 10, day: 31)!])
    }

    @Test func leapDayOccurrences() {
        let range = Day(year: 2027, month: 2, day: 1)!...Day(year: 2028, month: 3, day: 1)!
        #expect(Self.birthday(2, 29).occurrences(in: range) == [Day(year: 2027, month: 2, day: 28)!, Day(year: 2028, month: 2, day: 29)!])
    }

    @Test func ageOnlyWhenTheYearIsKnown() {
        let occurrence = Day(year: 2026, month: 11, day: 20)!
        #expect(Self.birthday(11, 20, year: 1992).turns(on: occurrence) == 34)
        #expect(Self.birthday(11, 20).turns(on: occurrence) == nil)
    }

    @Test func initials() {
        #expect(Self.birthday(1, 1).initials == "ME")
        #expect(Birthday(contactID: "c", name: "Cher", month: 1, day: 1).initials == "C")
        #expect(Birthday(contactID: "c", name: "ada king lovelace", month: 1, day: 1).initials == "AK")
    }
}
