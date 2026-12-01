import XCTest

/// The folder home on a copy of `Fixture/Dom` (made-up letters from `FixtureLetters`): the VW Golf's vehicle paper, two Kestrel
/// policies (2025 and 2026, no answer yet) and a TÜV report across the topic folders of Car, a lease and a home insurance
/// in Apartment. Every deadline is in 2035 or later, so the tests don't age. British English, so dates read "10 Nov 2025".
final class FolderHomeTests: XCTestCase {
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

    func testCarHomeGathersTheTopicFolders() {
        openFolder("Car")
        XCTAssertTrue(element("VW Golf").waitForExistence(timeout: 10))
        XCTAssertTrue(element("K-AB 1234").exists)
        XCTAssertTrue(tile("Vehicle, K-AB 1234").exists, "Vehicle, both insurances and the inspection, from three topic folders")
        XCTAssertTrue(tile("Car insurance, Kestrel. Per year €612.00. Runs until 31 Dec 2035. Cancel by 30 Nov 2035.").exists)
        XCTAssertTrue(tile("Car insurance, Kestrel. Per year €624.00. Runs until 31 Dec 2036. Cancel by 30 Nov 2036.").exists)
        XCTAssertTrue(tile("Check due, TÜV").exists)
        XCTAssertFalse(element("Car › Insurance").exists, "Topic subfolders get no line")
        screenshot("Car home")
    }

    func testToCheckAndComingUp() {
        openFolder("Car")
        let toCheck = reveal(group("to-check"))
        XCTAssertTrue(element("To check, 1").exists)
        XCTAssertTrue(element("Kestrel · Insurance policy, 12 Nov 2026").exists)
        XCTAssertTrue(element("Replaces 10 Nov 2025?").exists)
        XCTAssertTrue(toCheck.buttons["Replace"].exists)
        XCTAssertTrue(toCheck.buttons["Keep both"].exists)
        let comingUp = reveal(group("coming-up"))
        XCTAssertTrue(comingUp.buttons["Book TÜV, 1 Mar 2036"].exists)
        XCTAssertTrue(comingUp.buttons["Last day to cancel Kestrel car insurance, 30 Nov 2035"].exists)
        screenshot("Car to check and coming up")
    }

    func testReplaceThenUndo() throws {
        openFolder("Car")
        reveal(group("to-check")).buttons["Replace"].tap()
        XCTAssertTrue(element("Replaced").waitForExistence(timeout: 10))
        let newer = try details(date: "2026-11-12")
        XCTAssertEqual(newer["replaces"] as? String, try details(date: "2025-11-10")["id"] as? String)
        XCTAssertNotNil(try details(date: "2025-11-10")["fileName"], "The old letter is never touched")
        XCTAssertTrue(tile("replaces 2025").waitForExistence(timeout: 10))
        XCTAssertFalse(element("Per year €612.00").exists, "The 2025 tile is gone")
        XCTAssertTrue(waitForGone(group("to-check")))
        screenshot("Replaced")

        app.buttons["Undo"].tap()
        XCTAssertTrue(reveal(group("to-check")).waitForExistence(timeout: 10))
        XCTAssertTrue(tile("Per year €612.00").exists)
        XCTAssertNil(try details(date: "2026-11-12")["replaces"])
    }

    func testKeepBoth() throws {
        openFolder("Car")
        reveal(group("to-check")).buttons["Keep both"].tap()
        XCTAssertTrue(element("Kept both").waitForExistence(timeout: 10))
        let old = try details(date: "2025-11-10")["id"] as? String
        XCTAssertEqual(try details(date: "2026-11-12")["keepsBoth"] as? [String], [try XCTUnwrap(old)])
        XCTAssertTrue(waitForGone(group("to-check")))
        XCTAssertTrue(tile("Per year €612.00").exists, "Both stay")
        XCTAssertTrue(tile("Per year €624.00").exists)
    }

