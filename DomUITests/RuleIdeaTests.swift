import XCTest

/// Rule ideas on a copy of `Fixture/Dom`: its 4 made-up Kestrel letters sit in Car › Insurance and Car › Kestrel and
/// no rule fits them, so Dom offers "Letters from Kestrel" into Car. The fixture declines that idea for the other tests; here its
/// `rule-ideas.json` is removed. Later starts empty on each launch.
final class RuleIdeaTests: XCTestCase {
    private var folder: URL!
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        let fixture = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Fixture/Dom", directoryHint: .isDirectory)
        folder = FileManager.default.temporaryDirectory.appending(path: "DomFixture-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.copyItem(at: fixture, to: folder)
        try FileManager.default.removeItem(at: folder.appending(path: ".dom/rule-ideas.json"))
        launch()
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    func testAlwaysAddsTheRule() throws {
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        XCTAssertTrue(element("Always put letters from Kestrel in Car?").exists)
        XCTAssertTrue(element("4 letters from them are there already.").exists)
        screenshot("Rule idea")
        card.buttons["Always"].tap()
        XCTAssertTrue(element("Saved. Dom puts the next letter from Kestrel in Car.").waitForExistence(timeout: 5))
        let rules = try rules()
        XCTAssertEqual(rules.count, 3)
        XCTAssertEqual(rules.last?["name"] as? String, "Kestrel")
        XCTAssertEqual(rules.last?["kind"] as? String, "from")
        XCTAssertEqual(rules.last?["folder"] as? String, "Car")
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: card)
        wait(for: [gone], timeout: 15)
    }

    func testNoThanksIsRemembered() throws {
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        card.buttons["No thanks"].tap()
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: card)
        wait(for: [gone], timeout: 5)
        let data = try Data(contentsOf: folder.appending(path: ".dom/rule-ideas.json"))
        let object = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(object["declined"] as? [String], ["from\tkestrel\tcar"])
        XCTAssertEqual(try rules().count, 2)

        app.terminate()
        launch()
        XCTAssertTrue(element("Ready to file").waitForExistence(timeout: 10))
        XCTAssertFalse(card.exists)
    }

    func testSettingsListsTheIdea() throws {
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        let gear = app.buttons["Settings"]
        gear.tap()
        XCTAssertTrue(header.waitForExistence(timeout: 5))
        XCTAssertTrue(element("Car · 4 letters").exists)
        screenshot("Suggested in Settings")
        app.buttons["Add Letters from Kestrel"].tap()
        XCTAssertTrue(app.buttons["Letters from Kestrel, Car"].waitForExistence(timeout: 5))
        XCTAssertFalse(header.exists)
        XCTAssertEqual(try rules().last?["name"] as? String, "Kestrel")
    }

    func testDeletedRuleIsNotOfferedAgain() throws {
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        let gear = app.buttons["Settings"]
        gear.tap()
        XCTAssertTrue(header.waitForExistence(timeout: 5))
        app.buttons["Add Letters from Kestrel"].tap()
        let row = app.buttons["Letters from Kestrel, Car"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))

        row.swipeLeft()
        let delete = app.buttons["Delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        delete.tap()
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: row)
        wait(for: [gone], timeout: 5)
        XCTAssertEqual(try rules().count, 2)
        // The refresh after the delete would bring it back as an idea.
        XCTAssertFalse(header.waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["Add Letters from Kestrel"].exists)
    }

    // MARK: Helpers

    private func launch() {
        app = XCUIApplication()
        app.launchArguments = [
            "-DomFolderPath", folder.path(percentEncoded: false), "-AppleLanguages", "(en-GB)", "-AppleLocale", "en_GB",
            "-recentFolders", "()", "-ruleIdeasLater", "()",
        ]
        app.launch()
    }

    private var card: XCUIElement {
        app.descendants(matching: .any).matching(identifier: "rule-idea").firstMatch
    }

    /// The exact header: the Inbox cards behind the sheet say "Suggested folder: …".
    private var header: XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Suggested")).firstMatch
    }

    private func rules() throws -> [[String: Any]] {
        let data = try Data(contentsOf: folder.appending(path: ".dom/rules.json"))
        let object = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        return try XCTUnwrap(object["rules"] as? [[String: Any]])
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
