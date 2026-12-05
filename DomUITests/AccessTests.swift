import XCTest

/// "Allow when not asked": Upcoming shows Allow, not the System Settings text, while Calendar and Reminders were never asked.
/// Needs the undecided state, so reset privacy before the run (the simulator remembers earlier answers):
///   xcrun simctl privacy <device> reset calendar,reminders <bundle id of Dom Test>
/// then `xcodebuild test -scheme DomTest ...`. Without the reset the test fails with a message that says so.
final class AccessTests: XCTestCase {
    private var folder: URL!
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        let fixture = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Fixture/Dom", directoryHint: .isDirectory)
        folder = FileManager.default.temporaryDirectory.appending(path: "DomFixture-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.copyItem(at: fixture, to: folder)
        app = XCUIApplication()
        app.launchArguments = ["-DomFolderPath", folder.path(percentEncoded: false)]
        app.launch()
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    func testUpcomingOffersAllowWhenNotAsked() {
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Ready to file")).firstMatch
            .waitForExistence(timeout: 10))
        app.descendants(matching: .any)["Tabs"].buttons["Upcoming"].tap()
        let allow = app.buttons["allow-calendar"]
        XCTAssertTrue(allow.waitForExistence(timeout: 10), "Reset privacy first: xcrun simctl privacy <device> reset calendar,reminders <bundle id>")
        XCTAssertEqual(allow.label, "Allow Dom Test to use Calendar")
        XCTAssertFalse(app.buttons["Open Settings for Calendar"].exists)
    }
}
