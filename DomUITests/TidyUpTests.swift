import XCTest

/// The tidy-up on a copy of `Fixture/Dom`: two made-up Kestrel letters filed in the old folder `Car/Kestrel`, which
/// Dom Sorter guessed belong in `Car/Insurance` (`.dom/tidy.json`). Move, then Undo. The To-rule card's test adds, in
/// its own copy only, a To rule for a made-up company, the company as the addressee of the Heimschutz letter and a
/// rule guess, so the other tests keep their rules and counts. The number cards' tests use a copy of
/// `Fixture/DomNumbers` instead (`useNumbersFixture`).
final class TidyUpTests: XCTestCase {
    private var folder: URL!
    private var app: XCUIApplication!

    private static let policy = "2026-03-14 · Kestrel · Car insurance · Policy.pdf"
    private static let notice = "2026-06-02 · Kestrel · Car insurance · Premium notice.pdf"
    private static let policyID = "1dfeeff65a082e2881f609188569637543f5fa5d93214c89889ce1278d3731ba"
    private static let noticeID = "4d1aa427770ced24f0e20a71a187b21a74356c74dc75558d9985eead56865a56"
    private static let homeInsurance = "2026-08-01 · Heimschutz · Insurance policy · Home.pdf"
    private static let homeInsuranceID = "46a2459c6b38c250d0f9ae6773a70bdefdc066ed35c29c434bc9df7fab98a643"

