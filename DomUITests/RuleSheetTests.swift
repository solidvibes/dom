import XCTest

/// The rule sheet, from Settings and from "Make this a rule…", and the folder list's Recent, on a copy of `Fixture/Dom`:
/// its two made-up From rules (Lichtwerke Europe → Apartment, Finanzamt → Bank & Tax, which made the ready Finanzamt
/// letter's suggestion) and the Lindenstr. 12 card, whose policy number 40-112-993 is a rule on Apartment › Insurance.
/// Recent starts empty on each launch.
final class RuleSheetTests: XCTestCase {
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

    // MARK: From Settings

    func testARuleWithTwoConditionsIsSavedForNewerVersionsOnly() throws {
        openSettings()
        let add = app.buttons["Add a rule…"]
        add.tap()
        let sender = app.textFields["Sender"]
        if !sender.waitForExistence(timeout: 2) { add.tap() }
        XCTAssertTrue(sender.waitForExistence(timeout: 5))
        sender.tap()
        sender.typeText("Finanzamt")
        let type = app.textFields["Type"]
        type.tap()
        type.typeText("Notice")
        XCTAssertTrue(app.switches["Type"].exists)
        app.buttons["Folder"].tap()
        let search = app.searchFields["Search folders"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("bank")
        let found = app.buttons["Bank & Tax"]
        XCTAssertTrue(found.waitForExistence(timeout: 5))
        found.tap()
        app.buttons["Choose"].tap()
        let fits = app.descendants(matching: .any).matching(identifier: "rule-fits").firstMatch
        scrollTo(fits)
        XCTAssertTrue(fits.waitForExistence(timeout: 5))
        screenshot("Rule sheet with two conditions")
        app.buttons["Save"].tap()

        XCTAssertTrue(app.buttons["Notice letters from Finanzamt, Bank & Tax"].waitForExistence(timeout: 5))
        let file = try rulesFile()
        XCTAssertEqual((file["rules"] as? [[String: Any]])?.count, 2, "Older versions read only simple rules")
        let door = try XCTUnwrap((file["doors"] as? [[String: Any]])?.first)
        let when = try XCTUnwrap(door["when"] as? [String: Any])
        XCTAssertEqual(when["sender"] as? String, "Finanzamt")
        XCTAssertEqual(when["type"] as? String, "Notice")
        XCTAssertEqual(door["folder"] as? String, "Bank & Tax")
    }

    func testDeleteFromTheSheet() throws {
        openSettings()
        let row = app.buttons["Letters from Lichtwerke Europe, Apartment"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        let delete = app.buttons["Delete Rule"]
        scrollTo(delete)
        delete.tap()
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: row)
        wait(for: [gone], timeout: 5)
        XCTAssertEqual((try rulesFile()["rules"] as? [[String: Any]])?.map { $0["id"] as? String }, ["made-up-rule-finanzamt"])
    }

    // MARK: From a letter

    func testTheHintOpensASheetPrefilledFromTheLetter() throws {
        open("Norvik GmbH")
        XCTAssertFalse(hint.exists, "No hint for Dom's own pick")
        pick(search: "car ins", result: "Car, Insurance")
        XCTAssertTrue(hint.waitForExistence(timeout: 5))
        XCTAssertTrue(element("Dom suggested Work › Norvik GmbH › Payroll.").exists)
        screenshot("Make this a rule")
        hint.tap()
        let sender = app.textFields["Sender"]
        XCTAssertTrue(sender.waitForExistence(timeout: 5))
        XCTAssertEqual(sender.value as? String, "Norvik GmbH")
        XCTAssertEqual(app.switches["From"].value as? String, "1", "The sender is ticked")
        XCTAssertEqual(app.buttons["Folder"].value as? String, "Car, Insurance")
        let fits = app.descendants(matching: .any).matching(identifier: "rule-fits").firstMatch
        scrollTo(fits)
        XCTAssertTrue(fits.waitForExistence(timeout: 5), "The last section, under what else happens")
        screenshot("Rule sheet from a letter")
        app.buttons["Save"].tap()

        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: hint)
        wait(for: [gone], timeout: 5)
        let rules = try XCTUnwrap(try rulesFile()["rules"] as? [[String: Any]])
        XCTAssertEqual(rules.count, 3)
        XCTAssertEqual(rules.last?["name"] as? String, "Norvik GmbH")
        XCTAssertEqual(rules.last?["folder"] as? String, "Car/Insurance")
    }

