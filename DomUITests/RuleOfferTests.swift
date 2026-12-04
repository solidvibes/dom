import XCTest

/// The rule question after filing, the rule mark and the folder list's search and Recent, on a copy of `Fixture/Dom`.
/// Its `.dom/rules.json` has two made-up rules: From "Lichtwerke Europe" → Apartment, then From "Finanzamt" → Bank & Tax,
/// which made the ready Finanzamt letter's suggestion. Recent starts empty on each launch.
final class RuleOfferTests: XCTestCase {
    private var folder: URL!
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        let fixture = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Fixture/Dom", directoryHint: .isDirectory)
        folder = FileManager.default.temporaryDirectory.appending(path: "DomFixture-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.copyItem(at: fixture, to: folder)
        app = XCUIApplication()
        app.launchArguments = [
            "-DomFolderPath", folder.path(percentEncoded: false), "-AppleLanguages", "(en-GB)", "-AppleLocale", "en_GB",
            "-recentFolders", "()",
        ]
        app.launch()
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    func testFilingAsSuggestedAsksNothing() {
        open("Norvik GmbH")
        let fileButton = app.buttons["File in Payroll"]
        scrollTo(fileButton)
        fileButton.tap()
        XCTAssertTrue(element("Ready to file, 2").waitForExistence(timeout: 10))
        XCTAssertFalse(offer.exists)
    }

    func testAlwaysSavesTheRule() throws {
        open("Norvik GmbH")
        pick(search: "car ins", result: "Car, Insurance")
        let fileButton = app.buttons["File in Insurance"]
        scrollTo(fileButton)
        fileButton.tap()

        XCTAssertTrue(offer.waitForExistence(timeout: 10))
        XCTAssertTrue(element("Always put letters from Norvik GmbH in Car › Insurance?").exists)
        screenshot("Rule question")
        app.buttons["Always"].tap()
        XCTAssertTrue(element("Saved. Dom puts the next letter from Norvik GmbH in Car › Insurance.").waitForExistence(timeout: 5))
        let rules = try rules()
        XCTAssertEqual(rules.count, 3)
        XCTAssertEqual(rules.last?["name"] as? String, "Norvik GmbH")
        XCTAssertEqual(rules.last?["kind"] as? String, "from")
        XCTAssertEqual(rules.last?["folder"] as? String, "Car/Insurance")
    }

    func testAlwaysSaysWhenAnotherRuleComesFirst() throws {
        open("Lichtwerke")
        pick(search: "health", result: "Health")
        let fileButton = app.buttons["File in Health"]
        scrollTo(fileButton)
        fileButton.tap()

        XCTAssertTrue(offer.waitForExistence(timeout: 10))
        app.buttons["Always"].tap()
        XCTAssertTrue(element("Saved. Your rule “From Lichtwerke Europe” comes first for this letter. Change the order in Settings.").waitForExistence(timeout: 5))
        screenshot("Rule saved, another comes first")
        XCTAssertEqual(try rules().last?["folder"] as? String, "Health")
    }

    func testJustThisOnceWritesNothing() throws {
        let before = try Data(contentsOf: folder.appending(path: ".dom/rules.json"))
        open("Finanzamt")
        pick(search: "other", result: "Other")
        let fileButton = app.buttons["File in Other"]
        scrollTo(fileButton)
        fileButton.tap()

        XCTAssertTrue(offer.waitForExistence(timeout: 10))
        XCTAssertTrue(element("Always put letters from Finanzamt in Other?").exists)
        app.buttons["Just this once"].tap()
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: offer)
        wait(for: [gone], timeout: 5)
        XCTAssertEqual(try Data(contentsOf: folder.appending(path: ".dom/rules.json")), before)
        let ideas = try Data(contentsOf: folder.appending(path: ".dom/rule-ideas.json"))
        XCTAssertTrue(String(decoding: ideas, as: UTF8.self).contains(#""from\tfinanzamt\tother""#))
    }

    func testTheRuleMark() {
        XCTAssertTrue(element("Suggested folder: Bank & Tax. From your rule.").waitForExistence(timeout: 10))
        open("Finanzamt")
        let mark = element("Suggested by your rule: From Finanzamt")
        scrollTo(mark)
        XCTAssertTrue(mark.waitForExistence(timeout: 5))
        screenshot("Filing names the rule")
    }

    func testSearchWithoutAMatchOffersANewFolder() {
        open("Lichtwerke")
        openPicker("Folder: Apartment")
        let search = app.searchFields["Search folders"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("Garden")
        XCTAssertTrue(element("No folder called “Garden”").waitForExistence(timeout: 5))
        element("New folder…").tap()
        let name = app.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertEqual(name.value as? String, "Garden")
    }

    func testRecentShowsTheLastFolder() {
        open("Norvik GmbH")
        let fileButton = app.buttons["File in Payroll"]
        scrollTo(fileButton)
        fileButton.tap()
        XCTAssertTrue(element("Ready to file, 2").waitForExistence(timeout: 10))

        open("Lichtwerke")
        openPicker("Folder: Apartment")
        XCTAssertTrue(element("Recent").waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Work, Norvik GmbH, Payroll"].exists)
        screenshot("Folder list with Recent")
    }

    // MARK: Helpers

    private var offer: XCUIElement {
        app.descendants(matching: .any).matching(identifier: "rule-offer").firstMatch
    }

    private func open(_ sender: String) {
        let card = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", sender)).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        card.tap()
    }

    private func openPicker(_ label: String) {
        let row = app.buttons[label]
        scrollTo(row)
        row.tap()
    }

    /// Opens the folder list from the letter's Filing, types `search` and taps the result labelled `result`.
    private func pick(search text: String, result: String) {
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Folder:")).firstMatch
        scrollTo(row)
        row.tap()
        let search = app.searchFields["Search folders"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText(text)
        let found = app.buttons[result]
        XCTAssertTrue(found.waitForExistence(timeout: 5))
        found.tap()
    }

    private func rules() throws -> [[String: Any]] {
        let data = try Data(contentsOf: folder.appending(path: ".dom/rules.json"))
        let object = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        return try XCTUnwrap(object["rules"] as? [[String: Any]])
    }

    private func scrollTo(_ element: XCUIElement) {
        var tries = 0
        while !element.isHittable && tries < 6 {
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

/// The To offer after filing a letter addressed to a made-up company into its folder, on a copy of `Fixture/DomNumbers`.
final class RuleOfferToTests: XCTestCase {
    private var folder: URL!
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        let fixture = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Fixture/DomNumbers", directoryHint: .isDirectory)
        folder = FileManager.default.temporaryDirectory.appending(path: "DomFixture-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.copyItem(at: fixture, to: folder)
        app = XCUIApplication()
        app.launchArguments = [
            "-DomFolderPath", folder.path(percentEncoded: false), "-AppleLanguages", "(en-GB)", "-AppleLocale", "en_GB",
            "-recentFolders", "()",
        ]
        app.launch()
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    func testAlwaysAddsTheToRuleAtTheTop() throws {
        let letter = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Stadtwerke Muster")).firstMatch
        XCTAssertTrue(letter.waitForExistence(timeout: 10))
        letter.tap()
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Folder:")).firstMatch
        scroll(to: row)
        row.tap()
        let search = app.searchFields["Search folders"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("example")
        let found = app.buttons["Example Ventures"]
        XCTAssertTrue(found.waitForExistence(timeout: 5))
        found.tap()
        let file = app.buttons["File in Example Ventures"]
        scroll(to: file)
        file.tap()

        let offer = app.descendants(matching: .any).matching(identifier: "rule-offer").firstMatch
        XCTAssertTrue(offer.waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Always put letters to Example Ventures in Example Ventures?")).firstMatch.exists)
        app.buttons["Always"].tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Saved. Dom puts the next letter to Example Ventures in Example Ventures.")).firstMatch.waitForExistence(timeout: 5))
        let data = try Data(contentsOf: folder.appending(path: ".dom/rules.json"))
        let object = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let rules = try XCTUnwrap(object["rules"] as? [[String: Any]])
        XCTAssertEqual(rules.first?["kind"] as? String, "to")
        XCTAssertEqual(rules.first?["name"] as? String, "Example Ventures")
        XCTAssertEqual(rules.first?["folder"] as? String, "Example Ventures")
    }

    private func scroll(to element: XCUIElement) {
        var tries = 0
        while !element.isHittable && tries < 6 {
            app.swipeUp()
            tries += 1
        }
    }
}
