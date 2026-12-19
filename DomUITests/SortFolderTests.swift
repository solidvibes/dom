import XCTest

/// Sort this folder on a copy of `Fixture/Dom` with a made-up `reading.json` (Mistral) and the fake reader
/// (`-DomReadingFake YES`, Dom Test only), so the network is never touched and no key is used: the two made-up Kestrel
/// letters in `Car/Kestrel` are read again on this iPhone. The fake reader gives both the same name, so the second stays;
/// the first is unticked and ticked again, Apply moves it, Undo puts it back.
final class SortFolderTests: XCTestCase {
    private static let policy = "2026-03-14 · Kestrel · Car insurance · Policy.pdf"
    private static let notice = "2026-06-02 · Kestrel · Car insurance · Premium notice.pdf"
    private var folder: URL!
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        let fixture = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Fixture/Dom", directoryHint: .isDirectory)
        folder = FileManager.default.temporaryDirectory.appending(path: "DomFixture-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.copyItem(at: fixture, to: folder)
        try Data(#"{"schema": 1, "reader": "mistral", "excludedFolders": ["Health"], "mePapersExcluded": true}"#.utf8)
            .write(to: folder.appending(path: ".dom/reading.json"))
        app = XCUIApplication()
        app.launchArguments = [
            "-DomFolderPath", folder.path(percentEncoded: false), "-DomReadingFake", "YES", "-DomReadingFakeDelay", "1",
            "-AppleLanguages", "(en-GB)", "-AppleLocale", "en_GB",
        ]
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    func testReadUntickApplyThenUndo() throws {
        app.launch()
        app.descendants(matching: .any)["Tabs"].buttons["Folders"].tap()
        let car = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Car")).firstMatch
        XCTAssertTrue(car.waitForExistence(timeout: 10))
        car.tap()
        let kestrel = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Kestrel")).firstMatch
        scrollTo(kestrel)
        XCTAssertTrue(kestrel.waitForExistence(timeout: 5))
        kestrel.tap()
        XCTAssertTrue(app.navigationBars["Kestrel"].waitForExistence(timeout: 5))

        app.buttons["More"].tap()
        let sort = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Sort this folder")).firstMatch
        XCTAssertTrue(sort.waitForExistence(timeout: 5))
        sort.tap()

        XCTAssertTrue(app.descendants(matching: .any)["sort-confirm"].waitForExistence(timeout: 5))
        XCTAssertTrue(element("Nothing moves until you tap Apply.").exists)
        let start = app.buttons["sort-start"]
        XCTAssertEqual(start.label, "Read 2 Letters")
        screenshot("Sort confirm")
        start.tap()

        let rows = app.switches.matching(identifier: "sort-row")
        let listed = expectation(for: NSPredicate(format: "count == 1"), evaluatedWith: rows)
        wait(for: [listed], timeout: 60)
        XCTAssertTrue(element("1 letter stays as it is because another gets the same name in the same place.").exists)
        XCTAssertEqual(try pdfs(in: "Car/Kestrel"), [Self.policy, Self.notice].sorted(), "Nothing moves before Apply")
        let apply = app.buttons["sort-apply"]
        XCTAssertEqual(apply.label, "Apply 1")
        screenshot("Sort list")

        let tick = rows.element(boundBy: 0).coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5))
        tick.tap()
        XCTAssertEqual(apply.label, "Apply 0")
        XCTAssertFalse(apply.isEnabled)
        tick.tap()
        XCTAssertEqual(apply.label, "Apply 1")
        apply.tap()

        XCTAssertTrue(element("Sorted 1 letter").waitForExistence(timeout: 10))
        XCTAssertEqual(try pdfs(in: "Car/Kestrel").count, 1, "Only the ticked letter moved")
        screenshot("Sorted")

        app.buttons["Undo"].tap()
        let back = expectation(
            for: NSPredicate { _, _ in (try? self.pdfs(in: "Car/Kestrel")) == [Self.policy, Self.notice].sorted() }, evaluatedWith: nil
        )
        wait(for: [back], timeout: 10)
    }

    private func pdfs(in path: String) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.appending(path: path).path(percentEncoded: false))
            .filter { $0.hasSuffix(".pdf") }
            .sorted()
    }

    private func scrollTo(_ element: XCUIElement) {
        let tabs = app.descendants(matching: .any)["Tabs"]
        var tries = 0
        while (!element.isHittable || (tabs.exists && element.frame.maxY > tabs.frame.minY)) && tries < 6 {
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
