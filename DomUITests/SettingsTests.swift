import XCTest

/// Settings on a copy of `Fixture/Dom`: its two made-up From rules (Lichtwerke Europe → Apartment, then Finanzamt →
/// Bank & Tax), the starter topics (Car › Insurance made with 2 letters, Car › Repairs & Service with 1) and no Dom
/// Sorter heartbeat. Upcoming reads the made-up calendar.
final class SettingsTests: XCTestCase {
    private var folder: URL!
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        let fixture = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Fixture/Dom", directoryHint: .isDirectory)
        folder = FileManager.default.temporaryDirectory.appending(path: "DomFixture-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.copyItem(at: fixture, to: folder)
        app = XCUIApplication()
        app.launchArguments = [
            "-DomFolderPath", folder.path(percentEncoded: false), "-DomCalendarFixture", "YES",
            "-AppleLanguages", "(en-GB)", "-AppleLocale", "en_GB", "-recentFolders", "()",
        ]
        app.launch()
        let gear = app.buttons["Settings"]
        XCTAssertTrue(gear.waitForExistence(timeout: 10))
        gear.tap()
        XCTAssertTrue(element("Sorting rules").waitForExistence(timeout: 5))
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    func testShowsRulesTopicsAndDomSorter() {
        XCTAssertTrue(app.buttons["Letters from Lichtwerke Europe, Apartment"].exists)
        XCTAssertTrue(app.buttons["Letters from Finanzamt, Bank & Tax"].exists)
        XCTAssertTrue(element("Rules follow your folders.").exists)
        let card = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Letters that mention 40112993")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5), "The Lindenstr. 12 card's policy number is a rule")
        XCTAssertTrue((card.value as? String)?.contains("From your Lindenstr. 12 card") == true)
        screenshot("Settings")
        scrollTo(element("Topics for every employer"))
        XCTAssertTrue(element("Topics for every employer").exists)
        scrollTo(element("Not seen yet"))
        XCTAssertTrue(element("Not seen yet").exists)
    }

    func testAddARule() throws {
        let add = app.buttons["Add a rule…"]
        add.tap()
        let condition = app.buttons["add-condition"]
        // A tap while the Settings sheet is still rising is dropped.
        if !condition.waitForExistence(timeout: 2) { add.tap() }
        XCTAssertTrue(condition.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["save-rule"].isEnabled)
        condition.tap()
        app.buttons["From (sender)"].tap()
        let name = app.textFields["Sender"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("HKV\n")
        app.buttons["Folder"].tap()
        let search = app.searchFields["Search folders"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        // The exact header: the Inbox cards behind the sheets say "Suggested folder: …".
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Suggested")).firstMatch.exists)
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "New folder")).firstMatch.exists)
        search.tap()
        search.typeText("car ins")
        let found = app.buttons["Car, Insurance"]
        XCTAssertTrue(found.waitForExistence(timeout: 5))
        found.tap()
        app.buttons["Choose"].tap()
        screenshot("New rule")
        app.buttons["save-rule"].tap()

        XCTAssertTrue(app.buttons["Letters from HKV, Car, Insurance"].waitForExistence(timeout: 5))
        let rules = try rules()
        XCTAssertEqual(rules.count, 3)
        XCTAssertEqual(rules.last?["name"] as? String, "HKV")
        XCTAssertEqual(rules.last?["kind"] as? String, "from")
        XCTAssertEqual(rules.last?["folder"] as? String, "Car/Insurance")
    }

    func testChangeFromToFor() throws {
        app.buttons["Letters from Finanzamt, Bank & Tax"].tap()
        let verb = app.buttons["part-from"]
        XCTAssertTrue(verb.waitForExistence(timeout: 5))
        verb.tap()
        app.buttons["for"].tap()
        XCTAssertEqual(app.textFields["Name on the address"].value as? String, "Finanzamt", "The name moves with the verb")
        app.buttons["save-rule"].tap()
        XCTAssertTrue(app.buttons["Letters for Finanzamt, Bank & Tax"].waitForExistence(timeout: 5))
        let rules = try rules()
        XCTAssertEqual(rules.count, 2)
        XCTAssertEqual(rules.first?["id"] as? String, "made-up-rule-finanzamt", "Still a simple rule with its id; a To rule ranks first")
        XCTAssertEqual(rules.first?["kind"] as? String, "to")
    }