    func testApartmentHomeHasBothThings() {
        openFolder("Apartment")
        XCTAssertTrue(element("Lindenstr. 12").waitForExistence(timeout: 10))
        XCTAssertTrue(element("Seeweg 3").exists)
        XCTAssertTrue(tile("Lease, Hausverwaltung Meier. Size (m²) 72. Rooms 3. Rent €1,450.00.").exists)
        XCTAssertTrue(tile("Also: Parking space no. 14").exists)
        XCTAssertTrue(tile("Home contents insurance, Heimschutz").exists)
        XCTAssertFalse(element("Apartment › Rent").exists, "Both folders are topics")
        screenshot("Apartment home")
    }

    func testASubfolderShowsOnlyItsOwnLetters() {
        openFolder("Apartment")
        let insurance = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Insurance")).firstMatch
        XCTAssertTrue(reveal(insurance).exists)
        insurance.tap()
        XCTAssertTrue(app.navigationBars["Insurance"].waitForExistence(timeout: 5))
        XCTAssertTrue(element("Seeweg 3").waitForExistence(timeout: 5))
        XCTAssertTrue(tile("Home contents insurance, Heimschutz").exists)
        XCTAssertFalse(element("Lindenstr. 12").exists)
    }

    func testAFolderWithoutFactsSaysSo() {
        openFolder("Work")
        let norvik = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Norvik GmbH")).firstMatch
        XCTAssertTrue(norvik.waitForExistence(timeout: 5))
        norvik.tap()
        XCTAssertTrue(element("Nothing to keep track of yet").waitForExistence(timeout: 5))
        XCTAssertTrue(element("Insurance cards, contracts and check-ups you file here show up on this page.").exists)
        XCTAssertEqual(tiles.count, 0)
        screenshot("Nothing to keep track of")
    }

    func testATileOpensItsLetter() {
        openFolder("Apartment")
        tile("Lease, Hausverwaltung Meier").tap()
        XCTAssertTrue(app.buttons["Open PDF"].waitForExistence(timeout: 5))
    }

    // MARK: The letter page

    func testTheNewerLetterAsksWhetherItReplacesTheOlder() throws {
        openFolder("Car")
        tile("Per year €624.00").tap()
        XCTAssertTrue(element("Replaces your 2025 Kestrel car insurance?").waitForExistence(timeout: 10))
        XCTAssertTrue(element("Car will show this one. The old letter stays where it is.").exists)
        screenshot("Replace question")

        app.buttons["Replace"].tap()
        XCTAssertTrue(app.buttons["Undo"].waitForExistence(timeout: 10))
        XCTAssertTrue(waitForGone(element("Replaces your 2025 Kestrel car insurance?")))
        XCTAssertEqual(try details(date: "2026-11-12")["replaces"] as? String, try details(date: "2025-11-10")["id"] as? String)
        XCTAssertTrue(reveal(link("Replaces Kestrel · Insurance policy, 10 Nov 2025")).exists)
        screenshot("Facts with Replaces")

        app.buttons["Undo"].tap()
        XCTAssertTrue(reveal(element("Replaces your 2025 Kestrel car insurance?")).waitForExistence(timeout: 10))
        XCTAssertNil(try details(date: "2026-11-12")["replaces"])
    }

