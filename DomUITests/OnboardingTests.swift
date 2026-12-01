import XCTest

/// First open on the iPhone with no folder chosen yet: the folder pick, with the line for someone who has no Dom folder,
/// and the sample letters that need no folder at all.
final class OnboardingTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en-GB)", "-AppleLocale", "en_GB"]
        app.launch()
    }

    func testChooseFolderSaysHowToMakeOne() {
        XCTAssertTrue(element("Choose your Dom Test folder").waitForExistence(timeout: 10))
        XCTAssertTrue(element("No Dom Test folder yet? Make a folder called Dom Test in iCloud Drive › Documents and choose it.").exists)
        XCTAssertTrue(app.buttons["Choose Folder"].exists)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Choose folder"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testTryWithSampleLetters() {
        let tryButton = app.buttons["Try with Sample Letters"]
        XCTAssertTrue(tryButton.waitForExistence(timeout: 10))
        tryButton.tap()
        let bar = app.buttons["Sample letters. Choose your Dom Test folder"]
        XCTAssertTrue(bar.waitForExistence(timeout: 10))
        XCTAssertTrue(element("Ready to file, 6").waitForExistence(timeout: 10))
        screenshot("Sample Inbox")

        let letter = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Tallow Creek")).firstMatch
        XCTAssertTrue(letter.waitForExistence(timeout: 5))
        letter.tap()
        XCTAssertTrue(app.navigationBars.buttons["Inbox"].waitForExistence(timeout: 10))
        let file = app.buttons["File in Energy"]
        for _ in 0..<4 where !file.exists { app.swipeUp() }
        XCTAssertTrue(file.exists)
        screenshot("Sample letter")
        app.navigationBars.buttons["Inbox"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["Tabs"].waitForExistence(timeout: 10))

        app.descendants(matching: .any)["Tabs"].buttons["Upcoming"].tap()
        XCTAssertTrue(app.navigationBars["Upcoming"].waitForExistence(timeout: 10))
        XCTAssertTrue(element("Dentist").waitForExistence(timeout: 10), "Upcoming shows the made-up calendar, not the real one")
        screenshot("Sample Upcoming")

        app.descendants(matching: .any)["Tabs"].buttons["Folders"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Car")).firstMatch.waitForExistence(timeout: 10))
        screenshot("Sample Folders")

        bar.tap()
        XCTAssertTrue(element("Choose your Dom Test folder").waitForExistence(timeout: 10))
    }

    private func screenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func element(_ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }
}
