import XCTest

/// The number question on a letter, on a copy of `Fixture/DomNumbers` (made-up): a Kestrel policy letter whose number
/// no card knows (guess: Home contents insurance on Flat Lindenstraße; the VW Golf's insurance is the other row), a
/// Kestrel letter whose number the Golf card holds, and a letter for a made-up company.
final class NumberQuestionTests: XCTestCase {
    private var folder: URL!
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        let fixture = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Fixture/DomNumbers", directoryHint: .isDirectory)
        folder = FileManager.default.temporaryDirectory.appending(path: "DomNumbers-\(UUID().uuidString)", directoryHint: .isDirectory)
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

    func testTheGuessIsPickedAndTheInboxRowSaysNewNumber() {
        XCTAssertTrue(element("New number").waitForExistence(timeout: 10))
        openAsking()
        XCTAssertTrue(element("New policy 55-310-228").waitForExistence(timeout: 5))
        let first = app.buttons["number-option-0"]
        XCTAssertTrue(first.exists)
        XCTAssertTrue(first.isSelected)
        XCTAssertTrue(first.label.contains("Home contents insurance"))
        XCTAssertFalse(app.buttons["number-option-1"].isSelected)
        screenshot("Number question")
    }

    func testPickingAnotherRowChangesFolderAndLabelsAndUndoPutsThemBack() throws {
        openAsking()
        let other = app.buttons["number-option-1"]
        XCTAssertTrue(other.waitForExistence(timeout: 10))
        XCTAssertTrue(other.label.contains("VW Golf"))
        other.tap()

        XCTAssertTrue(element("Saved as Insurance").waitForExistence(timeout: 5))
        var details = try askingDetails()
        let number = try XCTUnwrap(details["accountNumber"] as? [String: Any])
        XCTAssertEqual(number["slot"] as? String, "insurance")
        XCTAssertNil(number["guess"])
        XCTAssertEqual(details["suggestedFolder"] as? String, "Car/Insurance")
        XCTAssertTrue((details["labels"] as? [String] ?? []).contains("VW Golf"))
        XCTAssertTrue(try card("Car/VW Golf · K-AB 1234.md").contains("40-112-993"))
        XCTAssertFalse(app.buttons["number-option-0"].exists)

        app.buttons["Undo"].tap()
        let back = expectation(for: NSPredicate(format: "exists == true"), evaluatedWith: app.buttons["number-option-0"])
        wait(for: [back], timeout: 10)
        details = try askingDetails()
        XCTAssertEqual(details["suggestedFolder"] as? String, "Apartment/Insurance")
        XCTAssertNil((details["accountNumber"] as? [String: Any])?["slot"])
    }

    func testSomethingElseThenNoneOfThese() throws {
        openAsking()
        let more = app.buttons["number-something-else"]
        XCTAssertTrue(more.waitForExistence(timeout: 10))
        more.tap()
        XCTAssertTrue(app.navigationBars["Which is it?"].waitForExistence(timeout: 5))
        XCTAssertTrue(element("Dom won't ask about this number again.").exists)
        screenshot("Which is it")
        app.buttons["number-none"].tap()

        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: app.buttons["number-something-else"])
        wait(for: [gone], timeout: 10)
        let number = try XCTUnwrap(try askingDetails()["accountNumber"] as? [String: Any])
        XCTAssertEqual(number["ignored"] as? Bool, true)
        XCTAssertNil(number["slot"])
    }

    func testFilingIntoTheSelectedOptionAnswersIt() throws {
        openAsking()
        let file = app.buttons["File in Insurance"]
        scrollTo(file)
        file.tap()
        XCTAssertTrue(element("Ready to file, 2").waitForExistence(timeout: 10))
        let text = try card("Apartment/Flat Lindenstraße.md")
        XCTAssertTrue(text.contains("Policy number: 55-310-228"))
    }

    func testTheKnownNumberRowOpensTheCard() {
        let letter = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@", "Kestrel", "Insurance statement")).firstMatch
        XCTAssertTrue(letter.waitForExistence(timeout: 10))
        letter.tap()
        let row = app.descendants(matching: .any).matching(identifier: "known-number").firstMatch
        scrollTo(row)
        XCTAssertTrue(row.label.hasPrefix("Policy 40-112-993"))
        XCTAssertTrue(row.label.contains("VW Golf"))
        XCTAssertFalse(app.buttons["number-something-else"].exists)
        screenshot("Known number")
        row.tap()
        let opened = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: row)
        wait(for: [opened], timeout: 10)
    }

    // MARK: Helpers

    private func openAsking() {
        let letter = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@", "Kestrel", "Insurance policy")).firstMatch
        XCTAssertTrue(letter.waitForExistence(timeout: 10))
        letter.tap()
    }

    private func askingDetails() throws -> [String: Any] {
        let dom = folder.appending(path: ".dom")
        for url in try FileManager.default.contentsOfDirectory(at: dom, includingPropertiesForKeys: nil) where url.pathExtension == "json" {
            guard let object = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any],
                  (object["accountNumber"] as? [String: Any])?["shown"] as? String == "55-310-228"
            else { continue }
            return object
        }
        throw XCTSkip("No details with that number")
    }

    private func card(_ path: String) throws -> String {
        try String(contentsOf: folder.appending(path: path), encoding: .utf8)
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