    func testFilingAsSuggestedShowsNoHint() {
        open("Norvik GmbH")
        let fileButton = app.buttons["File in Payroll"]
        scrollTo(fileButton)
        XCTAssertFalse(hint.exists)
        fileButton.tap()
        XCTAssertTrue(element("Ready to file, 3").waitForExistence(timeout: 10))
    }

    func testTheRuleMark() {
        XCTAssertTrue(element("Suggested folder: Bank & Tax. From your rule.").waitForExistence(timeout: 10))
        open("Finanzamt")
        let mark = element("Suggested by your rule: Letters from Finanzamt")
        scrollTo(mark)
        XCTAssertTrue(mark.waitForExistence(timeout: 5))
        screenshot("Filing names the rule")
    }

    func testRecentShowsTheLastFolder() {
        open("Norvik GmbH")
        let fileButton = app.buttons["File in Payroll"]
        scrollTo(fileButton)
        fileButton.tap()
        XCTAssertTrue(element("Ready to file, 3").waitForExistence(timeout: 10))

        open("Lichtwerke")
        let row = app.buttons["Folder: Apartment"]
        scrollTo(row)
        row.tap()
        XCTAssertTrue(element("Recent").waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Work, Norvik GmbH, Payroll"].exists)
        screenshot("Folder list with Recent")
    }

    // MARK: Helpers

    private var hint: XCUIElement {
        app.buttons["rule-hint"]
    }

    private func open(_ sender: String) {
        let card = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", sender)).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        card.tap()
    }

    /// Opens the folder list from the letter's Filing, types `search` and chooses the result labelled `result`.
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
        app.buttons["Choose"].tap()
    }

    private func openSettings() {
        let gear = app.buttons["Settings"]
        XCTAssertTrue(gear.waitForExistence(timeout: 10))
        gear.tap()
        XCTAssertTrue(element("Sorting rules").waitForExistence(timeout: 5))
    }

    private func rulesFile() throws -> [String: Any] {
        let data = try Data(contentsOf: folder.appending(path: ".dom/rules.json"))
        return try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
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

/// "Make this a rule…" for a letter addressed to a made-up company, filed into its folder, on a copy of `Fixture/DomNumbers`:
/// the sheet starts from the addressee.
final class RuleSheetToTests: XCTestCase {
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

    func testACompanyLetterStartsFromTheAddressee() throws {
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
        app.buttons["Choose"].tap()
        let hint = app.buttons["rule-hint"]
        scroll(to: hint)
        hint.tap()
        let to = app.switches["To"]
        XCTAssertTrue(to.waitForExistence(timeout: 5))
        XCTAssertEqual(to.value as? String, "1")
        app.buttons["Save"].tap()

        let saved = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: to)
        wait(for: [saved], timeout: 5)
        let data = try Data(contentsOf: folder.appending(path: ".dom/rules.json"))
        let object = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let rules = try XCTUnwrap(object["rules"] as? [[String: Any]])
        XCTAssertEqual(rules.last?["kind"] as? String, "to")
        XCTAssertEqual(rules.last?["folder"] as? String, "Example Ventures")
    }

    private func scroll(to element: XCUIElement) {
        var tries = 0
        while !element.isHittable && tries < 6 {
            app.swipeUp()
            tries += 1
        }
    }
}
