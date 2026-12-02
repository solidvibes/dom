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
        if letter.frame.maxY > tabs.frame.minY {
            let list = app.collectionViews.firstMatch
            list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
                .press(forDuration: 0.1, thenDragTo: list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)))
        }
        letter.tap()
        XCTAssertTrue(back.waitForExistence(timeout: 10))
        settle()
        try capture("02-letter")
        back.tap()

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
        back.tap()

        tabs.buttons["Inbox"].tap()
        let gear = app.buttons["Settings"]
        XCTAssertTrue(gear.waitForExistence(timeout: 10))
        gear.tap()
        XCTAssertTrue(element("Sorting rules").waitForExistence(timeout: 5))
        settle()
        try capture("05-rules")
    }

    private var tabs: XCUIElement { app.descendants(matching: .any)["Tabs"] }

    /// By identifier: on the iPhone Duo's outer screen the back button sits in a side column with no label.
    private var back: XCUIElement { app.buttons["BackButton"].firstMatch }

    /// Lets thumbnails, sheets and glass finish moving.
    private func settle() {
        _ = app.wait(for: .runningForeground, timeout: 1)
        Thread.sleep(forTimeInterval: 1.5)
    }

    private func capture(_ name: String) throws {
        let png = screenShowingApp().screenshot().pngRepresentation
        try png.write(to: output.appending(path: "\(name).png"))
    }

    /// The iPhone Duo has two screens; the main one stays dark while the app is on the inner one.
    private func screenShowingApp() -> XCUIScreen {
        let size = app.windows.firstMatch.frame.size
        return XCUIScreen.screens.first {
            let shot = $0.screenshot().image.size
            return abs(shot.width - size.width) < 1 && abs(shot.height - size.height) < 1
        } ?? XCUIScreen.main
    }

    private func element(_ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }
}
