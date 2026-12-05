import XCTest

/// Search on a copy of `Fixture/Dom` (made-up letters): topic suggestions and tokens, senders, synonyms, and the Recent
/// list. The fixture has Insurance as a topic in Car (two Kestrel policies) and Apartment (one Heimschutz policy).
/// British English, so dates read "12 Nov 2026". Each launch resets the Recent list.
final class SearchTests: XCTestCase {
    private var folder: URL!
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        let fixture = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Fixture/Dom", directoryHint: .isDirectory)
        folder = FileManager.default.temporaryDirectory.appending(path: "DomFixture-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.copyItem(at: fixture, to: folder)
        app = XCUIApplication()
        app.launchArguments = [
            "-DomFolderPath", folder.path(percentEncoded: false), "-recentSearches", "()",
            "-AppleLanguages", "(en-GB)", "-AppleLocale", "en_GB",
        ]
        app.launch()
        // Not File all as suggested: with four ready letters and the "Not for you?" card it starts below the fold.
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Ready to file")).firstMatch
            .waitForExistence(timeout: 10))
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    func testNothingRecentShowsTheEmptyState() {
        openSearch()
        XCTAssertTrue(element("Find any document").waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Recent"].exists)
    }

    func testATopicBecomesATokenAndFindsItInEveryArea() {
        let field = openSearch()
        field.typeText("Ins")
        let topic = suggestion("Insurance, topic")
        XCTAssertTrue(topic.waitForExistence(timeout: 5))
        XCTAssertTrue(topic.label.hasSuffix("3 letters"), topic.label)
        screenshot("Suggestions while typing")
        topic.tap()
        XCTAssertTrue(element("Car › Insurance · 12 Nov 2026").waitForExistence(timeout: 5))
        XCTAssertTrue(element("Car › Insurance · 10 Nov 2025").exists)
        XCTAssertTrue(element("Apartment › Insurance · 1 Aug 2026").exists)
        XCTAssertFalse(element("Car › Kestrel").exists, "Car › Kestrel isn't a topic place")
        screenshot("A topic token with results")
    }

    func testWordsTypedAfterATokenNarrowInsideIt() {
        let field = openSearch()
        field.typeText("Ins")
        suggestion("Insurance, topic").tap()
        XCTAssertTrue(element("Apartment › Insurance · 1 Aug 2026").waitForExistence(timeout: 5))
        field.typeText("Heimschutz")
        XCTAssertTrue(waitForGone(element("Car › Insurance · 12 Nov 2026")))
        XCTAssertTrue(element("In the file name: 2026-08-01 · Heimschutz").exists)
    }

    func testASenderSuggestionIsAToken() {
        let field = openSearch()
        field.typeText("Kest")
        let sender = suggestion("Kestrel, sender")
        XCTAssertTrue(sender.waitForExistence(timeout: 5))
        sender.tap()
        XCTAssertTrue(element("Car › Insurance · 12 Nov 2026").waitForExistence(timeout: 5))
    }

    func testAGermanWordSuggestsTheTopic() {
        let field = openSearch()
        field.typeText("Versicherung")
        XCTAssertTrue(suggestion("Insurance, topic").waitForExistence(timeout: 5))
    }

    func testAGermanIDWordSuggestsMeAndTheTokenShowsTheEntry() {
        let field = openSearch()
        field.typeText("Ausweis")
        let me = suggestion("ID papers, me")
        XCTAssertTrue(me.waitForExistence(timeout: 5))
        XCTAssertTrue(element("Me · 1").exists)
        screenshot("Me suggestion for Ausweis")
        me.tap()
        let entry = app.buttons["search-me-entry"].firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@", "search-me-entry", "ID card")).firstMatch.exists)
        screenshot("Me token with its entry")
        entry.tap()
        XCTAssertTrue(app.navigationBars.firstMatch.waitForExistence(timeout: 5))
    }

    func testOpeningAResultRemembersTheSearchAndClearEmptiesIt() {
        let field = openSearch()
        field.typeText("Ins")
        suggestion("Insurance, topic").tap()
        let card = element("Apartment › Insurance · 1 Aug 2026")
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        card.tap()
        XCTAssertTrue(app.buttons["Open PDF"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        removeToken(from: field)
        let recent = app.buttons["Recent search, Insurance, topic"]
        XCTAssertTrue(recent.waitForExistence(timeout: 5))
        XCTAssertTrue(element("Topic: Insurance").exists)
        XCTAssertFalse(app.staticTexts["No Results"].exists)
        screenshot("Recent")
        recent.tap()
        XCTAssertTrue(card.waitForExistence(timeout: 5), "A recent opens its search again")
        removeToken(from: field)
        app.buttons["Clear"].tap()
        XCTAssertTrue(element("Find any document").waitForExistence(timeout: 5))
        XCTAssertFalse(recent.exists)
    }

    func testSwipingARecentRemovesIt() {
        let field = openSearch()
        field.typeText("Ins")
        suggestion("Insurance, topic").tap()
        removeToken(from: field)
        let recent = app.buttons["Recent search, Insurance, topic"]
        XCTAssertTrue(recent.waitForExistence(timeout: 5))
        recent.swipeLeft()
        app.buttons["Remove"].tap()
        XCTAssertTrue(element("Find any document").waitForExistence(timeout: 5))
    }

    @discardableResult
    private func openSearch() -> XCUIElement {
        app.descendants(matching: .any)["Tabs"].buttons["Search"].tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        return field
    }

    /// The first Delete selects the token, the second removes it.
    private func removeToken(from field: XCUIElement) {
        field.tap()
        for _ in 0..<2 where (field.value as? String)?.contains("\u{FFFC}") == true {
            field.typeText(XCUIKeyboardKey.delete.rawValue)
        }
    }

    private func suggestion(_ label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch
    }

    private func waitForGone(_ element: XCUIElement) -> Bool {
        XCTWaiter().wait(for: [expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: element)], timeout: 10) == .completed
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
