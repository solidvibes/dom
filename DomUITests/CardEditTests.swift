import XCTest

/// Editing cards on a copy of `Fixture/Dom` (made-up letters and cards): the VW Golf's Insurance has an earlier
/// Kestrel policy in its history (€612.00, Nov 2025), its car tax is the owner's, and the Opel Corsa is sold.
/// British English, so amounts read "€624.00".
final class CardEditTests: XCTestCase {
    private var folder: URL!
    private var app: XCUIApplication!
    private let golf = "Car/VW Golf · K-AB 1234.md"

    override func setUpWithError() throws {
        continueAfterFailure = false
        let fixture = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Fixture/Dom", directoryHint: .isDirectory)
        folder = FileManager.default.temporaryDirectory.appending(path: "DomFixture-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.copyItem(at: fixture, to: folder)
        app = XCUIApplication()
        app.launchArguments = ["-DomFolderPath", folder.path(percentEncoded: false), "-AppleLanguages", "(en-GB)", "-AppleLocale", "en_GB"]
        app.launch()
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    func testAnEditedValueIsTheOwners() throws {
        openGolf()
        reveal(app.buttons["Edit Insurance"]).tap()
        let perYear = app.textFields["Per year"]
        XCTAssertTrue(perYear.waitForExistence(timeout: 5))
        screenshot("Edit Insurance")
        replace(perYear, with: "two hundred")
        XCTAssertTrue(element("Write an amount like 1212.00 EUR.").waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Done"].isEnabled)
        replace(perYear, with: "650 EUR")
        app.buttons["Done"].tap()

        XCTAssertTrue(waitForGone(app.textFields["Per year"]))
        XCTAssertTrue(waitForText(golf, "Per year: 650.00 EUR\n"))
        XCTAssertTrue(reveal(value("Per year", "€650.00")).exists)
        XCTAssertTrue(reveal(element("you typed this")).exists)
        XCTAssertTrue(try text(golf).contains("Per year: 650.00 EUR\n"))
        XCTAssertTrue(try text(golf).contains("Insurer: Kestrel\n"), "Other lines stay")
        screenshot("Edited value")
    }

    func testUseAnEarlierValueAndUndo() throws {
        openGolf()
        reveal(app.buttons["History, Insurance"]).tap()
        let use = app.buttons["Use these values, Kestrel insurance policy, Nov 2025"]
        XCTAssertTrue(use.waitForExistence(timeout: 5))
        XCTAssertTrue(element("€612.00").exists)
        screenshot("History")
        use.tap()

        XCTAssertTrue(waitForText(golf, "Per year: 612.00 EUR\n"))
        let undo = app.buttons["Undo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        undo.tap()
        XCTAssertTrue(waitForText(golf, "Per year: 624.00 EUR\n"))
        XCTAssertTrue(reveal(value("Per year", "€624.00")).exists)
    }

    func testRemoveASectionAndAddItBack() throws {
        openGolf()
        let before = try text(golf)
        app.buttons["More"].tap()
        app.buttons["Remove section"].tap()
        app.buttons["Car tax"].tap()
        let remove = app.buttons["Remove Car tax"]
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
        screenshot("Remove section asks first")
        remove.tap()

        XCTAssertTrue(waitForGone(app.buttons["Edit Car tax"]))
        XCTAssertFalse(try text(golf).contains("## Car tax"))
        XCTAssertTrue(try companion("2a620ac92bc11628").contains("Per year: 148.00 EUR"), "The values stay in the companion")

        app.buttons["More"].tap()
        app.buttons["Add section"].tap()
        app.buttons["Car tax (removed)"].tap()
        XCTAssertTrue(reveal(app.buttons["Edit Car tax"]).waitForExistence(timeout: 10))
        XCTAssertTrue(try text(golf).contains("## Car tax\nPer year: 148.00 EUR\n"))
        XCTAssertEqual(lines(try text(golf)), lines(before), "Every line comes back")
    }

    func testMarkTheSoldCardCurrent() throws {
        openFolder("Car")
        reveal(element("Earlier")).tap()
        let corsa = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Car details, Opel Corsa")).firstMatch
        reveal(corsa).tap()
        XCTAssertTrue(app.navigationBars["Opel Corsa"].waitForExistence(timeout: 5))
        app.buttons["More"].tap()
        app.buttons["Mark as current"].tap()
        XCTAssertTrue(waitForText("Car/Opel Corsa · K-XY 99.md", "Status: current\n"))
        app.buttons["More"].tap()
        XCTAssertTrue(app.buttons["Mark as sold"].waitForExistence(timeout: 5))
    }

    // MARK: Helpers

    private func openGolf() {
        openFolder("Car")
        let insurance = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Insurance, Kestrel")).firstMatch
        reveal(insurance).tap()
        XCTAssertTrue(app.navigationBars["VW Golf"].waitForExistence(timeout: 5))
    }

    private func openFolder(_ name: String) {
        app.descendants(matching: .any)["Tabs"].buttons["Folders"].tap()
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout: 5))
    }

    private func replace(_ field: XCUIElement, with text: String) {
        field.tap()
        field.press(forDuration: 1.2)
        let selectAll = app.menuItems["Select All"]
        if selectAll.waitForExistence(timeout: 2) {
            selectAll.tap()
            field.typeText(XCUIKeyboardKey.delete.rawValue)
        } else {
            let current = field.value as? String ?? ""
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count + 2))
        }
        field.typeText(text)
    }

    private func value(_ label: String, _ value: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ AND value == %@", label, value)).firstMatch
    }

    @discardableResult
    private func reveal(_ element: XCUIElement) -> XCUIElement {
        var tries = 0
        while !(element.exists && element.isHittable) && tries < 8 {
            app.swipeUp()
            tries += 1
        }
        tries = 0
        while !(element.exists && element.isHittable) && tries < 16 {
            app.swipeDown()
            tries += 1
        }
        return element
    }

    private func waitForGone(_ element: XCUIElement) -> Bool {
        XCTWaiter().wait(for: [expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: element)], timeout: 10) == .completed
    }

    private func waitForText(_ path: String, _ text: String) -> Bool {
        for _ in 0..<20 {
            if (try? self.text(path))?.contains(text) == true { return true }
            Thread.sleep(forTimeInterval: 0.5)
        }
        return false
    }

    private func element(_ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    private func text(_ path: String) throws -> String {
        try String(contentsOf: folder.appending(path: path), encoding: .utf8)
    }

    private func lines(_ text: String) -> [String] {
        text.split(separator: "\n").map(String.init).sorted()
    }

    private func companion(_ id: String) throws -> String {
        try text(".dom/cards/\(id).json")
    }

    private func screenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