    override func setUpWithError() throws {
        continueAfterFailure = false
        let fixture = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Fixture/Dom", directoryHint: .isDirectory)
        folder = FileManager.default.temporaryDirectory.appending(path: "DomFixture-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.copyItem(at: fixture, to: folder)
        app = XCUIApplication()
        app.launchArguments = ["-DomFolderPath", folder.path(percentEncoded: false), "-AppleLanguages", "(en-GB)", "-AppleLocale", "en_GB"]
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    func testMoveThenUndo() throws {
        app.launch()
        app.descendants(matching: .any)["Tabs"].buttons["Folders"].tap()
        let card = app.descendants(matching: .any).matching(identifier: "tidy-card").firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        XCTAssertTrue(element("Move 2 letters from Car › Kestrel to Car › Insurance").exists)
        XCTAssertTrue(element("They get the label “Kestrel”. Car › Kestrel stays.").exists)
        let move = app.buttons["tidy-move"]
        scrollTo(move)
        XCTAssertEqual(move.label, "Move 2 letters")
        screenshot("Tidy up card")

        move.tap()
        XCTAssertTrue(element("Moved 2 letters to Car › Insurance").waitForExistence(timeout: 10))
        XCTAssertTrue(exists("Car/Insurance", Self.policy))
        XCTAssertTrue(exists("Car/Insurance", Self.notice))
        XCTAssertTrue(isFolder("Car/Kestrel"), "The old folder stays, even empty")
        XCTAssertEqual(try labels(Self.policyID), ["Kestrel", "Casco"])
        XCTAssertEqual(try labels(Self.noticeID), ["Kestrel"])
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: card)
        wait(for: [gone], timeout: 5)
        screenshot("Tidy up moved")

        app.buttons["Undo"].tap()
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        XCTAssertTrue(exists("Car/Kestrel", Self.policy))
        XCTAssertTrue(exists("Car/Kestrel", Self.notice))
        XCTAssertFalse(exists("Car/Insurance", Self.policy))
        XCTAssertEqual(try labels(Self.policyID), ["Casco"])
        XCTAssertNil(try labels(Self.noticeID))
    }

    func testTheOldFolderShowsItsCard() {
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
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "tidy-card").firstMatch.exists)
        screenshot("Old folder with its tidy-up card")
    }

    func testARuleCardMovesALetterToTheCompanyThenUndo() throws {
        try edit(".dom/rules.json") { file in
            var rules = file["rules"] as? [[String: Any]] ?? []
            rules.append(["id": "made-up-rule-muster-atelier", "kind": "to", "name": "Muster Atelier", "folder": "Other"])
            file["rules"] = rules
        }
        try edit(".dom/\(Self.homeInsuranceID).json") { $0["addressee"] = "Muster Atelier GmbH" }
        try edit(".dom/tidy.json") { file in
            file["ruleGuesses"] = [
                Self.homeInsuranceID: ["folder": "Apartment/Insurance", "rules": "made-up", "list": "made-up", "addressee": NSNull(), "to": "Other"],
            ]
        }
        app.launch()

        app.descendants(matching: .any)["Tabs"].buttons["Folders"].tap()
        XCTAssertTrue(element("Move 1 letter from Apartment › Insurance to Other").waitForExistence(timeout: 10))
        XCTAssertTrue(element("It's addressed to Muster Atelier. Apartment › Insurance stays.").exists)
        let move = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label == %@", "tidy-move", "Move 1 letter")).firstMatch
        scrollTo(move)
        screenshot("Tidy up card for a To rule")

        move.tap()
        XCTAssertTrue(element("Moved 1 letter to Other").waitForExistence(timeout: 10))
        XCTAssertTrue(exists("Other", Self.homeInsurance))
        XCTAssertTrue(isFolder("Apartment/Insurance"), "The folder it left stays")
        XCTAssertNil(try labels(Self.homeInsuranceID), "A rule card writes no label")

        app.buttons["Undo"].tap()
        XCTAssertTrue(element("Move 1 letter from Apartment › Insurance to Other").waitForExistence(timeout: 10))
        XCTAssertTrue(exists("Apartment/Insurance", Self.homeInsurance))
        XCTAssertFalse(exists("Other", Self.homeInsurance))
    }

    // MARK: Numbers

    private static let statement = "2026-11-18 · Kestrel · Insurance statement · Car.pdf"
    private static let statementID = "1e0e4651ac3dd118a9a33b69fa5137b5a6f50f8a9a1db8cc51645108b1f8af8d"
    /// `CardNumbers.fingerprint` of the cards in `Fixture/DomNumbers`; it changes when their number lines change.
    private static let numbers = "85fa37e8c01b8a480e4b79ca615cba15c847d6d22b83db2172c348ec1079aa37"

    func testANumberCardMovesALetterThenUndo() throws {
        try useNumbersFixture()
        app.launch()

        app.descendants(matching: .any)["Tabs"].buttons["Folders"].tap()
        XCTAssertTrue(element("Move 1 letter to Car › Insurance").waitForExistence(timeout: 10))
        XCTAssertTrue(element("It belongs to your insurance on VW Golf. It's in Bank & Tax now.").exists)
        let move = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label == %@", "tidy-move", "Move 1 letter")).firstMatch
        scrollTo(move)
        XCTAssertTrue(app.buttons["tidy-not-now"].exists)
        screenshot("Tidy up card for a number")

        move.tap()
        XCTAssertTrue(element("Moved 1 letter to Car › Insurance").waitForExistence(timeout: 10))
        XCTAssertTrue(exists("Car/Insurance", Self.statement))
        XCTAssertTrue(isFolder("Bank & Tax"), "The folder it left stays")
        XCTAssertEqual(try labels(Self.statementID), ["Insurance", "VW Golf", "Kestrel"], "A number card writes no label")

        app.buttons["Undo"].tap()
        XCTAssertTrue(element("Move 1 letter to Car › Insurance").waitForExistence(timeout: 10))
        XCTAssertTrue(exists("Bank & Tax", Self.statement))
        XCTAssertFalse(exists("Car/Insurance", Self.statement))
    }

    func testNotNowHidesANumberCard() throws {
        try useNumbersFixture()
        app.launch()

        app.descendants(matching: .any)["Tabs"].buttons["Folders"].tap()
        let title = element("Move 1 letter to Car › Insurance")
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        let notNow = app.buttons["tidy-not-now"]
        scrollTo(notNow)
        notNow.tap()
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: title)
        wait(for: [gone], timeout: 5)
        XCTAssertTrue(exists("Bank & Tax", Self.statement), "Not now moves nothing")
    }

    /// A copy of `Fixture/DomNumbers` in which the Kestrel statement whose number the VW Golf card holds is filed in
    /// Bank & Tax, with Dom Sorter's guess that it belongs in Car › Insurance. Not now starts empty.
    private func useNumbersFixture() throws {
        try FileManager.default.removeItem(at: folder)
        let fixture = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Fixture/DomNumbers", directoryHint: .isDirectory)
        try FileManager.default.copyItem(at: fixture, to: folder)
        try FileManager.default.moveItem(
            at: folder.appending(path: "Inbox").appending(path: Self.statement),
            to: folder.appending(path: "Bank & Tax").appending(path: Self.statement)
        )
        try edit(".dom/\(Self.statementID).json") { details in
            details["folder"] = "Bank & Tax"
            details["state"] = "filed"
        }
        let tidy: [String: Any] = [
            "schema": 1, "guesses": [String: Any](),
            "numberGuesses": [
                Self.statementID: [
                    "folder": "Bank & Tax", "to": "Car/Insurance", "card": "bbbbbbbbbbbbbbb1", "slot": "insurance", "numbers": Self.numbers,
                ],
            ],
        ]
        try JSONSerialization.data(withJSONObject: tidy, options: [.prettyPrinted, .sortedKeys]).write(to: folder.appending(path: ".dom/tidy.json"))
        app.launchArguments += ["-tidyNotNow", "()"]
    }

    private func edit(_ path: String, _ change: (inout [String: Any]) -> Void) throws {
        let url = folder.appending(path: path)
        var object = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        change(&object)
        try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]).write(to: url)
    }

    private func labels(_ id: String) throws -> [String]? {
        let data = try Data(contentsOf: folder.appending(path: ".dom/\(id).json"))
        let object = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        return object["labels"] as? [String]
    }

    /// Until it is clear of the tab bar, which floats over the list and would take the tap; a pushed screen has none.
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

    private func exists(_ folderName: String, _ fileName: String) -> Bool {
        FileManager.default.fileExists(atPath: folder.appending(path: folderName).appending(path: fileName).path(percentEncoded: false))
    }

    private func isFolder(_ path: String) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: folder.appending(path: path).path(percentEncoded: false), isDirectory: &isDirectory)
            && isDirectory.boolValue
    }

    private func screenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