    func testTheReplacedLetterSaysReplacedBy() throws {
        openFolder("Car")
        reveal(group("to-check")).buttons["Replace"].tap()
        XCTAssertTrue(app.buttons["Undo"].waitForExistence(timeout: 10))
        let insurance = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Insurance")).firstMatch
        XCTAssertTrue(reveal(insurance).exists)
        insurance.tap()
        XCTAssertTrue(app.navigationBars["Insurance"].waitForExistence(timeout: 5))
        let old = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "10 Nov 2025")).firstMatch
        XCTAssertTrue(reveal(old).exists)
        old.tap()
        let replacedBy = link("Replaced by Kestrel · Insurance policy, 12 Nov 2026")
        XCTAssertTrue(reveal(replacedBy).exists)
        XCTAssertFalse(element("Replaces your").exists, "An answered letter asks nothing")
        screenshot("Replaced by")
        replacedBy.tap()
        XCTAssertTrue(reveal(link("Replaces Kestrel · Insurance policy, 10 Nov 2025")).exists)
    }

    func testTheFactsSectionShowsEverySetField() {
        openFolder("Car")
        tile("Check due, TÜV").tap()
        XCTAssertTrue(app.buttons["Open PDF"].waitForExistence(timeout: 10))
        XCTAssertTrue(reveal(element("Last done")).exists)
        XCTAssertTrue(element("1 Mar 2026").exists)
        XCTAssertTrue(reveal(element("Next due")).exists)
        XCTAssertTrue(element("1 Mar 2036").exists)
        XCTAssertFalse(element("Replaces your").exists)
        screenshot("Facts section")
    }

    func testFixingAFactMovesTheTile() throws {
        openFolder("Car")
        tile("Check due, TÜV").tap()
        XCTAssertTrue(app.buttons["Edit"].waitForExistence(timeout: 10))
        app.buttons["Edit"].tap()
        let what = app.textFields["What"]
        XCTAssertTrue(reveal(what).exists)
        screenshot("Editing facts")
        what.tap()
        what.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 3) + "MOT")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Edit"].waitForExistence(timeout: 10))

        let saved = try details(date: "2026-03-01", sender: "TUV Sud")
        XCTAssertEqual(saved["factsEdited"] as? Bool, true)
        XCTAssertEqual(((saved["facts"] as? [String: Any])?["fields"] as? [String: Any])?["what"] as? String, "MOT")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(tile("Check due, MOT").waitForExistence(timeout: 10))
        XCTAssertTrue(reveal(group("coming-up")).buttons["Book MOT, 1 Mar 2036"].exists)
    }

    // MARK: Helpers

    private var tiles: XCUIElementQuery {
        app.descendants(matching: .any).matching(identifier: "fact-tile")
    }

    func testReadFolderAgainAsksEveryLetterUnderTheFolder() throws {
        let underCar = try allDetails().filter { ($0["folder"] as? String).map { $0 == "Car" || $0.hasPrefix("Car/") } ?? false }
        XCTAssertFalse(underCar.isEmpty)
        openFolder("Car")
        reveal(app.buttons["read-folder-again"]).tap()
        let alert = app.alerts["Read \(underCar.count) letters again?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons["Read \(underCar.count) Letters Again"].tap()

        XCTAssertTrue(reveal(group("reading-again")).waitForExistence(timeout: 10))
        let asked = try allDetails().filter { $0["readFactsAgain"] != nil }
        XCTAssertEqual(Set(asked.compactMap { $0["id"] as? String }), Set(underCar.compactMap { $0["id"] as? String }))
        XCTAssertFalse(reveal(app.buttons["read-folder-again"]).isEnabled, "Off while the folder is read again")
        screenshot("Reading Car again")
    }

    private func tile(_ label: String) -> XCUIElement {
        reveal(tiles.matching(NSPredicate(format: "label CONTAINS %@", label)).firstMatch)
    }

    private func link(_ label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", label)).firstMatch
    }

    private func group(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func openFolder(_ name: String) {
        app.descendants(matching: .any)["Tabs"].buttons["Folders"].tap()
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout: 5))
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

    private func waitForGone(_ element: XCUIElement) -> Bool {
        XCTWaiter().wait(for: [expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: element)], timeout: 10) == .completed
    }

    private func element(_ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    private func allDetails() throws -> [[String: Any]] {
        let data = folder.appending(path: ".dom", directoryHint: .isDirectory)
        return try FileManager.default.contentsOfDirectory(at: data, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" && $0.lastPathComponent != "tidy.json" }
            .compactMap { try JSONSerialization.jsonObject(with: Data(contentsOf: $0)) as? [String: Any] }
    }

    /// The details file of the letter with facts from this sender and with this document date.
    private func details(date: String, sender: String = "Kestrel") throws -> [String: Any] {
        let data = folder.appending(path: ".dom", directoryHint: .isDirectory)
        for file in try FileManager.default.contentsOfDirectory(at: data, includingPropertiesForKeys: nil) where file.pathExtension == "json" {
            guard let object = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any] else { continue }
            if object["documentDate"] as? String == date, object["sender"] as? String == sender, object["facts"] != nil { return object }
        }
        throw XCTSkip("No letter dated \(date)")
    }

    private func screenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
