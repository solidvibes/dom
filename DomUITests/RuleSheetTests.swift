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
        let condition = app.buttons["add-condition"]
        if !condition.waitForExistence(timeout: 2) { add.tap() }
        XCTAssertTrue(condition.waitForExistence(timeout: 5))
        XCTAssertTrue(element("Add a condition to start.").exists)
        addCondition("From (sender)")
        let sender = app.textFields["Sender"]
        XCTAssertTrue(sender.waitForExistence(timeout: 5))
        sender.tap()
        sender.typeText("Finanzamt")
        addCondition("Mentions (words or a number)")
        let mentions = app.textFields["Words or a number"]
        mentions.tap()
        mentions.typeText("Steuer\n")
        XCTAssertTrue(element("Letters from Finanzamt that mention Steuer").exists, "The sentence on top")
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
        app.buttons["save-rule"].tap()

        XCTAssertTrue(app.buttons["Letters from Finanzamt that mention Steuer, Bank & Tax"].waitForExistence(timeout: 5))
        let file = try rulesFile()
        XCTAssertEqual((file["rules"] as? [[String: Any]])?.count, 2, "Older versions read only simple rules")
        let door = try XCTUnwrap((file["doors"] as? [[String: Any]])?.first)
        let when = try XCTUnwrap(door["when"] as? [String: Any])
        XCTAssertEqual(when["sender"] as? String, "Finanzamt")
        XCTAssertEqual(when["words"] as? String, "Steuer")
        XCTAssertEqual(door["folder"] as? String, "Bank & Tax")
    }

    func testDeleteFromTheSheet() throws {
        openSettings()
        let row = app.buttons["Letters from Lichtwerke Europe, Apartment"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        let delete = app.buttons["Delete rule"]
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
        XCTAssertTrue(app.buttons["part-from"].exists, "The sender is the one part")
        XCTAssertFalse(app.textFields["Name on the address"].exists)
        XCTAssertEqual(app.buttons["Folder"].value as? String, "Car, Insurance")
        let fits = app.descendants(matching: .any).matching(identifier: "rule-fits").firstMatch
        scrollTo(fits)
        XCTAssertTrue(fits.waitForExistence(timeout: 5), "The last section, under what else happens")
        screenshot("Rule sheet from a letter")
        addCondition("Mentions (words or a number)")
        let mentions = app.textFields["Words or a number"]
        mentions.tap()
        mentions.typeText("Lohn\n")
        let save = app.buttons["save-rule"]
        save.tap()

        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: save)
        wait(for: [gone], timeout: 5)
        let door = try XCTUnwrap((try rulesFile()["doors"] as? [[String: Any]])?.first)
        XCTAssertEqual(door["when"] as? [String: String], ["sender": "Norvik GmbH", "words": "Lohn"])
        XCTAssertEqual(door["folder"] as? String, "Car/Insurance")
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

    /// Opens "Add a condition" and picks `title`.
    private func addCondition(_ title: String) {
        let add = app.buttons["add-condition"]
        scrollTo(add)
        add.tap()
        let item = app.buttons[title]
        XCTAssertTrue(item.waitForExistence(timeout: 5))
        item.tap()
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
        let to = app.textFields["Name on the address"]
        XCTAssertTrue(to.waitForExistence(timeout: 5))
        XCTAssertTrue((to.value as? String)?.hasPrefix("Example Ventures") == true)
        app.buttons["save-rule"].tap()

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

/// An older rule with a Type part, written into a copy of `Fixture/Dom` before launch: the sheet keeps the part, saves it
/// back unchanged, and removes it on request.
final class RuleSheetKeptPartTests: XCTestCase {
    private var folder: URL!
    private var app: XCUIApplication!
    private static let door: [String: Any] = [
        "id": "made-up-door-kestrel", "created": "2026-01-05T10:00:00.000Z", "folder": "Car",
        "when": ["sender": "Kestrel", "type": "Invoice"],
    ]

    override func setUpWithError() throws {
        continueAfterFailure = false
        let fixture = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Fixture/Dom", directoryHint: .isDirectory)
        folder = FileManager.default.temporaryDirectory.appending(path: "DomFixture-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.copyItem(at: fixture, to: folder)
        var file = try rulesFile()
        file["doors"] = [Self.door]
        try JSONSerialization.data(withJSONObject: file).write(to: folder.appending(path: ".dom/rules.json"))
        app = XCUIApplication()
        app.launchArguments = ["-DomFolderPath", folder.path(percentEncoded: false), "-AppleLanguages", "(en-GB)", "-AppleLocale", "en_GB"]
        app.launch()
        let gear = app.buttons["Settings"]
        XCTAssertTrue(gear.waitForExistence(timeout: 10))
        gear.tap()
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    func testAnOlderRuleSavesBackUnchanged() throws {
        openRule()
        XCTAssertTrue(app.buttons["Remove Type is Invoice"].exists)
        XCTAssertTrue(element("Older rule parts still work.").exists)
        app.buttons["save-rule"].tap()
        XCTAssertTrue(app.buttons["Invoice letters from Kestrel, Car"].waitForExistence(timeout: 5))
        let door = try XCTUnwrap((try rulesFile()["doors"] as? [[String: Any]])?.first { $0["id"] as? String == "made-up-door-kestrel" })
        XCTAssertEqual(door["when"] as? [String: String], ["sender": "Kestrel", "type": "Invoice"])
        XCTAssertEqual(door["folder"] as? String, "Car")
    }

    func testRemovingAKeptPartKeepsTheRest() throws {
        openRule()
        app.buttons["Remove Type is Invoice"].tap()
        XCTAssertFalse(element("Older rule parts still work.").exists)
        app.buttons["save-rule"].tap()
        XCTAssertTrue(app.buttons["Letters from Kestrel, Car"].waitForExistence(timeout: 5))
        let file = try rulesFile()
        let doors = (file["doors"] as? [[String: Any]]) ?? []
        XCTAssertFalse(doors.contains { ($0["when"] as? [String: Any])?["type"] != nil }, "The type is gone")
    }

    private func openRule() {
        let row = app.buttons["Invoice letters from Kestrel, Car"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(app.textFields["Sender"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["Sender"].value as? String, "Kestrel")
    }

    private func rulesFile() throws -> [String: Any] {
        let data = try Data(contentsOf: folder.appending(path: ".dom/rules.json"))
        return try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func element(_ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }
}
