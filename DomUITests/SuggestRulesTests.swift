import XCTest

/// Suggest rules on a letter's Filing, on a copy of `Fixture/Dom`: the filed HKV letter in Car, whose text shares
/// "Schadenfreiheitsklasse" with the two Kestrel letters in Car › Kestrel, and the ready Finanzamt letter, whose sender
/// already has a rule on Bank & Tax.
final class SuggestRulesTests: XCTestCase {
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

    func testTickTwoAndAddWritesBoth() throws {
        app.descendants(matching: .any)["Tabs"].buttons["Folders"].tap()
        let car = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Car")).firstMatch
        XCTAssertTrue(car.waitForExistence(timeout: 10))
        car.tap()
        let letter = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "HKV")).firstMatch
        for _ in 0..<6 where !letter.isHittable { app.swipeUp() }
        letter.tap()
        openSuggestRules()
        XCTAssertTrue(element("For Car").exists)
        let sender = app.buttons["Letters from HKV"]
        let word = app.buttons["Letters that mention Schadenfreiheitsklasse"]
        XCTAssertTrue(sender.waitForExistence(timeout: 5))
        XCTAssertTrue(word.waitForExistence(timeout: 5), "A word two other letters in Car have, and none outside it")
        let add = app.buttons["add-suggested-rules"]
        XCTAssertFalse(add.isEnabled, "Nothing is ticked at first")
        sender.tap()
        word.tap()
        XCTAssertEqual(add.label, "Add 2 rules")
        add.tap()

        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: add)
        wait(for: [gone], timeout: 5)
        let file = try rulesFile()
        let rules = try XCTUnwrap(file["rules"] as? [[String: Any]])
        XCTAssertTrue(rules.contains { $0["name"] as? String == "HKV" && $0["folder"] as? String == "Car" })
        let doors = try XCTUnwrap(file["doors"] as? [[String: Any]])
        XCTAssertTrue(doors.contains { ($0["when"] as? [String: Any])?["words"] as? String == "Schadenfreiheitsklasse" && $0["folder"] as? String == "Car" })
    }

    func testARuleAlreadyThereCantBeTicked() {
        let letter = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Finanzamt")).firstMatch
        XCTAssertTrue(letter.waitForExistence(timeout: 10))
        letter.tap()
        openSuggestRules()
        let row = app.buttons["Letters from Finanzamt"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertEqual(row.value as? String, "Already a rule")
        XCTAssertFalse(row.isEnabled)
    }

    private func openSuggestRules() {
        let open = app.buttons["suggest-rules"]
        for _ in 0..<6 where !open.isHittable { app.swipeUp() }
        XCTAssertTrue(open.isEnabled)
        open.tap()
        XCTAssertTrue(app.buttons["add-suggested-rules"].waitForExistence(timeout: 5))
    }

    private func rulesFile() throws -> [String: Any] {
        let data = try Data(contentsOf: folder.appending(path: ".dom/rules.json"))
        return try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func element(_ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }
}
