import XCTest

/// The folder home on cards, on a copy of `Fixture/Dom` (made-up letters and cards from `FixtureLetters`): Car has the VW
/// Golf (filled from its registration, two Kestrel policies and a TÜV report, a car tax the owner typed), a sold Opel
/// Corsa and a "New car: BMW 320d · B-CD 567?" from two letters; Apartment has Lindenstr. 12 from the lease and an
/// insurance letter not yet read for cards; Work's payslip isn't either. Every deadline is in 2035 or later, so the
/// tests don't age. British English, so dates read "30 Nov 2036".
final class FolderHomeTests: XCTestCase {
    private var folder: URL!
    private var app: XCUIApplication!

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

    func testCarHomeShowsTheCardsSections() {
        openFolder("Car")
        XCTAssertTrue(element("2 cars · 1 current").waitForExistence(timeout: 10))
        XCTAssertTrue(element("K-AB 1234 · 2019").exists)
        XCTAssertTrue(row("Insurance, Kestrel · €624.00. Cancel by 30 Nov 2036.").exists)
        XCTAssertTrue(row("Car details, VW Golf · K-AB 1234.").exists)
        XCTAssertTrue(row("TÜV, 1 Mar 2036.").exists)
        XCTAssertTrue(row("Car tax, €148.00.").exists)
        XCTAssertTrue(row("Service").exists)
        XCTAssertTrue(reveal(element("you typed this")).exists)
        XCTAssertTrue(reveal(link("from Kestrel insurance policy, Nov 2026")).exists)
        screenshot("Car home")
    }

    func testToCheckComingUpAndEarlier() {
        openFolder("Car")
        let toCheck = reveal(group("to-check"))
        XCTAssertTrue(element("New car: BMW 320d · B-CD 567?").exists)
        XCTAssertTrue(element("From 2 letters").exists)
        XCTAssertTrue(toCheck.buttons["Add car"].exists)
        XCTAssertTrue(toCheck.buttons["It's the VW Golf"].exists)
        let comingUp = reveal(group("coming-up"))
        XCTAssertTrue(comingUp.buttons["Book TÜV (VW Golf), 1 Mar 2036"].exists)
        XCTAssertTrue(comingUp.buttons["Last day to cancel Kestrel insurance (VW Golf), 30 Nov 2036"].exists)
        reveal(element("Earlier")).tap()
        XCTAssertTrue(reveal(element("K-XY 99 · sold 2023")).waitForExistence(timeout: 5))
        screenshot("Car to check, coming up and earlier")
    }

    func testAddCarMakesTheCardFromBothLetters() throws {
        openFolder("Car")
        reveal(group("to-check")).buttons["Add car"].tap()
        XCTAssertTrue(waitForGone(group("to-check")))
        XCTAssertTrue(reveal(element("BMW 320d")).waitForExistence(timeout: 10))
        XCTAssertTrue(element("3 cars · 2 current").exists)
        let card = try String(contentsOf: folder.appending(path: "Car/BMW 320d · B-CD 567.md"), encoding: .utf8)
        XCTAssertTrue(card.contains("Plate: B-CD 567"))
        XCTAssertTrue(card.contains("Insurer: HKV"), "The newer letter's values")
        XCTAssertTrue(try allDetails().allSatisfy { $0["cardQuestion"] == nil })
        screenshot("Added car")
    }

