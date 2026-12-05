import XCTest

/// "Not for you?" on a copy of `Fixture/Dom`: Alex Example owns the folder (Other's Me card), and a made-up Sportverein
/// Example letter in Inbox is addressed to Jamie Muster, with no to-do or due date, so answering makes nothing in
/// Reminders or Calendar.
final class NotForYouTests: XCTestCase {
    private static let letterID = "252fa7bfd172e996265e882485c8fb574a7e878d3f4373d5c02c7ecd41b9b072"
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

    func testTheInboxAsksAndTheLineLeadsToTheQuestion() {
        let line = app.buttons["not-for-you-line"]
        XCTAssertTrue(line.waitForExistence(timeout: 10))
        XCTAssertEqual(line.label, "1 letter asks: Not for you?")
        line.tap()
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        XCTAssertTrue(element("This letter is addressed to Jamie Muster. Dom made no reminder and filled no card.").exists)
        XCTAssertTrue(app.buttons["It's for me"].exists)
        XCTAssertTrue(app.buttons["Not mine, keep it"].exists)
        screenshot("Not for you? in Inbox")

        card("Sportverein Example").tap()
        XCTAssertTrue(app.buttons["Open PDF"].waitForExistence(timeout: 5))
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        screenshot("Not for you? on the letter")
    }

    func testNotMineHidesTheQuestionAndSaysWhoItIsFor() throws {
        reveal()
        app.buttons["Not mine, keep it"].tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 10))
        XCTAssertFalse(app.buttons["not-for-you-line"].exists)
        XCTAssertTrue(element("For Jamie Muster").waitForExistence(timeout: 5))
        XCTAssertEqual(try forYou(), "no")
        screenshot("Not mine")

        card("Sportverein Example").tap()
        XCTAssertTrue(app.descendants(matching: .any)["for-line"].waitForExistence(timeout: 5))
        app.buttons["More"].tap()
        XCTAssertTrue(app.buttons["It's for me"].waitForExistence(timeout: 5))
    }

    func testItsForMeOffersUndoThatAsksAgain() throws {
        reveal()
        app.buttons["It's for me"].tap()
        let undo = app.buttons["Undo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        XCTAssertTrue(question.waitForNonExistence(timeout: 5))
        XCTAssertEqual(try forYou(), "yes")
        screenshot("It's for me")

        undo.tap()
        XCTAssertTrue(question.waitForExistence(timeout: 10), "Asks again where it was; the Inbox line may be scrolled away")
        XCTAssertEqual(try forYou(), "asking")
    }

    // MARK: Helpers

    private var question: XCUIElement {
        app.descendants(matching: .any)["not-for-you"]
    }

    private func reveal() {
        let line = app.buttons["not-for-you-line"]
        XCTAssertTrue(line.waitForExistence(timeout: 10))
        line.tap()
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        let mine = app.buttons["Not mine, keep it"]
        var tries = 0
        while !mine.isHittable && tries < 6 {
            app.swipeUp()
            tries += 1
        }
    }

    private func forYou() throws -> String? {
        let data = try Data(contentsOf: folder.appending(path: ".dom/\(Self.letterID).json"))
        let object = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        return object["forYou"] as? String
    }

    private func card(_ sender: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", sender)).firstMatch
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
