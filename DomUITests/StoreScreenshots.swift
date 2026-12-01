import XCTest

/// The raw store screenshots, on a copy of the sample letters (`Samples/Dom`) and the made-up calendar, in US English.
/// Skipped unless `scripts/screenshots.sh` runs it: it passes `TEST_RUNNER_DOM_SHOTS`, the folder the PNGs go to.
final class StoreScreenshots: XCTestCase {
    private var folder: URL!
    private var app: XCUIApplication!
    private var output: URL!

    override func setUpWithError() throws {
        let path = ProcessInfo.processInfo.environment["DOM_SHOTS"]
        try XCTSkipIf(path == nil, "Only scripts/screenshots.sh takes the store screenshots.")
        continueAfterFailure = false
        output = URL(filePath: path!, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let samples = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Samples/Dom", directoryHint: .isDirectory)
        folder = FileManager.default.temporaryDirectory.appending(path: "DomShots-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.copyItem(at: samples, to: folder)
        app = XCUIApplication()
        app.launchArguments = [
            "-DomFolderPath", folder.path(percentEncoded: false), "-DomCalendarFixture", "YES", "-DomStoreLook", "YES",
            "-AppleLanguages", "(en-US)", "-AppleLocale", "en_US",
        ]
        app.launch()
    }

    override func tearDownWithError() throws {
        if let folder { try? FileManager.default.removeItem(at: folder) }
    }

    func testStoreScreenshots() throws {
        XCTAssertTrue(tabs.waitForExistence(timeout: 15))
        tabs.buttons["Inbox"].tap()
        XCTAssertTrue(element("Ready to file").waitForExistence(timeout: 15))
        settle()
        try capture("01-inbox")

        let letter = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Tallow Creek")).firstMatch
        XCTAssertTrue(letter.waitForExistence(timeout: 5))
        letter.tap()
        XCTAssertTrue(app.navigationBars.buttons["Inbox"].waitForExistence(timeout: 10))
        settle()
        try capture("02-letter")
        app.navigationBars.buttons["Inbox"].tap()

        tabs.buttons["Upcoming"].tap()
        XCTAssertTrue(element("Dentist").waitForExistence(timeout: 10))
        settle()
        try capture("04-upcoming")

        tabs.buttons["Folders"].tap()
        let car = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Car")).firstMatch
        XCTAssertTrue(car.waitForExistence(timeout: 10))
        car.tap()
        XCTAssertTrue(app.navigationBars["Car"].waitForExistence(timeout: 5))
        settle()
        try capture("03-folder")
        app.navigationBars["Car"].buttons.firstMatch.tap()

        tabs.buttons["Inbox"].tap()
        let gear = app.buttons["Settings"]
        XCTAssertTrue(gear.waitForExistence(timeout: 10))
        gear.tap()
        XCTAssertTrue(element("Sorting rules").waitForExistence(timeout: 5))
        settle()
        try capture("05-rules")
    }

    private var tabs: XCUIElement { app.descendants(matching: .any)["Tabs"] }

    /// Lets thumbnails, sheets and glass finish moving.
    private func settle() {
        _ = app.wait(for: .runningForeground, timeout: 1)
        Thread.sleep(forTimeInterval: 1.5)
    }

    private func capture(_ name: String) throws {
        let png = XCUIScreen.main.screenshot().pngRepresentation
        try png.write(to: output.appending(path: "\(name).png"))
    }

    private func element(_ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }
}