    func testItsTheGolfFillsItAndMakesNoCard() throws {
        openFolder("Car")
        reveal(group("to-check")).buttons["It's the VW Golf"].tap()
        XCTAssertTrue(waitForGone(group("to-check")))
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appending(path: "Car/BMW 320d · B-CD 567.md").path(percentEncoded: false)))
        XCTAssertTrue(try allDetails().allSatisfy { $0["cardQuestion"] == nil })
        XCTAssertTrue(row("Insurance, Kestrel · €624.00").exists, "Both letters are older than the Kestrel policy: history only")
    }

    func testARowOpensTheCardAndAValueItsLetter() {
        openFolder("Car")
        row("Insurance, Kestrel").tap()
        XCTAssertTrue(app.navigationBars["VW Golf"].waitForExistence(timeout: 5))
        XCTAssertTrue(element("Policy number").waitForExistence(timeout: 5))
        assertAtTop(field("Insurer", "Kestrel"))
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ AND value == %@", "Per year", "€624.00")).firstMatch.exists)
        screenshot("Card page")
        let source = link("from Kestrel insurance policy, Nov 2026")
        XCTAssertTrue(reveal(source).exists)
        source.tap()
        XCTAssertTrue(app.buttons["Open PDF"].waitForExistence(timeout: 5))
        let filled = link("Filled VW Golf › Insurance")
        XCTAssertTrue(reveal(filled).exists)
        screenshot("Letter that filled the card")
        filled.tap()
        XCTAssertTrue(app.navigationBars["VW Golf"].waitForExistence(timeout: 5))
        assertAtTop(field("Insurer", "Kestrel"))
        app.buttons["BackButton"].tap()
        XCTAssertTrue(app.buttons["Open PDF"].waitForExistence(timeout: 5), "Back returns to the letter")
        app.buttons["BackButton"].tap()
        XCTAssertTrue(app.navigationBars["VW Golf"].waitForExistence(timeout: 5))
    }

    func testApartmentAsksToReadItsOlderLetters() throws {
        openFolder("Apartment")
        XCTAssertTrue(element("Apartment now keeps one card per home. Read folder again to fill the cards from 1 older letter.").waitForExistence(timeout: 10))
        XCTAssertTrue(row("Lease, €1,450.00").exists)
        screenshot("Apartment asks to read again")

        let underApartment = try allDetails().filter { ($0["folder"] as? String)?.hasPrefix("Apartment/") == true }
        reveal(app.buttons["banner-read-folder-again"]).tap()
        let alert = app.alerts["Read \(underApartment.count) letters again?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons["Read \(underApartment.count) Letters Again"].tap()

        XCTAssertTrue(reveal(group("reading-again")).waitForExistence(timeout: 10))
        let asked = try allDetails().filter { $0["readCardsAgain"] != nil }
        XCTAssertEqual(Set(asked.compactMap { $0["id"] as? String }), Set(underApartment.compactMap { $0["id"] as? String }))
        XCTAssertTrue(waitForGone(group("read-again-banner")), "Reading again shows its progress instead")
        screenshot("Reading Apartment again")
    }

    func testASubfolderShowsTheCardsItsLettersFilled() {
        openFolder("Apartment")
        openSubfolder("Insurance")
        XCTAssertFalse(cardTitle("Lindenstr. 12").waitForExistence(timeout: 3), "What goes here names the card; its cards don't show it")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        openSubfolder("Rent")
        XCTAssertTrue(cardTitle("Lindenstr. 12").waitForExistence(timeout: 5))
    }

    func testSubfoldersAreOneListEndingInNewFolder() {
        openFolder("Car")
        XCTAssertTrue(subfolder("Insurance").exists)
        XCTAssertTrue(subfolder("Repairs & Service").exists, "The full name shows")
        XCTAssertTrue(reveal(app.buttons["new-folder"]).exists)
        XCTAssertFalse(app.buttons["New subfolder"].exists)
        screenshot("Car subfolders")
    }

    func testWhatGoesHereListsTheRulesAndAddsOne() throws {
        openFolder("Apartment")
        XCTAssertTrue(reveal(element("What goes here")).exists, "Under the folder's cards")
        XCTAssertTrue(reveal(app.buttons["Letters from Lichtwerke Europe"]).exists)
        XCTAssertTrue(subfolder("Insurance").label.contains("Letters that mention 40112993"), "A subfolder shows the rule that leads into it")
        screenshot("What goes here")
        let add = reveal(app.buttons["add-rule"])
        add.tap()
        let condition = app.buttons["add-condition"]
        XCTAssertTrue(condition.waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["Folder"].value as? String, "Apartment")
        condition.tap()
        app.buttons["From (sender)"].tap()
        let sender = app.textFields["Sender"]
        XCTAssertTrue(sender.waitForExistence(timeout: 5))
        sender.tap()
        sender.typeText("Stadtwerke")
        app.buttons["save-rule"].tap()
        XCTAssertTrue(app.buttons["Letters from Stadtwerke"].waitForExistence(timeout: 5))
        let data = try Data(contentsOf: folder.appending(path: ".dom/rules.json"))
        let rules = try XCTUnwrap((try JSONSerialization.jsonObject(with: data) as? [String: Any])?["rules"] as? [[String: Any]])
        XCTAssertEqual(rules.last?["name"] as? String, "Stadtwerke")
        XCTAssertEqual(rules.last?["folder"] as? String, "Apartment")
    }

    func testACompanyFolderWithAnAddresseeRuleOffersCompanyTopics() throws {
        let company = folder.appending(path: "Example Ventures UG", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: company, withIntermediateDirectories: true)
        let rulesURL = folder.appending(path: ".dom/rules.json")
        var rules = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(contentsOf: rulesURL)) as? [String: Any])
        var list = try XCTUnwrap(rules["rules"] as? [[String: Any]])
        list.append(["folder": "Example Ventures UG", "id": "made-up-rule-example-ventures", "kind": "to", "name": "Example Ventures"])
        rules["rules"] = list
        try JSONSerialization.data(withJSONObject: rules).write(to: rulesURL)
        app.terminate()
        app.launch()
        openFolder("Example Ventures UG")
        let use = reveal(app.buttons["use-company-topics"])
        XCTAssertTrue(use.exists)
        XCTAssertTrue(use.label.contains("Use company topics"))
        screenshot("Use company topics")
        use.tap()
        XCTAssertTrue(app.alerts.buttons["OK"].waitForExistence(timeout: 5))
        app.alerts.buttons["OK"].tap()
        XCTAssertFalse(app.buttons["use-company-topics"].waitForExistence(timeout: 2), "Gone once topics exist")
        screenshot("Folder page after company topics")
    }

    func testAFolderWithoutAnAddresseeRuleOffersNoCompanyTopics() throws {
        try FileManager.default.createDirectory(at: folder.appending(path: "Garden"), withIntermediateDirectories: true)
        app.terminate()
        app.launch()
        openFolder("Garden")
        XCTAssertFalse(app.buttons["use-company-topics"].waitForExistence(timeout: 2))
    }

    func testAThirdLevelFolderHasNoNewFolderRow() {
        openFolder("Car")
        openSubfolder("Insurance")
        let newFolder = reveal(app.buttons["new-folder"])
        XCTAssertTrue(newFolder.exists, "Level 2 holds a level 3 folder")
        newFolder.tap()
        let name = app.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.typeText("Claims\n")
        openSubfolder("Claims")
        XCTAssertTrue(element("Nothing in Claims yet").waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["new-folder"].exists, "Level 3 is the deepest")
    }

    func testAFolderWithoutCardsSaysSo() {
        openFolder("Work")
        openSubfolder("Norvik GmbH")
        XCTAssertTrue(element("Nothing on cards yet").waitForExistence(timeout: 5), "Its payslip waits for a full Read again, which reads it for cards too")
        XCTAssertTrue(element("fills a card for each employer from the letters you file here.").exists)
        XCTAssertFalse(group("read-again-banner").exists)
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "card-summary").count, 0)
        screenshot("Nothing on cards yet")
    }

    func testAddEditAndRemoveAFolderNote() throws {
        openFolder("Car")
        let edit = reveal(group("folder-note-edit"))
        XCTAssertEqual(edit.label, "Add a note")
        edit.tap()
        let field = app.textFields["folder-note-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["folder-note-save"].isEnabled)
        field.tap()
        field.typeText("All about the cars.")
        screenshot("Add a note")
        app.buttons["folder-note-save"].tap()

        let text = reveal(group("folder-note-text"))
        XCTAssertTrue(text.waitForExistence(timeout: 5))
        XCTAssertEqual(text.label, "All about the cars.")
        XCTAssertEqual(try note("Car"), "All about the cars.")
        XCTAssertEqual(reveal(group("folder-note-edit")).label, "Edit note")

        reveal(group("folder-note-edit")).tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(" Also parking.")
        app.buttons["folder-note-save"].tap()
        XCTAssertTrue(waitForGone(group("folder-note-field")))
        XCTAssertEqual(try note("Car"), "All about the cars. Also parking.")

        reveal(group("folder-note-edit")).tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 40))
        app.buttons["folder-note-save"].tap()
        XCTAssertTrue(waitForGone(group("folder-note-text")))
        XCTAssertEqual(try note("Car"), "")
        XCTAssertEqual(reveal(group("folder-note-edit")).label, "Add a note")
    }

    func testCancelLeavesTheNoteAsItWas() throws {
        openFolder("Car")
        reveal(group("folder-note-edit")).tap()
        let field = app.textFields["folder-note-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Not kept")
        app.buttons["folder-note-cancel"].tap()
        XCTAssertTrue(waitForGone(group("folder-note-field")))
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appending(path: ".dom/topics.json").path(percentEncoded: false)))
        XCTAssertEqual(reveal(group("folder-note-edit")).label, "Add a note")
    }

    func testASubfolderMadeInFilesHasNoNoteRow() {
        openFolder("Car")
        openSubfolder("Kestrel")
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "folder-note").count, 0)
    }

    // MARK: Helpers

    private func note(_ key: String) throws -> String? {
        let data = try Data(contentsOf: folder.appending(path: ".dom/topics.json"))
        let fields = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let notes = fields["notes"] as? [String: [String: Any]]
        return notes?[key]?["text"] as? String
    }

    private func field(_ label: String, _ value: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ AND value == %@", label, value)).firstMatch
    }

    /// The card opened at this line's section: it sits just under the navigation bar.
    private func assertAtTop(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), file: file, line: line)
        let bar = app.navigationBars.firstMatch.frame.maxY
        let atTop = expectation(for: NSPredicate { _, _ in element.isHittable && element.frame.minY < bar + 120 }, evaluatedWith: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [atTop], timeout: 5), .completed, "\(element.frame.minY) vs bar \(bar)", file: file, line: line)
    }

    private func row(_ label: String) -> XCUIElement {
        reveal(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch)
    }

    /// A subfolder row, not a card row whose section has the same name.
    private func subfolder(_ name: String) -> XCUIElement {
        reveal(app.buttons.matching(identifier: "subfolder").matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch)
    }

    private func cardTitle(_ title: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "card-title").matching(NSPredicate(format: "label == %@", title)).firstMatch
    }

    private func openSubfolder(_ name: String) {
        let folderRow = subfolder(name)
        XCTAssertTrue(folderRow.exists)
        folderRow.tap()
        XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout: 5))
    }

    private func link(_ label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", label)).firstMatch
    }

    private func group(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func openFolder(_ name: String) {
        app.descendants(matching: .any)["Tabs"].buttons["Folders"].tap()
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout: 5))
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

    private func element(_ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    private func allDetails() throws -> [[String: Any]] {
        let data = folder.appending(path: ".dom", directoryHint: .isDirectory)
        return try FileManager.default.contentsOfDirectory(at: data, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" && $0.lastPathComponent != "tidy.json" }
            .compactMap { try JSONSerialization.jsonObject(with: Data(contentsOf: $0)) as? [String: Any] }
    }

    private func screenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
