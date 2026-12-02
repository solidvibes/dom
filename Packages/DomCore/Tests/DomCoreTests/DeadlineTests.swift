@testable import DomCore
import Testing

struct DeadlineTests {
    let today = Day(year: 2026, month: 11, day: 29)!

    @Test func weeksAndDays() {
        let end = Day(year: 2027, month: 12, day: 31)!
        #expect(Deadline.lastDayToCancel(end: end, notice: FactPeriod(count: 6, unit: .week)) == Day(year: 2027, month: 11, day: 19))
        #expect(Deadline.lastDayToCancel(end: end, notice: FactPeriod(count: 10, unit: .day)) == Day(year: 2027, month: 12, day: 21))
        #expect(Deadline.lastDayToCancel(end: end, notice: FactPeriod(count: 1, unit: .year)) == Day(year: 2026, month: 12, day: 31))
    }

    @Test func reminderDayIsFourWeeksBeforeOrToday() {
        let deadline = Deadline(day: Day(year: 2027, month: 11, day: 30)!, title: "Last day to cancel Kestrel car insurance")
        #expect(deadline.reminderDay(today: today) == Day(year: 2027, month: 11, day: 2))
        #expect(deadline.reminderDay(today: Day(year: 2027, month: 11, day: 20)!) == Day(year: 2027, month: 11, day: 20))
        #expect(deadline.reminderDay(today: Day(year: 2027, month: 12, day: 1)!) == nil)
        #expect(deadline.reminderTitle == "Last day to cancel Kestrel car insurance: 30 Nov 2027")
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
