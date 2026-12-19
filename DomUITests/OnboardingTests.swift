import XCTest

/// First open on the iPhone with no folder chosen yet: what Dom is, what it is built on, the folder, and the sample
/// letters that need no folder at all. `-firstRunDone NO` starts it again whatever an earlier run left behind.
final class OnboardingTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-firstRunDone", "NO", "-AppleLanguages", "(en-GB)", "-AppleLocale", "en_GB"]
        app.launch()
    }

    func testFirstRunWalksToTheFolder() {
        XCTAssertTrue(element("Welcome to Dom Test").waitForExistence(timeout: 10))
        XCTAssertTrue(element("Any document, one Inbox").exists)
        XCTAssertTrue(element("Sorted by the AI you choose").exists)
        screenshot("Welcome")
        app.buttons["Continue"].tap()

        XCTAssertTrue(element("Built on what you already have").waitForExistence(timeout: 5))
        XCTAssertTrue(element("Open source and free").exists)
        XCTAssertTrue(app.links["Solid Vibes"].exists)
        screenshot("Built on what you already have")
        app.buttons["Continue"].tap()

        XCTAssertTrue(element("Where your documents live").waitForExistence(timeout: 5))
        XCTAssertTrue(element("iCloud Drive › Documents › Dom Test").exists)
        XCTAssertTrue(app.buttons["Choose Folder"].exists)
        screenshot("Choose folder")
    }

    func testDueDatesCanWait() {
        app.terminate()
        app.launchArguments += ["-DomFirstRunStep", "dueDates"]
        app.launch()
        XCTAssertTrue(element("Never miss a due date").waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Allow Reminders and Calendar"].exists)
        screenshot("Due dates")
        app.buttons["Not Now"].tap()
        XCTAssertFalse(element("Never miss a due date").waitForExistence(timeout: 2))
    }

    func testReadingQuestionListsMistralFirst() {
        app.terminate()
        app.launchArguments += ["-DomFirstRunStep", "reading"]
        app.launch()
        XCTAssertTrue(element("How should Dom Test read your letters?").waitForExistence(timeout: 10))
        let mistral = element("Online with Mistral")
        let mac = element("Your Mac")
        XCTAssertTrue(mistral.exists)
        XCTAssertTrue(element("Apple's AI").exists)
        XCTAssertTrue(mac.exists)
        XCTAssertLessThan(mistral.frame.minY, mac.frame.minY)
        screenshot("Reading question")
        app.buttons["Continue"].tap()

        XCTAssertTrue(element("Add your Mistral key").waitForExistence(timeout: 5))
        XCTAssertTrue(element("It isn't zero data retention yet").exists)
        XCTAssertTrue(app.links["Mistral's terms"].exists)
        screenshot("Mistral key")
        app.buttons["Not Now"].tap()
        XCTAssertFalse(element("Add your Mistral key").waitForExistence(timeout: 2))
    }

    func testTryWithSampleLetters() {
        XCTAssertTrue(app.buttons["Continue"].waitForExistence(timeout: 10))
        app.buttons["Continue"].tap()
        XCTAssertTrue(element("Built on what you already have").waitForExistence(timeout: 5))
        app.buttons["Continue"].tap()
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
        XCTAssertTrue(element("Where your documents live").waitForExistence(timeout: 10))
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