    func testDeleteARule() throws {
        let row = app.buttons["Letters from Lichtwerke Europe, Apartment"]
        row.swipeLeft()
        let delete = app.buttons["Delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        delete.tap()
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: row)
        wait(for: [gone], timeout: 5)
        XCTAssertEqual(try rules().map { $0["id"] as? String }, ["made-up-rule-finanzamt"])
    }

    func testAddATopicWritesOnlyTheList() throws {
        let health = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Health")).firstMatch
        scrollTo(health)
        health.tap()
        XCTAssertTrue(element("Results & Prescriptions").waitForExistence(timeout: 5))
        app.buttons["Add topic…"].tap()
        let name = app.alerts.textFields.firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.typeText("Dentist")
        app.alerts.buttons["Add Topic"].tap()

        XCTAssertTrue(element("Dentist").waitForExistence(timeout: 5))
        screenshot("Topics in Health")
        let topics = try XCTUnwrap(try topicsFile()["topics"] as? [String: [String]])
        XCTAssertEqual(topics["Health"]?.last, "Dentist")
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appending(path: "Health/Dentist").path(percentEncoded: false)))
    }

    func testRenameAMadeTopicMovesItsFolder() throws {
        openTopics("Car")
        let insurance = app.staticTexts["Insurance"]
        XCTAssertTrue(insurance.waitForExistence(timeout: 5))
        insurance.press(forDuration: 1)
        app.buttons["Rename…"].tap()
        let name = app.alerts.textFields.firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 12) + "Car insurance")
        XCTAssertTrue(app.alerts.staticTexts["The folder and its 2 letters move with it."].exists)
        screenshot("Rename a topic")
        let rename = app.alerts.buttons["Rename"]
        rename.tap()
        if !waitForGone(rename) { rename.tap() }

        XCTAssertTrue(app.staticTexts["Car insurance"].waitForExistence(timeout: 10))
        XCTAssertEqual(try names(in: "Car/Car insurance").count, 2)
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appending(path: "Car/Insurance").path(percentEncoded: false)))
        let removed = try topicsFile()["removed"] as? [String: [String: String]]
        XCTAssertEqual(removed?["Car"].map { Array($0.keys) }, ["Insurance"])
    }

    func testAddEditAndRemoveATopicNote() throws {
        openTopics("Car")
        let insurance = app.staticTexts["Insurance"]
        XCTAssertTrue(insurance.waitForExistence(timeout: 5))
        insurance.press(forDuration: 1)
        app.buttons["Edit note…"].tap()
        let field = app.textFields["folder-note-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("All car insurance, also breakdown cover.")
        app.buttons["folder-note-save"].tap()
        XCTAssertTrue(app.staticTexts["topic-note-Insurance"].waitForExistence(timeout: 5))
        XCTAssertEqual(try note("Car/Insurance"), "All car insurance, also breakdown cover.")
        screenshot("A topic note")

        insurance.press(forDuration: 1)
        app.buttons["Edit note…"].tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 60))
        app.buttons["folder-note-save"].tap()
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: app.staticTexts["topic-note-Insurance"])
        wait(for: [gone], timeout: 5)
        XCTAssertEqual(try note("Car/Insurance"), "")
    }

    func testAddAndEditAFolderNoteAtTheTop() throws {
        openTopics("Car")
        let row = app.buttons["area-note"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertEqual(row.value as? String, "No note")
        row.tap()
        let field = app.textFields["folder-note-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Everything about my cars.")
        app.buttons["folder-note-save"].tap()
        let saved = expectation(for: NSPredicate(format: "value == %@", "Everything about my cars."), evaluatedWith: row)
        wait(for: [saved], timeout: 5)
        XCTAssertEqual(try note("Car"), "Everything about my cars.")
    }

    func testRemoveAMadeTopicKeepsItsFolder() throws {
        openTopics("Car")
        let repairs = app.staticTexts["Repairs & Service"]
        XCTAssertTrue(repairs.waitForExistence(timeout: 5))
        repairs.press(forDuration: 1)
        app.buttons["Remove"].tap()
        XCTAssertTrue(element("Stop suggesting Repairs & Service?").waitForExistence(timeout: 5))
        XCTAssertTrue(element("The folder Car › Repairs & Service stays with its 1 letter.").exists)
        app.buttons["Stop Suggesting"].tap()

        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: repairs)
        wait(for: [gone], timeout: 5)
        XCTAssertEqual(try names(in: "Car/Repairs & Service").count, 1)
        let removed = try topicsFile()["removed"] as? [String: [String: String]]
        XCTAssertEqual(removed?["Car"].map { Array($0.keys) }, ["Repairs & Service"])
    }

    func testCalendarsAndListsOpensShowInUpcoming() {
        let calendars = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Calendars and lists")).firstMatch
        scrollTo(calendars)
        calendars.tap()
        XCTAssertTrue(app.navigationBars["Show in Upcoming"].waitForExistence(timeout: 5))
    }

    func testCompanyTopicsFillAnEmptyTopicsScreen() throws {
        try FileManager.default.createDirectory(at: folder.appending(path: "Example Ventures UG"), withIntermediateDirectories: true)
        app.terminate()
        app.launch()
        app.buttons["Settings"].tap()
        XCTAssertTrue(element("Sorting rules").waitForExistence(timeout: 10))
        openTopics("Example Ventures UG")
        XCTAssertTrue(element("No topics yet.").exists)
        let use = app.buttons["use-company-topics"]
        XCTAssertTrue(use.waitForExistence(timeout: 5))
        screenshot("Topics before company topics")
        use.tap()
        XCTAssertTrue(app.alerts.buttons["OK"].waitForExistence(timeout: 5))
        app.alerts.buttons["OK"].tap()
        XCTAssertTrue(app.staticTexts["Invoices & Receipts"].waitForExistence(timeout: 5))
        screenshot("Topics after company topics")
        XCTAssertFalse(app.buttons["use-company-topics"].exists)
        let topics = try XCTUnwrap(try topicsFile()["topics"] as? [String: [String]])
        XCTAssertEqual(topics["Example Ventures UG"], ["Tax", "Accounting", "Bank", "Registry & Legal", "Contracts", "Invoices & Receipts"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appending(path: "Example Ventures UG/Tax").path(percentEncoded: false)))
    }

    // MARK: Helpers

    private func openTopics(_ area: String) {
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", area)).firstMatch
        scrollTo(row)
        row.tap()
        XCTAssertTrue(app.navigationBars[area].waitForExistence(timeout: 5))
    }

    private func topicsFile() throws -> [String: Any] {
        let data = try Data(contentsOf: folder.appending(path: ".dom/topics.json"))
        return try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func note(_ key: String) throws -> String? {
        let notes = try topicsFile()["notes"] as? [String: [String: Any]]
        return notes?[key]?["text"] as? String
    }

    private func names(in path: String) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.appending(path: path).path(percentEncoded: false)).filter { !$0.hasPrefix(".") }
    }

    private func rules() throws -> [[String: Any]] {
        let data = try Data(contentsOf: folder.appending(path: ".dom/rules.json"))
        let object = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        return try XCTUnwrap(object["rules"] as? [[String: Any]])
    }

    /// The first tap on an alert button can be taken by the keyboard's text suggestion.
    private func waitForGone(_ element: XCUIElement) -> Bool {
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: element)
        return XCTWaiter.wait(for: [gone], timeout: 2) == .completed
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
