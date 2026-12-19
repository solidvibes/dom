import XCTest

/// "What Dom read" on a letter page: on a copy of `Fixture/Dom` (made-up letters) whose Lichtwerke bill has had its IBAN
/// and BIC taken out, so the IBAN says "Not found". Adds a bad IBAN (refused), then a good one, and checks the row and
/// the corrections file.
final class CorrectFieldsTests: XCTestCase {
    private static let billID = "0207f0cdceb6f69fcdc6eda852dbfdc63dff309dbf09418fb0337cb0121f3f33"
    private var folder: URL!
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        let fixture = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Fixture/Dom", directoryHint: .isDirectory)
        folder = FileManager.default.temporaryDirectory.appending(path: "DomFixture-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.copyItem(at: fixture, to: folder)
        let url = folder.appending(path: ".dom/\(Self.billID).json")
        var details = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        var payment = try XCTUnwrap(details["paymentDetails"] as? [String: Any])
        payment["iban"] = nil
        payment["bic"] = nil
        details["paymentDetails"] = payment
        try JSONSerialization.data(withJSONObject: details, options: [.prettyPrinted, .sortedKeys]).write(to: url)
        app = XCUIApplication()
        app.launchArguments = ["-DomFolderPath", folder.path(percentEncoded: false), "-AppleLanguages", "(en-GB)", "-AppleLocale", "en_GB"]
        app.launch()
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    func testAddingAnIBANAndCorrectingTheReference() throws {
        let card = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Lichtwerke")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        card.tap()

        let iban = field("iban")
        scrollTo(iban)
        XCTAssertEqual(iban.label, "IBAN, not found")
        iban.tap()

        let text = app.textFields["field-text"]
        XCTAssertTrue(text.waitForExistence(timeout: 5))
        text.tap()
        text.typeText("DE89 3704 0044 0532 0130 01")
        XCTAssertTrue(app.staticTexts["This IBAN doesn't check out. Check it against the letter."].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["save-field"].isEnabled)

        text.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 2) + "00")
        XCTAssertTrue(app.buttons["save-field"].isEnabled)
        app.buttons["save-field"].tap()

        XCTAssertTrue(field("iban").waitForExistence(timeout: 5))
        XCTAssertEqual(field("iban").label, "IBAN, DE89 3704 0044 0532 0130 00, you corrected this")
        let file = folder.appending(path: ".dom/corrections/\(Self.billID).json")
        let written = try String(contentsOf: file, encoding: .utf8)
        XCTAssertTrue(written.contains("DE89370400440532013000"))
        XCTAssertFalse(written.contains("sender"), "Only the corrected field is written")
    }

    private func field(_ name: String) -> XCUIElement {
        app.descendants(matching: .any)["read-field-\(name)"]
    }

    private func scrollTo(_ element: XCUIElement) {
        var tries = 0
        while !element.isHittable && tries < 12 {
            app.swipeUp()
            tries += 1
        }
    }
}
