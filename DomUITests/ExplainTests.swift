import XCTest

/// Explain this letter, on a copy of `Fixture/Dom` with the fake explainer (`-DomExplainFake`, Dom Test only): the network
/// is never touched. The Hausverwaltung Meier lease has a made-up saved text (`.dom/text/19305fb2….txt`) with the
/// documented example IBAN DE89 3704 0044 0532 0130 00 and the addressee "Alex Example".
final class ExplainTests: XCTestCase {
    private static let iban = "DE89 3704 0044 0532 0130 00"
    private var folder: URL!
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        let fixture = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Fixture/Dom", directoryHint: .isDirectory)
        folder = FileManager.default.temporaryDirectory.appending(path: "DomFixture-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.copyItem(at: fixture, to: folder)
        app = XCUIApplication()
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    func testPreviewHidesTheIBANAndTheAnswerPutsItBack() {
        launch(["-explainOn", "YES"])
        openLease()
        explainButton.tap()
        let cleaned = app.descendants(matching: .any)["cleaned-text"]
        XCTAssertTrue(cleaned.waitForExistence(timeout: 10))
        XCTAssertTrue(cleaned.label.contains("hidden IBAN 1"))
        XCTAssertTrue(cleaned.label.contains("hidden NAME 1"))
        XCTAssertFalse(cleaned.label.contains("DE89"))
        XCTAssertFalse(cleaned.label.contains("Alex Example"))
        XCTAssertTrue(element("Not sent: the scan").exists)
        screenshot("Explain preview")

        app.buttons["Send and explain"].tap()
        XCTAssertTrue(element("Claude is reading").waitForExistence(timeout: 5))
        let answer = app.descendants(matching: .any)["explain-answer"]
        XCTAssertTrue(answer.waitForExistence(timeout: 10))
        XCTAssertTrue(answer.label.contains(Self.iban))
        XCTAssertTrue(answer.label.contains("www.example.com/help"))
        XCTAssertFalse(answer.label.contains("[IBAN 1]"))
        XCTAssertEqual(app.links.count, 0, "Nothing in the answer is tappable")
        screenshot("Explain answer")

        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Show explanation"].waitForExistence(timeout: 5))
        XCTAssertTrue(element("Explained earlier today.").exists)
    }

    func testTryAgainSendsAgainAfterAFailure() {
        launch(["-explainOn", "YES", "-DomExplainFakeFailOnce", "YES"])
        openLease()
        explainButton.tap()
        let send = app.buttons["Send and explain"]
        XCTAssertTrue(send.waitForExistence(timeout: 10))
        send.tap()
        XCTAssertTrue(element("No internet connection. Try again when you're online.").waitForExistence(timeout: 10))
        screenshot("Explain error")
        app.buttons["Try Again"].tap()
        let answer = app.descendants(matching: .any)["explain-answer"]
        XCTAssertTrue(answer.waitForExistence(timeout: 10))
        XCTAssertTrue(answer.label.contains(Self.iban))
    }

    func testWithoutAKeyTheButtonShowsHowToGetOne() {
        launch(["-explainOn", "YES", "-DomExplainNoKey", "YES"])
        openLease()
        XCTAssertTrue(element("Add your Claude key in Settings to use this.").waitForExistence(timeout: 5))
        explainButton.tap()
        XCTAssertTrue(element("Add your Claude key").waitForExistence(timeout: 5))
        XCTAssertTrue(element("Add prepaid credit (at least $5).").exists)
        XCTAssertTrue(app.buttons["Open Settings"].exists)
        screenshot("Explain without a key")
        app.buttons["Not now"].tap()
        XCTAssertTrue(explainButton.waitForExistence(timeout: 5))
    }

    func testTurnOnSaveAndRemoveTheKey() {
        launch(["-explainOn", "NO", "-DomExplainNoKey", "YES"])
        let gear = app.buttons["Settings"]
        XCTAssertTrue(gear.waitForExistence(timeout: 10))
        gear.tap()
        let toggle = app.switches["Explain with Claude"]
        scrollTo(toggle)
        XCTAssertTrue(element("Sends one letter's text to Claude (Anthropic) when you tap Send.").exists)
        toggle.switches.firstMatch.tap()
        let field = app.secureTextFields["Claude key"]
        scrollTo(field)
        field.tap()
        field.typeText("sk-ant-admin-made-up")
        app.buttons["Save"].tap()
        XCTAssertTrue(element("That's an admin key.").waitForExistence(timeout: 5))
        field.tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 30) + "sk-ant-test-another-made-up-key")
        app.buttons["Save"].tap()
        // Reading's "Your keys" now shows above, so the Explain part moves down.
        let saved = element("Saved in Keychain")
        scrollTo(saved)
        XCTAssertTrue(saved.waitForExistence(timeout: 5))
        let retention = element("By default Anthropic deletes it after a short time")
        scrollTo(retention)
        XCTAssertTrue(retention.exists)
        screenshot("Explain settings")

        app.buttons["Remove key"].tap()
        let confirm = app.buttons["Remove Key"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(app.secureTextFields["Claude key"].waitForExistence(timeout: 5))
    }

    private var explainButton: XCUIElement {
        app.buttons["explain-letter"]
    }

    private func launch(_ arguments: [String]) {
        app.launchArguments = [
            "-DomFolderPath", folder.path(percentEncoded: false), "-DomCalendarFixture", "YES", "-recentSearches", "()",
            "-AppleLanguages", "(en-GB)", "-AppleLocale", "en_GB", "-DomExplainFake", "YES",
        ] + arguments
        app.launch()
    }

    /// Search › "Hausverwaltung" › the lease, then down to the button under the summary card.
    private func openLease() {
        let search = app.descendants(matching: .any)["Tabs"].buttons["Search"]
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Hausverwaltung")
        // The lease's card, not the "Hausverwaltung Meier, sender" suggestion above it.
        let lease = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@", "Hausverwaltung Meier", "Lease")).firstMatch
        XCTAssertTrue(lease.waitForExistence(timeout: 5))
        lease.tap()
        XCTAssertTrue(app.buttons["Open PDF"].waitForExistence(timeout: 10))
        scrollTo(explainButton)
    }

    private func scrollTo(_ element: XCUIElement) {
        var tries = 0
        while !(element.exists && element.isHittable) && tries < 6 {
            app.swipeUp()
            tries += 1
        }
    }

    private func element(_ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    private func screenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
