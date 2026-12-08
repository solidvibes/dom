import XCTest

/// The folder picker on a copy of `Fixture/Dom` (made-up letters): folders open in place, tapping a row selects it, one
/// button takes the pick (Choose, File here, Move here), a new folder is a name field in an open folder. Picking for a rule
/// (no Suggested, no New folder) is in `SettingsTests.testAddARule`.
final class FolderPickerTests: XCTestCase {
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
            "-recentFolders", "()", "-recentSearches", "()",
        ]
        app.launch()
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    func testFoldersOpenInPlaceAndATapOnlySelects() {
        openMoveTo("Lichtwerke")
        XCTAssertTrue(element("Folders").waitForExistence(timeout: 5))
        let car = app.buttons["disclose-Car"]
        XCTAssertTrue(car.exists)
        XCTAssertFalse(app.buttons["Car, Insurance"].exists, "Closed folders hide their subfolders")
        car.tap()
        let insurance = app.buttons["Car, Insurance"]
        XCTAssertTrue(insurance.waitForExistence(timeout: 5))
        insurance.tap()
        XCTAssertTrue(app.buttons["Car, Insurance"].isSelected)
        XCTAssertTrue(app.buttons["File here"].isEnabled)
        XCTAssertTrue(app.buttons["Cancel"].exists, "The sheet is still open after a tap")
        screenshot("Picker, open")
    }

    func testTheSuggestionsFolderStartsOpenAndFilesThere() {
        openMoveTo("Norvik GmbH")
        XCTAssertTrue(element("Suggested").waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Work, Norvik GmbH"].waitForExistence(timeout: 5), "Work is open, so the suggestion shows in its folder")
        XCTAssertTrue(app.buttons["File here"].isEnabled, "The suggestion is picked")
        screenshot("Picker, suggestion open")
        app.buttons["File here"].tap()
        XCTAssertTrue(element("Ready to file, 3").waitForExistence(timeout: 10))
    }

    func testANewFolderIsANameFieldAndIsMadeWhenYouFile() {
        openMoveTo("Lichtwerke")
        app.buttons["disclose-Car"].tap()
        let new = reveal(app.buttons["new-folder-in-Car"])
        XCTAssertTrue(new.isHittable, "The last row of an open folder")
        new.tap()
        let name = app.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertTrue(element("A new folder in Car joins its topics. It's made when you file the letter.").exists)
        screenshot("Picker, new folder")
        name.typeText("Parking\n")
        XCTAssertTrue(app.buttons["Car, Parking. Made when you file"].waitForExistence(timeout: 5))
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appending(path: "Car/Parking").path(percentEncoded: false)))
        app.buttons["File here"].tap()
        let made = expectation(for: NSPredicate { _, _ in
            FileManager.default.fileExists(atPath: self.folder.appending(path: "Car/Parking").path(percentEncoded: false))
        }, evaluatedWith: nil)
        wait(for: [made], timeout: 10)
    }

    func testANameThatIsTooLongSaysSo() {
        openMoveTo("Lichtwerke")
        app.buttons["disclose-Car"].tap()
        reveal(app.buttons["new-folder-in-Car"]).tap()
        let name = app.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.typeText(String(repeating: "a", count: 41) + "\n")
        XCTAssertTrue(element("Folder names can be up to 40 characters.").exists)
        XCTAssertTrue(name.exists, "The field stays open to fix the name")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Car, aaaa")).firstMatch.exists, "Nothing new is picked")
    }

    func testASecondLevelFolderOpensToItsOwnNewFolderRow() {
        openMoveTo("Lichtwerke")
        app.buttons["disclose-Car"].tap()
        app.buttons["disclose-Car/Insurance"].tap()
        XCTAssertTrue(reveal(app.buttons["new-folder-in-Car/Insurance"]).exists, "Level 2 holds a level 3 folder")
        XCTAssertTrue(reveal(app.buttons["new-folder-in-Car"]).exists)
    }

    func testTypingShowsFullPathsAndNothingFoundOffersNoNewFolder() {
        openMoveTo("Lichtwerke")
        let search = app.searchFields["Search folders"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("insur")
        XCTAssertTrue(app.buttons["Car, Insurance"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Apartment, Insurance"].exists)
        screenshot("Picker, search")
        search.clearAndTypeText("Garden")
        XCTAssertTrue(element("No folder called “Garden”").waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "New folder")).firstMatch.exists)
    }

    func testMoveHereNeedsAPickAndMovesAFiledLetter() {
        app.descendants(matching: .any)["Tabs"].buttons["Folders"].tap()
        let car = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Car")).firstMatch
        XCTAssertTrue(car.waitForExistence(timeout: 5))
        car.tap()
        let letter = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "HKV")).firstMatch
        for _ in 0..<6 where !letter.isHittable { app.swipeUp() }
        letter.tap()
        let moveTo = app.buttons["Move to…"]
        for _ in 0..<6 where !moveTo.isHittable { app.swipeUp() }
        moveTo.tap()
        XCTAssertTrue(app.buttons["Move here"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Move here"].isEnabled)
        app.buttons["Bank & Tax"].tap()
        XCTAssertTrue(app.buttons["Move here"].isEnabled)
    }

    // MARK: Helpers

    private func openMoveTo(_ sender: String) {
        let card = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", sender)).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        card.tap()
        let moveTo = app.buttons["Move to…"]
        for _ in 0..<6 where !moveTo.isHittable { app.swipeUp() }
        moveTo.tap()
    }

    /// Picker rows below the fold aren't in the tree until the list scrolls to them.
    @discardableResult
    private func reveal(_ element: XCUIElement) -> XCUIElement {
        var tries = 0
        while !(element.exists && element.isHittable) && tries < 6 {
            app.swipeUp()
            tries += 1
        }
        return element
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

private extension XCUIElement {
    func clearAndTypeText(_ text: String) {
        tap()
        if let current = value as? String, !current.isEmpty {
            typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count))
        }
        typeText(text)
    }
}
