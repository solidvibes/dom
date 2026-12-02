import XCTest

/// Taps through the iPhone App Store preview video on a copy of the sample letters (`Samples/Dom`), at a pace a viewer can
/// follow. Skipped unless `scripts/store-preview.sh` runs it: it passes `TEST_RUNNER_DOM_PREVIEW`, a file this test writes
/// one line per scene to (`<name> <seconds since 1970>`), so the script can cut the screen recording at each scene.
final class StorePreview: XCTestCase {
    private var folder: URL!
    private var app: XCUIApplication!
    private var marks: URL!
    private var lines: [String] = []

    override func setUpWithError() throws {
        let path = ProcessInfo.processInfo.environment["DOM_PREVIEW"]
        try XCTSkipIf(path == nil, "Only scripts/store-preview.sh records the preview video.")
        continueAfterFailure = false
        marks = URL(filePath: path!)
        let samples = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Samples/Dom", directoryHint: .isDirectory)
        folder = FileManager.default.temporaryDirectory.appending(path: "DomPreview-\(UUID().uuidString)", directoryHint: .isDirectory)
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

    func testPreview() throws {
        XCTAssertTrue(tabs.waitForExistence(timeout: 15))
        tabs.buttons["Inbox"].tap()
        XCTAssertTrue(element("Ready to file").waitForExistence(timeout: 15))
        hold(2)
        try mark("inbox")
        hold(5)

        let letter = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Tallow Creek")).firstMatch
        XCTAssertTrue(letter.waitForExistence(timeout: 5))
        try mark("letter")
        letter.tap()
        XCTAssertTrue(app.navigationBars.buttons["Inbox"].waitForExistence(timeout: 10))
        hold(4)

        try mark("file")
        let fileButton = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "File in")).firstMatch
        for _ in 0..<4 where !(fileButton.exists && fileButton.isHittable) {
            app.swipeUp(velocity: .fast)
        }
        XCTAssertTrue(fileButton.isHittable)
        hold(1)
        fileButton.tap()
        XCTAssertTrue(element("Ready to file").waitForExistence(timeout: 10))
        hold(5)

        try mark("upcoming")
        tabs.buttons["Upcoming"].tap()
        XCTAssertTrue(element("Dentist").waitForExistence(timeout: 10))
        hold(5)

        tabs.buttons["Folders"].tap()
        let car = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Car")).firstMatch
        XCTAssertTrue(car.waitForExistence(timeout: 10))
        try mark("folder")
        hold(0.8)
        car.tap()
        XCTAssertTrue(app.navigationBars["Car"].waitForExistence(timeout: 5))
        hold(4.5)

        try mark("end")
        app.navigationBars["Car"].buttons.firstMatch.tap()
        XCTAssertTrue(tabs.waitForExistence(timeout: 5))
        tabs.buttons["Inbox"].tap()
        XCTAssertTrue(element("Ready to file").waitForExistence(timeout: 10))
        hold(4)
        try mark("stop")
    }

    private var tabs: XCUIElement { app.descendants(matching: .any)["Tabs"] }

    private func hold(_ seconds: TimeInterval) {
        Thread.sleep(forTimeInterval: seconds)
    }

    private func mark(_ name: String) throws {
        lines.append("\(name) \(Date().timeIntervalSince1970)")
        try (lines.joined(separator: "\n") + "\n").write(to: marks, atomically: true, encoding: .utf8)
    }

    private func element(_ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }
}
