import XCTest

/// Adding, editing and deleting events over the made-up calendar (`-DomCalendarFixture YES`, read only by Dom Test), whose
/// changes stay in memory: Dentist today in Home, Book club five days ago, "Open day" in the view-only Family calendar in
/// two days, and Yoga repeating weekly in four and eleven days. Each test first taps the view it needs and ends on List.
final class EventEditingTests: XCTestCase {
    private var folder: URL!
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        let fixture = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Fixture/Dom", directoryHint: .isDirectory)
        folder = FileManager.default.temporaryDirectory.appending(path: "DomFixture-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.copyItem(at: fixture, to: folder)
        app = XCUIApplication()
        app.launchArguments = [
            "-DomFolderPath", folder.path(percentEncoded: false), "-DomCalendarFixture", "YES",
            "-AppleLanguages", "(en-GB)", "-AppleLocale", "en_GB",
        ]
        app.launch()
        app.descendants(matching: .any)["Tabs"].buttons["Upcoming"].tap()
        XCTAssertTrue(app.navigationBars["Upcoming"].waitForExistence(timeout: 10))
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    func testAddingAnEventOnToday() {
        segment("Day").tap()
        XCTAssertTrue(element("Dentist").waitForExistence(timeout: 5))
        app.buttons["new-event"].tap()
        let title = app.textFields["Title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText("Haircut")
        app.navigationBars["New Event"].buttons["Add"].tap()
        XCTAssertTrue(element("Haircut").waitForExistence(timeout: 5))
        segment("List").tap()
    }

    func testAddIsOffWithoutATitle() {
        segment("Day").tap()
        app.buttons["new-event"].tap()
        XCTAssertTrue(app.navigationBars["New Event"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.navigationBars["New Event"].buttons["Add"].isEnabled)
        app.navigationBars["New Event"].buttons["Cancel"].tap()
        segment("List").tap()
    }

    func testEditingAnEvent() {
        segment("Day").tap()
        let dentist = element("Dentist")
        XCTAssertTrue(dentist.waitForExistence(timeout: 5))
        dentist.tap()
        XCTAssertTrue(app.navigationBars["Event"].waitForExistence(timeout: 5))
        XCTAssertTrue(element("Home").exists)
        app.navigationBars["Event"].buttons["Edit"].tap()
        let title = app.textFields["Title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText(" check-up")
        app.navigationBars["Edit Event"].buttons["Done"].tap()
        XCTAssertTrue(element("Dentist check-up").waitForExistence(timeout: 5))
        segment("List").tap()
    }

    func testDeletingAnEvent() {
        segment("Day").tap()
        XCTAssertTrue(element("Dentist").waitForExistence(timeout: 5))
        for _ in 0..<5 { app.buttons["Previous day"].tap() }
        let bookClub = element("Book club")
        XCTAssertTrue(bookClub.waitForExistence(timeout: 5))
        bookClub.tap()
        app.buttons["delete-event"].tap()
        dialogButton("Delete Event").tap()
        XCTAssertTrue(element("Nothing on this day.").waitForExistence(timeout: 5))
        segment("List").tap()
    }

    func testDeletingOneOccurrenceOfARepeatingEvent() {
        segment("Day").tap()
        XCTAssertTrue(element("Dentist").waitForExistence(timeout: 5))
        for _ in 0..<4 { app.buttons["Next day"].tap() }
        let yoga = element("Yoga")
        XCTAssertTrue(yoga.waitForExistence(timeout: 5))
        yoga.tap()
        app.buttons["delete-event"].tap()
        XCTAssertTrue(dialogButton("Delete All Future Events").waitForExistence(timeout: 5))
        dialogButton("Delete This Event Only").tap()
        XCTAssertTrue(element("Nothing on this day.").waitForExistence(timeout: 5))
        for _ in 0..<7 { app.buttons["Next day"].tap() }
        XCTAssertTrue(element("Yoga").waitForExistence(timeout: 5))
        segment("List").tap()
    }

    func testAReadOnlyEventSaysWhy() {
        segment("Day").tap()
        XCTAssertTrue(element("Dentist").waitForExistence(timeout: 5))
        for _ in 0..<2 { app.buttons["Next day"].tap() }
        let openDay = element("Open day")
        XCTAssertTrue(openDay.waitForExistence(timeout: 5))
        openDay.tap()
        XCTAssertTrue(element("This calendar can't be changed.").waitForExistence(timeout: 5))
        XCTAssertFalse(app.navigationBars["Event"].buttons["Edit"].exists)
        XCTAssertFalse(app.buttons["delete-event"].exists)
        app.navigationBars["Event"].buttons["Done"].tap()
        segment("List").tap()
    }

    func testLongPressingADayInMonthAddsAnEvent() {
        segment("Month").tap()
        let today = app.buttons.matching(identifier: "day-cell").matching(NSPredicate(format: "label BEGINSWITH %@", "Today,")).firstMatch
        XCTAssertTrue(today.waitForExistence(timeout: 5))
        today.press(forDuration: 1)
        app.buttons.matching(NSPredicate(format: "label == %@ AND identifier != %@", "New Event", "new-event")).firstMatch.tap()
        XCTAssertTrue(app.navigationBars["New Event"].waitForExistence(timeout: 5))
        XCTAssertTrue(element(Self.pickerDate(daysFromToday: 0)).exists)
        app.navigationBars["New Event"].buttons["Cancel"].tap()
        segment("List").tap()
    }

    private func segment(_ name: String) -> XCUIElement {
        app.segmentedControls.buttons[name]
    }

    private func element(_ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    /// The dialog's button, not the Delete Event button that opened it.
    private func dialogButton(_ label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@ AND identifier != %@", label, "delete-event")).firstMatch
    }

    /// A compact date picker's date in British English: "29 Nov 2026".
    private static func pickerDate(daysFromToday offset: Int) -> String {
        let calendar = Calendar(identifier: .gregorian)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_GB")
        formatter.calendar = calendar
        formatter.dateFormat = "d MMM y"
        return formatter.string(from: calendar.date(byAdding: .day, value: offset, to: .now)!)
    }
}
