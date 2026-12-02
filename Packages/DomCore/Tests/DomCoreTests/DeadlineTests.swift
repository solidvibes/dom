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

    // MARK: Cards

    func card(_ body: String, title: String = "VW Golf · K-AB 1234", status: String = "current") -> Card {
        CardSample.card("---\ndom-card: 5f2c9e1a7b3d4e60\ndom-kind: car\n---\n# \(title)\nStatus: \(status)\n\n" + body)
    }

    @Test func slotDeadlinesAndTheirTitles() {
        let golf = card("## Insurance\nInsurer: Kestrel\nRuns until: 2027-12-31\nNotice period: 1 month\n## TÜV\nNext due: 2027-03-01\n## Breakdown cover\nRuns until: 2027-06-30\n")
        #expect(Deadline.next(card: golf, slot: golf.slot("insurance")!, today: today) == [
            "end": Deadline(day: Day(year: 2027, month: 11, day: 30)!, title: "Last day to cancel Kestrel insurance (VW Golf)"),
        ])
        #expect(Deadline.next(card: golf, slot: golf.slot("tuv")!, today: today)["nextDue"]?.title == "Book TÜV (VW Golf)")
        #expect(Deadline.next(card: golf, slot: golf.slot("breakdown")!, today: today)["end"]?.title == "Last day to cancel breakdown cover (VW Golf)")

        let me = card("## Passport\nExpires on: 2030-01-31\n## Vaccination · Tetanus\nWhat: Tetanus\nNext due: 2028-05-01\n", title: "Me")
        #expect(Deadline.next(card: me, slot: me.slot("passport")!, today: today)["expiresOn"]?.title == "Passport expires")
        #expect(Deadline.next(card: me, slot: me.slot("vaccination·tetanus")!, today: today)["nextDue"]?.title == "Book Tetanus vaccination")

        let home = card("## Electricity\nProvider: Lichtwerke\nMinimum term until: 2027-03-31\nNotice period: 6 weeks\n", title: "Lindenstr. 12")
        #expect(Deadline.next(card: home, slot: home.slot("electricity")!, today: today)["minimumTermUntil"]?.title
            == "Last day to cancel Lichtwerke electricity (Lindenstr. 12)")
    }

    @Test func noDeadlineForAPastCardAValueThatDoesntReadOrAnOwnSection() {
        let sold = card("## TÜV\nNext due: 2027-03-01\n", status: "sold 2023-06-30")
        #expect(Deadline.next(card: sold, slot: sold.slot("tuv")!, today: today).isEmpty)
        let vague = card("## TÜV\nNext due: spring\n## Parking\nNext due: 2027-03-01\n")
        #expect(Deadline.next(card: vague, slot: vague.slot("tuv")!, today: today).isEmpty)
        #expect(Deadline.next(card: vague, slot: vague.slot("own·parking")!, today: today).isEmpty)
    }

    @Test func twoDeadlinesInOneSection() {
        let golf = card("## Lease\nProvider: Kestrel Leasing\nRuns until: 2027-12-31\nNotice period: 3 months\nNext due: 2027-02-01\n")
        let section = CardSection("lease", "Lease", [
            FactField("provider", "Provider", .text),
            FactField("end", "Runs until", .day),
            FactField("noticePeriod", "Notice period", .period),
            FactField("nextDue", "Next due", .day),
        ], keyField: "provider", summary: [], deadlines: [.cancel(end: "end", notice: "noticePeriod"), .due("nextDue")], noun: "leasing")
        let slot = golf.slot("lease")!
        let deadlines = Deadline.next(card: golf, slot: CardSlot(id: slot.id, section: section, file: slot.file, sources: nil), today: today)
        #expect(deadlines == [
            "end": Deadline(day: Day(year: 2027, month: 9, day: 30)!, title: "Last day to cancel Kestrel Leasing leasing (VW Golf)"),
            "nextDue": Deadline(day: Day(year: 2027, month: 2, day: 1)!, title: "Book leasing (VW Golf)"),
        ])
    }
}
