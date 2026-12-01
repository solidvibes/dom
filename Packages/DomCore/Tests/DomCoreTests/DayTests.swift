@testable import DomCore
import Testing

struct DayTests {
    @Test func addingMonthsClampsToTheMonthsEnd() {
        #expect(Day(year: 2027, month: 1, day: 31)!.adding(months: 1) == Day(year: 2027, month: 2, day: 28))
        #expect(Day(year: 2028, month: 2, day: 29)!.adding(months: -12) == Day(year: 2027, month: 2, day: 28))
        #expect(Day(year: 2027, month: 12, day: 31)!.adding(months: -1) == Day(year: 2027, month: 11, day: 30))
        #expect(Day(year: 2027, month: 12, day: 31)!.adding(months: -3) == Day(year: 2027, month: 9, day: 30))
    }

    @Test func text() {
        #expect(Day(year: 2027, month: 11, day: 30)!.text == "30 Nov 2027")
        #expect(Day(year: 2036, month: 3, day: 1)!.text == "1 Mar 2036")
    }
}
