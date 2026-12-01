import DomCore
import Foundation
import Testing

struct EventWriteRulesTests {
    private func traits(
        _ title: String = "Home", holdsEvents: Bool = true, allowsChanges: Bool = true, isSubscribed: Bool = false,
        isBirthdays: Bool = false
    ) -> CalendarTraits {
        CalendarTraits(
            title: title, holdsEvents: holdsEvents, allowsChanges: allowsChanges, isSubscribed: isSubscribed,
            isBirthdays: isBirthdays
        )
    }

    // MARK: writable calendars

    @Test func aPlainCalendarIsWritableInDom() {
        #expect(traits().isWritable(hiding: "Dom Test", writesOnlyTo: nil))
    }

    @Test func refusesCalendarsThatCantBeChanged() {
        #expect(!traits(allowsChanges: false).isWritable(hiding: "Dom Test", writesOnlyTo: nil))
        #expect(!traits(isSubscribed: true).isWritable(hiding: "Dom Test", writesOnlyTo: nil))
        #expect(!traits(isBirthdays: true).isWritable(hiding: "Dom Test", writesOnlyTo: nil))
        #expect(!traits(holdsEvents: false).isWritable(hiding: "Dom Test", writesOnlyTo: nil))
    }

    @Test func refusesTheOtherFlavorsCalendar() {
        #expect(!traits("Dom Test").isWritable(hiding: "Dom Test", writesOnlyTo: nil))
        #expect(!traits("Dom").isWritable(hiding: "Dom", writesOnlyTo: "Dom Test"))
    }

    @Test func domTestWritesOnlyToItsOwnCalendar() {
        #expect(traits("Dom Test").isWritable(hiding: "Dom", writesOnlyTo: "Dom Test"))
        #expect(!traits("Home").isWritable(hiding: "Dom", writesOnlyTo: "Dom Test"))
        #expect(!traits("Dom Test", allowsChanges: false).isWritable(hiding: "Dom", writesOnlyTo: "Dom Test"))
    }

    // MARK: read-only events

    @Test func readOnlyReasons() {
        #expect(EventReadOnly.reason(isLetter: false, calendarWritable: true, hasAttendees: false) == nil)
        #expect(EventReadOnly.reason(isLetter: true, calendarWritable: true, hasAttendees: false) == .letter)
        #expect(EventReadOnly.reason(isLetter: false, calendarWritable: false, hasAttendees: false) == .calendar)
        #expect(EventReadOnly.reason(isLetter: false, calendarWritable: true, hasAttendees: true) == .invitation)
    }

    @Test func letterThenCalendarThenInvitation() {
        #expect(EventReadOnly.reason(isLetter: true, calendarWritable: false, hasAttendees: true) == .letter)
        #expect(EventReadOnly.reason(isLetter: false, calendarWritable: false, hasAttendees: true) == .calendar)
    }

    @Test func aLetterLinkInTheURLAloneStillCounts() {
        let id = DocumentID(hex: String(repeating: "a", count: 64))!
        #expect(DocumentLinks.documentID(notes: nil, url: DomLink.url(for: id)) == id)
    }

    // MARK: save spans

    @Test func singleEventsSaveWithAnySpan() {
        #expect(EventSpanChoice.saveAllows(.thisEvent, isRepeating: false, repeatChanged: true, calendarChanged: true))
        #expect(EventSpanChoice.saveAllows(.futureEvents, isRepeating: false, repeatChanged: false, calendarChanged: false))
    }

    @Test func repeatingEventsRefuseThisEventOnlyWhenTheRepeatOrCalendarChanged() {
        #expect(EventSpanChoice.saveAllows(.thisEvent, isRepeating: true, repeatChanged: false, calendarChanged: false))
        #expect(!EventSpanChoice.saveAllows(.thisEvent, isRepeating: true, repeatChanged: true, calendarChanged: false))
        #expect(!EventSpanChoice.saveAllows(.thisEvent, isRepeating: true, repeatChanged: false, calendarChanged: true))
        #expect(EventSpanChoice.saveAllows(.futureEvents, isRepeating: true, repeatChanged: true, calendarChanged: true))
    }
}
