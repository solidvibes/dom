import DomCore
import Foundation
import Testing

struct UpcomingChoicesTests {
    static let home = UpcomingCalendar(kind: .events, title: "Home", account: "iCloud")
    static let shopping = UpcomingCalendar(kind: .reminders, title: "Shopping", account: "iCloud")
    static let holidays = UpcomingCalendar(kind: .events, title: "Holidays in Germany", account: "Other")
    static let feiertage = UpcomingCalendar(kind: .events, title: "Feiertage in Deutschland", account: "Other")
    static let football = UpcomingCalendar(kind: .events, title: "Bayern", account: "Other", isSubscribed: true)
    static let birthdays = UpcomingCalendar(kind: .events, title: "Birthdays", account: "Other", isBirthdays: true)

    static func shows(_ choices: UpcomingChoices, _ calendar: UpcomingCalendar, dom: String = "Dom") -> Bool {
        choices.shows(calendar, domName: dom, otherName: dom == "Dom" ? "Dom Test" : "Dom")
    }

    @Test func newCalendarsShowExceptHolidaysSubscribedAndBirthdays() {
        let choices = UpcomingChoices()
        #expect(Self.shows(choices, Self.home))
        #expect(Self.shows(choices, Self.shopping))
        #expect(!Self.shows(choices, Self.holidays))
        #expect(!Self.shows(choices, Self.feiertage))
        #expect(!Self.shows(choices, Self.football))
        #expect(!Self.shows(choices, Self.birthdays))
        #expect(choices.birthdays)
    }

    @Test func aChoiceWinsOverTheDefault() {
        var choices = UpcomingChoices()
        choices.set(Self.home, shown: false)
        choices.set(Self.holidays, shown: true)
        #expect(!Self.shows(choices, Self.home))
        #expect(Self.shows(choices, Self.holidays))

        choices.set(Self.home, shown: true)
        #expect(Self.shows(choices, Self.home))
        #expect(choices.hidden.isEmpty)
        #expect(choices.shown == [Self.holidays.id, Self.home.id].sorted())
    }

    @Test func ownDomListAlwaysShowsAndTheOtherFlavorsNever() {
        var choices = UpcomingChoices()
        let domList = UpcomingCalendar(kind: .reminders, title: "Dom", account: "iCloud")
        let testList = UpcomingCalendar(kind: .reminders, title: "Dom Test", account: "iCloud")
        choices.set(domList, shown: false)
        choices.set(testList, shown: true)
        #expect(Self.shows(choices, domList))
        #expect(!Self.shows(choices, testList))
        #expect(Self.shows(choices, testList, dom: "Dom Test"))
        #expect(!Self.shows(choices, domList, dom: "Dom Test"))
    }

    @Test func aCalendarAndAListWithTheSameNameAreChosenApart() {
        var choices = UpcomingChoices()
        let homeList = UpcomingCalendar(kind: .reminders, title: "Home", account: "iCloud")
        choices.set(Self.home, shown: false)
        #expect(!Self.shows(choices, Self.home))
        #expect(Self.shows(choices, homeList))
    }

    @Test func savedChoicesReadBackAndAMissingFileGivesDefaults() throws {
        let temp = try TempFolder()
        let folder = DomFolder(root: temp.url)
        #expect(UpcomingChoices.read(in: folder) == UpcomingChoices())

        var choices = UpcomingChoices()
        choices.set(Self.home, shown: false)
        choices.set(Self.holidays, shown: true)
        choices.birthdays = false
        try choices.write(in: folder)
        try choices.write(in: folder)
        #expect(UpcomingChoices.read(in: folder) == choices)

        let json = try JSONDecoder().decode([String: JSONValue].self, from: Data(contentsOf: folder.upcomingChoicesURL))
        #expect(json["schema"] == .integer(1))
        #expect(json["birthdays"] == .bool(false))
    }

    @Test func aBrokenFileGivesDefaults() throws {
        let temp = try TempFolder()
        let folder = DomFolder(root: temp.url)
        try FileManager.default.createDirectory(at: folder.dataFolder, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: folder.upcomingChoicesURL)
        #expect(UpcomingChoices.read(in: folder) == UpcomingChoices())
    }
}
