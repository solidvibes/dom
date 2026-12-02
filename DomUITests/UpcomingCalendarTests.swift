import XCTest

/// Upcoming's List · Day · Week · Month switch over the made-up calendar (`-DomCalendarFixture YES`, read only by Dom Test), around the
/// real today: Dentist and a Dom to-do today, Car service overdue from two days ago (linked to the VW Golf's Insurance), Book club five days ago, Team lunch tomorrow
/// (more in `EventEditingTests`).
/// The saved view outlives a test, so each test first taps the view it needs and ends on List.
final class UpcomingCalendarTests: XCTestCase {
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
        openUpcoming()
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    func testDayShowsTodayWithOverdueFirst() {
        segment("Day").tap()
        XCTAssertTrue(app.staticTexts[Self.title(daysFromToday: 0)].waitForExistence(timeout: 5))
        XCTAssertTrue(element("Dentist").waitForExistence(timeout: 5))
        XCTAssertTrue(element("Overdue, 1").exists)
        XCTAssertTrue(element("Car service").exists)
        segment("List").tap()
    }

    func testDayMovesForwardAndBack() {
        segment("Day").tap()
        XCTAssertTrue(element("Dentist").waitForExistence(timeout: 5))
        app.buttons["Next day"].tap()
        XCTAssertTrue(app.staticTexts[Self.title(daysFromToday: 1)].waitForExistence(timeout: 5))
        XCTAssertTrue(element("Team lunch").waitForExistence(timeout: 5))
        app.buttons["Today"].tap()
        XCTAssertTrue(element("Dentist").waitForExistence(timeout: 5))
        for _ in 0..<5 { app.buttons["Previous day"].tap() }
        XCTAssertTrue(app.staticTexts[Self.title(daysFromToday: -5)].waitForExistence(timeout: 5))
        XCTAssertTrue(element("Book club").waitForExistence(timeout: 5))
        segment("List").tap()
    }

    func testTheViewIsRememberedAfterARelaunch() {
        segment("Day").tap()
        XCTAssertTrue(element("Dentist").waitForExistence(timeout: 5))
        app.terminate()
        app.launch()
        openUpcoming()
        XCTAssertTrue(segment("Day").isSelected)
        XCTAssertTrue(app.staticTexts[Self.title(daysFromToday: 0)].waitForExistence(timeout: 5))
        segment("List").tap()
        XCTAssertTrue(element("Team lunch").waitForExistence(timeout: 5))
    }

    func testWeekShowsSevenDaysAndTodaysThings() {
        segment("Week").tap()
        XCTAssertTrue(element("Dentist").waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(identifier: "day-cell").count, 7)
        segment("List").tap()
    }

    func testTappingADayOpensItAndBackReturnsToWeek() {
        segment("Week").tap()
        let todayCell = cell(startingWith: "Today,")
        XCTAssertTrue(todayCell.waitForExistence(timeout: 5))
        todayCell.tap()
        XCTAssertTrue(app.navigationBars["Day"].waitForExistence(timeout: 5))
        XCTAssertTrue(element("Dentist").waitForExistence(timeout: 5))
        app.buttons["Next day"].tap()
        XCTAssertTrue(element("Team lunch").waitForExistence(timeout: 5))
        app.buttons["BackButton"].tap()
        XCTAssertTrue(segment("Week").waitForExistence(timeout: 5))
        XCTAssertTrue(segment("Week").isSelected)
        segment("List").tap()
    }

    func testMonthMarksTodayAndMovesAMonth() {
        segment("Month").tap()
        let todayCell = cell(startingWith: "Today,")
        XCTAssertTrue(todayCell.waitForExistence(timeout: 5))
        XCTAssertTrue(todayCell.label.contains("2 things"), todayCell.label)
        XCTAssertTrue(app.staticTexts[Self.monthTitle(monthsFromNow: 0)].exists)
        app.buttons["Next month"].tap()
        XCTAssertTrue(app.staticTexts[Self.monthTitle(monthsFromNow: 1)].waitForExistence(timeout: 5))
        app.buttons["Today"].tap()
        XCTAssertTrue(app.staticTexts[Self.monthTitle(monthsFromNow: 0)].waitForExistence(timeout: 5))
        segment("List").tap()
    }

    func testMonthIsRememberedAfterARelaunch() {
        segment("Month").tap()
        XCTAssertTrue(cell(startingWith: "Today,").waitForExistence(timeout: 5))
        app.terminate()
        app.launch()
        openUpcoming()
        XCTAssertTrue(segment("Month").isSelected)
        XCTAssertTrue(cell(startingWith: "Today,").waitForExistence(timeout: 5))
        segment("List").tap()
    }

    func testOpenCardOpensTheCardAtItsSection() {
        let open = app.buttons["Open card"]
        XCTAssertTrue(open.waitForExistence(timeout: 5))
        open.tap()
        XCTAssertTrue(app.navigationBars["VW Golf"].waitForExistence(timeout: 5))
        let insurer = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ AND value == %@", "Insurer", "Kestrel")).firstMatch
        XCTAssertTrue(insurer.waitForExistence(timeout: 5))
        let bar = app.navigationBars["VW Golf"].frame.maxY
        let atTop = expectation(for: NSPredicate { _, _ in insurer.isHittable && insurer.frame.minY < bar + 120 }, evaluatedWith: nil)
        wait(for: [atTop], timeout: 5)
        app.buttons["BackButton"].tap()
        XCTAssertTrue(segment("List").waitForExistence(timeout: 5))
    }

    private func openUpcoming() {
        app.descendants(matching: .any)["Tabs"].buttons["Upcoming"].tap()
        XCTAssertTrue(app.navigationBars["Upcoming"].waitForExistence(timeout: 10))
    }

    private func segment(_ name: String) -> XCUIElement {
        app.segmentedControls.buttons[name]
    }

    private func cell(startingWith text: String) -> XCUIElement {
        app.buttons.matching(identifier: "day-cell").matching(NSPredicate(format: "label BEGINSWITH %@", text)).firstMatch
    }

    private func element(_ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    /// The Day header, as Dom writes it in British English: "Tuesday 15 December", with the year when it isn't this year's.
    private static func title(daysFromToday offset: Int) -> String {
        let calendar = Calendar(identifier: .gregorian)
        let date = calendar.date(byAdding: .day, value: offset, to: .now)!
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_GB")
        formatter.calendar = calendar
        formatter.dateFormat = calendar.isDate(date, equalTo: .now, toGranularity: .year) ? "EEEE d MMMM" : "EEEE d MMMM y"
        return formatter.string(from: date)
    }

    /// The Month header in British English: "December 2026".
    private static func monthTitle(monthsFromNow offset: Int) -> String {
        let calendar = Calendar(identifier: .gregorian)
        let date = calendar.date(byAdding: .month, value: offset, to: .now)!
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_GB")
        formatter.calendar = calendar
        formatter.dateFormat = "MMMM y"
        return formatter.string(from: date)
    }
}
