import XCTest

/// The rule sheet on a copy of `Fixture/Dom`: its two made-up From rules (Lichtwerke Europe → Apartment, Finanzamt →
/// Bank & Tax) and the Lindenstr. 12 card, whose policy number 40-112-993 is a rule on Apartment › Insurance.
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
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "rule-fits").firstMatch.waitForExistence(timeout: 5))
        screenshot("Rule sheet with two conditions")
        app.buttons["Save"].tap()

        XCTAssertTrue(app.buttons["From Finanzamt + type Notice, Bank & Tax"].waitForExistence(timeout: 5))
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
        let row = app.buttons["From Lichtwerke Europe, Apartment"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        let delete = app.buttons["Delete Rule"]
        scrollTo(delete)
        delete.tap()
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: row)
        wait(for: [gone], timeout: 5)
        XCTAssertEqual((try rulesFile()["rules"] as? [[String: Any]])?.map { $0["id"] as? String }, ["made-up-rule-finanzamt"])
    }

    // MARK: Helpers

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
