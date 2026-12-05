@testable import DomCore
import Foundation
import Testing

struct LetterTimesTests {
    static let day = Day(year: 2026, month: 12, day: 9)!
    static let eight = TimeOfDay(hour: 8, minute: 0)!
    static let noon = TimeOfDay(hour: 12, minute: 0)!

    static func mentions(_ text: String, start: TimeOfDay = eight, end: TimeOfDay = noon) -> Bool {
        LetterTimes.mentions(start: start, end: end, near: day, in: text)
    }

    @Test(arguments: [
        "Am 9.12.2026 von 8:00 bis 12:00",
        "Mittwoch, 09.12.2026, 08:00 – 12:00 Uhr",
        "Termin: 9.12.2026, 8.00 Uhr bis 12.00 Uhr",
        "Termin: 9.12.2026, 8.00–12.00 Uhr",
        "Termin am 9.12.2026 um 8 Uhr, Ende 12 Uhr",
        "Mi 9.12., 8–12 Uhr",
        "Mi 9.12., 8-12 Uhr",
        "am 9. Dezember 2026 von 8 bis 12 Uhr",
        "am 9.12.2026 zwischen 8 und 12 Uhr",
        "On December 9, 2026 from 8am to 12pm",
        "On 9 December 2026, 8:00 am to 12:00 pm",
    ])
    func formsAreFound(text: String) {
        #expect(Self.mentions(text))
    }

    @Test func afternoonTimesInTwelveHours() {
        let two = TimeOfDay(hour: 14, minute: 0)!
        let four = TimeOfDay(hour: 16, minute: 30)!
        #expect(Self.mentions("Wednesday, December 9, 2026: 2 pm to 4:30 pm", start: two, end: four))
        #expect(!Self.mentions("Wednesday, December 9, 2026: 2 pm to 4:30 pm", start: TimeOfDay(hour: 2, minute: 0)!, end: four))
    }

    @Test func eightAloneIsNotATime() {
        #expect(!Self.mentions("Der Schornsteinfeger kommt am 9.12.2026 ab 8, bis 12 Uhr"))
        #expect(LetterTimes.times(in: "am 9.12. ab 8") == [])
    }

    @Test func bothTimesMustBePrinted() {
        #expect(!Self.mentions("Am 9.12.2026 um 8 Uhr"))
        #expect(!Self.mentions("Am 9.12.2026 von 8 bis 11 Uhr"))
    }

    @Test func timesOnAnotherLineCountNot() {
        #expect(!Self.mentions("Termin am 9.12.2026\nBitte beachten.\n\nUnser Team arbeitet von 8 bis 12 Uhr"))
        #expect(!Self.mentions("Termin am 10.12.2026, 8–12 Uhr"))
    }

    @Test func aSentenceAcrossLinesCounts() {
        #expect(Self.mentions("Der Schornsteinfeger kommt am Mittwoch, 9.12.2026,\nzwischen 8 und 12 Uhr."))
        #expect(!Self.mentions("Der Schornsteinfeger kommt am Mittwoch, 9.12.2026. Bitte lüften Sie.\nWir sind von 8 bis 12 Uhr da."))
        #expect(!Self.mentions("Der Schornsteinfeger kommt am 9.12.2026.\nWir sind von 8 bis 12 Uhr im Haus."))
        #expect(Self.mentions("Mi 9.12. zwischen 8 und 12 Uhr"))
    }

    @Test(arguments: [
        "Fällig am 09.12.2026 · Servicezeiten Mo–Fr 8–12 Uhr",
        "Sprechzeiten am 9.12.2026: 8–12 Uhr",
        "Öffnungszeiten 9.12.2026 8:00–12:00",
        "Am 9.12.2026 sind wir von 8 bis 12 Uhr erreichbar",
        "Opening hours on December 9, 2026: 8am to 12pm",
        "Office hours December 9, 2026, 8:00 to 12:00",
    ])
    func serviceHoursLinesNeverCount(text: String) {
        #expect(!Self.mentions(text))
    }

    @Test func aServiceHoursLineDoesNotJoinTheDatesSentence() {
        #expect(!Self.mentions("Bitte zahlen Sie bis 09.12.2026\nServicezeiten Mo–Fr 8–12 Uhr"))
    }

    @Test func timesThatAreNotTimes() {
        #expect(LetterTimes.times(in: "25:00 Uhr, 8:61, 9.12.2026, 30 Uhr") == [])
        #expect(LetterTimes.times(in: "12 am") == [TimeOfDay(hour: 0, minute: 0)!])
    }

    @Test func timeOfDayReadsOnlyHoursAndMinutes() {
        #expect(TimeOfDay(string: "08:00") == Self.eight)
        #expect(TimeOfDay(string: "8:00") == nil)
        #expect(TimeOfDay(string: "24:00") == nil)
        #expect(TimeOfDay(string: "08:60") == nil)
        #expect(TimeOfDay(string: "08-00") == nil)
        #expect(Self.eight.description == "08:00")
        #expect(Self.eight.shown == "8:00")
    }

    // MARK: Two readings

    @Test func visionLinesFillAGapAndRunnerUpsNeverCount() {
        let own = "Der Schornsteinfeger kommt am 9.12.2026"
        let line = "Mi 9.12., 8–12 Uhr"
        #expect(TextFindings.mentions(start: Self.eight, end: Self.noon, near: Self.day, in: own, second: SecondReading(vision: line)))
        #expect(!TextFindings.mentions(start: Self.eight, end: Self.noon, near: Self.day, in: own, second: SecondReading(runnerUps: [line])))
        #expect(!TextFindings.mentions(start: Self.eight, end: Self.noon, near: Self.day, in: own, second: nil))
    }
}
