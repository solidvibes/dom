import XCTest

/// The Me page, on a copy of `Fixture/Dom`: Other's Me card holds Alex Example and Lindenstr. 12 from a made-up
/// Meldebescheinigung filed in Other, an earlier address in Augsburg and an ID card the owner typed; the cars and the
/// home come from Car and Apartment. British English, so dates read "3 Mar 2031".
final class MeTests: XCTestCase {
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

    func testTheInitialsButtonOpensMe() {
        let button = app.buttons["me-button"]
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        XCTAssertEqual(button.label, "Me")
        XCTAssertGreaterThanOrEqual(button.frame.height, 44)
        button.tap()
        XCTAssertTrue(app.navigationBars["Me"].waitForExistence(timeout: 5))
        XCTAssertTrue(element("Alex Example").exists)
        XCTAssertTrue(row("ID card", value: "Number: L01X00T47. Expires on: 3 Mar 2031.").exists)
        XCTAssertTrue(row("Lindenstr. 12, 10115 Berlin", value: "Moved in: 1 Aug 2023.").exists)
        XCTAssertTrue(row("Hauptstraße 3, Augsburg", value: "Moved in: 1 Apr 2018. Moved out: 31 Jul 2023.").exists)
        XCTAssertTrue(row("VW Golf", value: "Plate: K-AB 1234.").exists)
        XCTAssertTrue(row("Opel Corsa · sold 2023", value: "Plate: K-XY 99.").exists)
        XCTAssertTrue(row("Lindenstr. 12", value: "Address: Lindenstr. 12, 10115 Berlin. Size (m²): 72 square metres.").exists)
        screenshot("Me")
    }

    func testARowOpensTheCardAtItsSection() {
        openMe()
        row("ID card").tap()
        XCTAssertTrue(field("Number", "L01X00T47").waitForExistence(timeout: 5))
        XCTAssertTrue(field("Expires on", "3 Mar 2031").exists)
        XCTAssertFalse(app.buttons["me-row"].exists, "The card page, not the Me page")
        screenshot("Me card at ID card")
    }

    /// The source line is the on-screen twin of the row's "Open letter" action, which UI tests can't call.
    func testTheSourceOpensItsLetter() {
        openMe()
        XCTAssertTrue(element("you typed this").exists, "The ID card is the owner's")
        let source = reveal(app.buttons.matching(NSPredicate(format: "identifier == 'me-source' AND label CONTAINS %@", "Bürgeramt Mitte")).firstMatch)
        XCTAssertTrue(source.exists)
        XCTAssertEqual(source.label, "from Bürgeramt Mitte registration certificate, Aug 2023")
        source.tap()
        XCTAssertTrue(app.buttons["Open PDF"].waitForExistence(timeout: 5))
    }

    private func field(_ label: String, _ value: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ AND value == %@", label, value)).firstMatch
    }

    private func openMe() {
        let button = app.buttons["me-button"]
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        button.tap()
        XCTAssertTrue(app.navigationBars["Me"].waitForExistence(timeout: 5))
    }

    private func row(_ label: String, value: String? = nil) -> XCUIElement {
        let predicate = value.map { NSPredicate(format: "identifier == 'me-row' AND label == %@ AND value == %@", label, $0) }
            ?? NSPredicate(format: "identifier == 'me-row' AND label == %@", label)
        return reveal(app.buttons.matching(predicate).firstMatch)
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
