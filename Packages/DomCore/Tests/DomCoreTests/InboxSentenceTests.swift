import DomCore
import Testing

struct InboxSentenceTests {
    @Test func greetingsByHour() {
        #expect(InboxSentence.greeting(hour: 4) == "Good evening.")
        #expect(InboxSentence.greeting(hour: 5) == "Good morning.")
        #expect(InboxSentence.greeting(hour: 11) == "Good morning.")
        #expect(InboxSentence.greeting(hour: 12) == "Good afternoon.")
        #expect(InboxSentence.greeting(hour: 17) == "Good afternoon.")
        #expect(InboxSentence.greeting(hour: 18) == "Good evening.")
        #expect(InboxSentence.greeting(hour: 0) == "Good evening.")
    }

    @Test func readySingularAndPlural() {
        #expect(InboxSentence.text(ready: 1, needsLook: 0, beingRead: 0, hour: 20) == "Good evening. 1 letter is ready to file.")
        #expect(InboxSentence.text(ready: 2, needsLook: 0, beingRead: 3, hour: 20) == "Good evening. 2 letters are ready to file.")
    }

    @Test func readyAndNeedsLook() {
        #expect(InboxSentence.text(ready: 2, needsLook: 1, beingRead: 0, hour: 20) == "Good evening. 2 letters are ready to file, 1 needs a look.")
        #expect(InboxSentence.text(ready: 1, needsLook: 2, beingRead: 0, hour: 9) == "Good morning. 1 letter is ready to file, 2 need a look.")
    }

    @Test func needsLookOnly() {
        #expect(InboxSentence.text(ready: 0, needsLook: 1, beingRead: 1, hour: 13) == "Good afternoon. 1 letter needs a look.")
        #expect(InboxSentence.text(ready: 0, needsLook: 3, beingRead: 0, hour: 13) == "Good afternoon. 3 letters need a look.")
    }

    @Test func beingReadOnly() {
        #expect(InboxSentence.text(ready: 0, needsLook: 0, beingRead: 1, hour: 8) == "Good morning. Nothing to file yet. 1 letter is being read.")
        #expect(InboxSentence.text(ready: 0, needsLook: 0, beingRead: 2, hour: 8) == "Good morning. Nothing to file yet. 2 letters are being read.")
    }

    @Test func emptyInboxHasNoSentence() {
        #expect(InboxSentence.text(ready: 0, needsLook: 0, beingRead: 0, hour: 8) == nil)
    }
}
