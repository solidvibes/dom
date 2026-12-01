@testable import DomCore
import Testing

struct DeadlineTests {
    let today = Day(year: 2026, month: 11, day: 29)!

    @Test func lastDayToCancelIsTheEndMinusTheNotice() {
        let facts = FactsSample.insurance(end: Day(year: 2027, month: 12, day: 31), notice: FactPeriod(count: 3, unit: .month))
        #expect(Deadline.next(for: facts, today: today) == Deadline(day: Day(year: 2027, month: 9, day: 30)!, title: "Last day to cancel Kestrel car insurance"))
    }

    @Test func withoutANoticeItIsTheEnd() {
        let facts = FactsSample.insurance(end: Day(year: 2027, month: 12, day: 31), notice: nil)
        #expect(Deadline.next(for: facts, today: today)?.day == Day(year: 2027, month: 12, day: 31))
    }

    @Test func weeksAndDays() {
        let end = Day(year: 2027, month: 12, day: 31)!
        #expect(Deadline.lastDayToCancel(end: end, notice: FactPeriod(count: 6, unit: .week)) == Day(year: 2027, month: 11, day: 19))
        #expect(Deadline.lastDayToCancel(end: end, notice: FactPeriod(count: 10, unit: .day)) == Day(year: 2027, month: 12, day: 21))
        #expect(Deadline.lastDayToCancel(end: end, notice: FactPeriod(count: 1, unit: .year)) == Day(year: 2026, month: 12, day: 31))
    }

    @Test func rollsForwardOneAndTwoYears() {
        let oneYear = FactsSample.insurance(end: Day(year: 2025, month: 12, day: 31), notice: FactPeriod(count: 1, unit: .month))
        #expect(Deadline.next(for: oneYear, today: today)?.day == Day(year: 2026, month: 11, day: 30))
        let twoYears = FactsSample.insurance(end: Day(year: 2024, month: 12, day: 31), notice: FactPeriod(count: 1, unit: .month))
        #expect(Deadline.next(for: twoYears, today: today)?.day == Day(year: 2026, month: 11, day: 30))
    }

    @Test func threeYearsPastTheEndIsNil() {
        let facts = FactsSample.insurance(end: Day(year: 2023, month: 12, day: 31), notice: FactPeriod(count: 1, unit: .month))
        #expect(Deadline.next(for: facts, today: today) == nil)
    }

    @Test func contract() {
        var facts = Facts(kind: .contract)
        facts["provider"] = .text("Stadtwerke Köln")
        facts["what"] = .text("electricity")
        facts["minimumTermUntil"] = .day(Day(year: 2027, month: 3, day: 31)!)
        facts["noticePeriod"] = .period(FactPeriod(count: 2, unit: .week))
        #expect(Deadline.next(for: facts, today: today) == Deadline(day: Day(year: 2027, month: 3, day: 17)!, title: "Last day to cancel Stadtwerke Köln electricity"))
    }

    @Test func checkDueAndExpiresDontRoll() {
        var check = Facts(kind: .checkDue)
        check["what"] = .text("TÜV")
        check["nextDue"] = .day(Day(year: 2036, month: 3, day: 1)!)
        #expect(Deadline.next(for: check, today: today) == Deadline(day: Day(year: 2036, month: 3, day: 1)!, title: "Book TÜV"))
        check["nextDue"] = .day(Day(year: 2026, month: 11, day: 28)!)
        #expect(Deadline.next(for: check, today: today) == nil)

        var expires = Facts(kind: .expires)
        expires["what"] = .text("Passport")
        expires["expiresOn"] = .day(today)
        #expect(Deadline.next(for: expires, today: today) == Deadline(day: today, title: "Passport expires"))
        expires["expiresOn"] = .day(Day(year: 2025, month: 1, day: 1)!)
        #expect(Deadline.next(for: expires, today: today) == nil)
    }

    @Test func leaseAndVehicleHaveNone() {
        var lease = Facts(kind: .lease)
        lease["noticePeriod"] = .period(FactPeriod(count: 3, unit: .month))
        lease["start"] = .day(Day(year: 2020, month: 1, day: 1)!)
        #expect(Deadline.next(for: lease, today: today) == nil)
        var vehicle = Facts(kind: .vehicle)
        vehicle["firstRegistration"] = .day(Day(year: 2027, month: 1, day: 1)!)
        #expect(Deadline.next(for: vehicle, today: today) == nil)
    }

    @Test func reminderDayIsFourWeeksBeforeOrToday() {
        let deadline = Deadline(day: Day(year: 2027, month: 11, day: 30)!, title: "Last day to cancel Kestrel car insurance")
        #expect(deadline.reminderDay(today: today) == Day(year: 2027, month: 11, day: 2))
        #expect(deadline.reminderDay(today: Day(year: 2027, month: 11, day: 20)!) == Day(year: 2027, month: 11, day: 20))
        #expect(deadline.reminderDay(today: Day(year: 2027, month: 12, day: 1)!) == nil)
        #expect(deadline.reminderTitle == "Last day to cancel Kestrel car insurance: 30 Nov 2027")
    }

    @Test func titlesWithoutNames() {
        let noNames = FactsSample.insurance(insurer: nil, covers: nil)
        #expect(Deadline.next(for: noNames, today: today)?.title == "Last day to cancel insurance")
        let covers = FactsSample.insurance(covers: "Home contents insurance")
        #expect(Deadline.next(for: covers, today: today)?.title == "Last day to cancel Kestrel Home contents insurance")
    }
}
