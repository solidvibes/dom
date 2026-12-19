import XCTest

/// Settings › Reading on the iPhone, on a copy of `Fixture/Dom` with Dom Test's fake keys (`-DomExplainFake YES`:
/// device-only Keychain items; a fake Mistral key only with `-DomMistralKey YES`). Nothing is read and the network is
/// never touched: these tests only choose, add and remove keys and change the folder list in `.dom/reading.json`.
final class ReadingSettingsTests: XCTestCase {
    private var folder: URL!
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        let fixture = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Fixture/Dom", directoryHint: .isDirectory)
        folder = FileManager.default.temporaryDirectory.appending(path: "DomFixture-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.copyItem(at: fixture, to: folder)
        app = XCUIApplication()
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    func testChoosingMistralAsksForTheKeyFirst() throws {
        try writeChoice(#"{"schema":1,"reader":"builtIn","macReader":"builtIn"}"#)
        openReading()
        XCTAssertTrue(option("Your Mac").isSelected)
        XCTAssertFalse(element("Online AIs may read").exists, "The folder list shows only while an online AI is chosen")

        option("Mistral").tap()
        XCTAssertTrue(element("Add your Mistral key").waitForExistence(timeout: 5))
        XCTAssertTrue(element("This key reads the letters of everyone who uses this Dom Test folder.").exists)
        XCTAssertTrue(element("Never the photo or the PDF.").exists)
        XCTAssertTrue(element("Online AIs read every folder except Health and Me papers.").exists)
        XCTAssertFalse(app.buttons["Save Key"].isEnabled, "Nothing to save before a key is pasted")
        let field = app.secureTextFields["Paste your Mistral key"]
        field.tap()
        field.typeText("sk-ant-api03-not-a-mistral-key-0000")
        app.buttons["Save Key"].tap()
        XCTAssertTrue(element("That doesn't look like a Mistral key.").waitForExistence(timeout: 5))
        XCTAssertTrue(try choice().contains(#""reader":"builtIn""#), "A refused key changes nothing")

        field.tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 40) + "made-up-mistral-key-for-ui-tests")
        app.buttons["Save Key"].tap()
        XCTAssertTrue(waitUntil { self.option("Mistral").isSelected })
        XCTAssertTrue(element("Key added").exists)
        XCTAssertTrue(try choice().contains(#""reader":"mistral""#))
        XCTAssertTrue(reveal(element("Online AIs may read")).exists)
        XCTAssertTrue(element("Mistral key").exists)
    }

    func testRemovingTheChosenKeyFallsBack() throws {
        try writeChoice(#"{"schema":1,"reader":"mistral"}"#)
        openReading(["-DomMistralKey", "YES"])
        XCTAssertTrue(option("Mistral").isSelected)
        let remove = reveal(app.buttons["Remove your Mistral key"])
        remove.tap()
        XCTAssertTrue(element("Online reading with Mistral stops").waitForExistence(timeout: 5))
        app.buttons["Remove Key"].tap()
        XCTAssertTrue(waitUntil { !self.option("Mistral").isSelected })
        XCTAssertTrue(option("Your Mac").isSelected || option("Apple's AI").isSelected)
        XCTAssertFalse(try choice().contains(#""reader":"mistral""#))
        XCTAssertFalse(element("Online AIs may read").exists)
        XCTAssertTrue(element("Needs your key").exists)
    }

    func testNoKeyOnThisIPhone() throws {
        try writeChoice(#"{"schema":1,"reader":"claude"}"#)
        openReading(["-DomExplainNoKey", "YES"])
        XCTAssertTrue(option("Claude").isSelected)
        XCTAssertTrue(element("Claude is chosen · no key on this iPhone").exists)
        reveal(app.buttons["Add Key, your Claude key"]).tap()
        XCTAssertTrue(element("Add your Claude key").waitForExistence(timeout: 5))
        app.buttons["Cancel"].tap()
    }

    func testTheFolderListAndMePapers() throws {
        try writeChoice(#"{"schema":1,"reader":"mistral","excludedFolders":["Health","Old Stuff"]}"#)
        openReading(["-DomMistralKey", "YES"])
        XCTAssertTrue(reveal(element("Not in your Dom Test folder")).exists, "Old Stuff isn't in the fixture")

        reveal(app.buttons["Remove Old Stuff"]).tap()
        XCTAssertTrue(waitUntil { !self.element("Old Stuff").exists })

        reveal(app.buttons["Add a Folder"]).tap()
        app.buttons["Car"].tap()
        XCTAssertTrue(waitUntil { (try? self.choice().contains(#""excludedFolders":["Health","Car"]"#)) == true })

        let mePapers = reveal(app.switches.matching(NSPredicate(format: "label BEGINSWITH %@", "Me papers")).firstMatch)
        XCTAssertEqual(mePapers.value as? String, "1")
        mePapers.switches.firstMatch.tap()
        XCTAssertTrue(waitUntil { (try? self.choice().contains(#""mePapersExcluded":false"#)) == true })
    }

    /// Each state in light, dark and at the largest text size, for the owner.
    func testScreens() throws {
        let states: [(name: String, json: String, arguments: [String])] = [
            ("Your Mac", #"{"schema":1,"reader":"builtIn","macReader":"builtIn"}"#, []),
            ("Mistral chosen", #"{"schema":1,"reader":"mistral"}"#, ["-DomMistralKey", "YES"]),
            ("Claude chosen, no key here", #"{"schema":1,"reader":"claude"}"#, ["-DomExplainNoKey", "YES"]),
        ]
        let looks: [(name: String, arguments: [String])] = [
            ("light", []),
            ("dark", ["-DomDark", "YES"]),
            ("largest text", ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]),
        ]
        for state in states {
            for look in looks {
                try writeChoice(state.json)
                openReading(state.arguments + look.arguments)
                screenshot("Reading · \(state.name) · \(look.name)")
                if state.name == "Mistral chosen" {
                    reveal(element("Online AIs may read"))
                    screenshot("Reading · Online AIs may read · \(look.name)")
                }
                if state.name == "Your Mac" {
                    option("Claude").tap()
                    XCTAssertTrue(element("Read with Claude").waitForExistence(timeout: 5))
                    screenshot("Key page · Claude key from Explain · \(look.name)")
                    app.buttons["Cancel"].tap()
                    option("Mistral").tap()
                    XCTAssertTrue(element("Add your Mistral key").waitForExistence(timeout: 5))
                    screenshot("Key page · Mistral · \(look.name)")
                }
                app.terminate()
            }
        }
    }

    // MARK: Helpers

    private func openReading(_ arguments: [String] = []) {
        app.launchArguments = [
            "-DomFolderPath", folder.path(percentEncoded: false), "-DomCalendarFixture", "YES",
            "-AppleLanguages", "(en-GB)", "-AppleLocale", "en_GB", "-recentFolders", "()", "-DomExplainFake", "YES",
        ] + arguments
        app.launch()
        let gear = app.buttons["Settings"]
        XCTAssertTrue(gear.waitForExistence(timeout: 10))
        gear.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        let mistral = reveal(option("Mistral"))
        XCTAssertTrue(mistral.waitForExistence(timeout: 5))
        app.swipeUp()
    }

    private func option(_ title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title + ",")).firstMatch
    }

    private var readingFile: URL { folder.appending(path: ".dom/reading.json") }

    private func writeChoice(_ json: String) throws {
        try Data(json.utf8).write(to: readingFile)
    }

    /// The file without spaces, as Dom writes it or as the test did.
    private func choice() throws -> String {
        try String(contentsOf: readingFile, encoding: .utf8).filter { !$0.isWhitespace }
    }

    @discardableResult
    private func reveal(_ element: XCUIElement) -> XCUIElement {
        var tries = 0
        while !(element.exists && element.isHittable) && tries < 8 {
            app.swipeUp()
            tries += 1
        }
        return element
    }

    private func waitUntil(_ condition: @escaping () -> Bool) -> Bool {
        let done = expectation(for: NSPredicate { _, _ in condition() }, evaluatedWith: nil)
        return XCTWaiter.wait(for: [done], timeout: 10) == .completed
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
