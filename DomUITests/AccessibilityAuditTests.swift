import XCTest

/// Apple's accessibility audit (contrast, labels, hit areas, Dynamic Type, clipping) on each main screen,
/// over a copy of the made-up letters in `Fixture/Dom` and the made-up calendar (`-DomCalendarFixture`).
final class AccessibilityAuditTests: XCTestCase {
    private var folder: URL!
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        let fixture = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Fixture/Dom", directoryHint: .isDirectory)
        folder = FileManager.default.temporaryDirectory.appending(path: "DomFixture-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.copyItem(at: fixture, to: folder)
        app = XCUIApplication()
        app.launchArguments = [
            "-DomFolderPath", folder.path(percentEncoded: false), "-DomCalendarFixture", "YES", "-recentSearches", "()",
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

    /// In light, then in dark.
    func testInbox() throws {
        try audit()
        relaunchInDark()
        try audit()
    }

    func testDocumentTop() throws {
        card("Lichtwerke").tap()
        XCTAssertTrue(app.buttons["Open PDF"].waitForExistence(timeout: 5))
        try audit()
    }

    /// The "Not for you?" card on the Inbox letter to Jamie Muster, then on its letter page.
    func testNotForYou() throws {
        app.buttons["not-for-you-line"].tap()
        let question = app.descendants(matching: .any)["not-for-you"]
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        try audit()
        card("Sportverein Example").tap()
        XCTAssertTrue(app.buttons["Open PDF"].waitForExistence(timeout: 5))
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        try audit()
    }

    func testDocumentNeedsALook() throws {
        let scan = card("Scan 2026-10-30")
        var tries = 0
        while !scan.isHittable && tries < 6 {
            app.swipeUp()
            tries += 1
        }
        scan.tap()
        XCTAssertTrue(element("Check the details and fix them with Edit.").waitForExistence(timeout: 5))
        try audit()
    }

    func testPaymentDetailsBeforeTheMac() throws {
        let details = app.buttons["payment-details"]
        app.swipeUp()
        app.swipeUp()
        XCTAssertTrue(details.waitForExistence(timeout: 30), "The iPhone read the bill's text")
        var tries = 0
        while !details.isHittable && tries < 6 {
            app.swipeUp()
            tries += 1
        }
        details.tap()
        XCTAssertTrue(app.descendants(matching: .any)["giro-code"].waitForExistence(timeout: 5))
        app.buttons["Sheet Grabber"].swipeUp()
        try audit()
    }

    func testDocumentEditing() throws {
        card("Lichtwerke").tap()
        app.buttons["Edit"].tap()
        XCTAssertTrue(app.textFields["Subject"].waitForExistence(timeout: 5))
        try audit(letterPageIsAnImage: true)
    }

    func testDocument() throws {
        card("Lichtwerke").tap()
        let fileButton = app.buttons["File in Apartment"]
        var tries = 0
        while !fileButton.isHittable && tries < 6 {
            app.swipeUp()
            tries += 1
        }
        XCTAssertTrue(fileButton.isHittable)
        try audit()
    }

    func testUpcoming() throws {
        tab("Upcoming").tap()
        XCTAssertTrue(app.navigationBars["Upcoming"].waitForExistence(timeout: 5))
        app.segmentedControls.buttons["List"].tap()
        XCTAssertTrue(element("Dentist").waitForExistence(timeout: 5))
        try audit()
        app.segmentedControls.buttons["Day"].tap()
        XCTAssertTrue(element("Overdue, 1").waitForExistence(timeout: 5))
        try audit()
        app.segmentedControls.buttons["Week"].tap()
        XCTAssertTrue(todayCell.waitForExistence(timeout: 5))
        XCTAssertTrue(element("Dentist").waitForExistence(timeout: 5))
        try audit()
        app.segmentedControls.buttons["Month"].tap()
        XCTAssertTrue(app.buttons["Next month"].waitForExistence(timeout: 5))
        try audit()
        app.segmentedControls.buttons["List"].tap()
        app.buttons["Show in Upcoming"].tap()
        XCTAssertTrue(app.navigationBars["Show in Upcoming"].waitForExistence(timeout: 5))
        try audit()
    }

    /// The event sheet: an editable event, the editor, and a read-only one (Open day, in two days, in the view-only Family
    /// calendar).
    func testEventSheets() throws {
        tab("Upcoming").tap()
        app.segmentedControls.buttons["Day"].tap()
        let dentist = element("Dentist")
        XCTAssertTrue(dentist.waitForExistence(timeout: 5))
        dentist.tap()
        XCTAssertTrue(app.buttons["delete-event"].waitForExistence(timeout: 5))
        expandSheet()
        try audit()
        app.navigationBars["Event"].buttons["Edit"].tap()
        XCTAssertTrue(app.textFields["Title"].waitForExistence(timeout: 5))
        try audit()
        app.navigationBars["Edit Event"].buttons["Cancel"].tap()
        app.navigationBars["Event"].buttons["Done"].tap()
        for _ in 0..<2 { app.buttons["Next day"].tap() }
        let openDay = element("Open day")
        XCTAssertTrue(openDay.waitForExistence(timeout: 5))
        openDay.tap()
        XCTAssertTrue(element("This calendar can't be changed.").waitForExistence(timeout: 5))
        expandSheet()
        try audit()
        app.navigationBars["Event"].buttons["Done"].tap()
        app.segmentedControls.buttons["List"].tap()
    }

    /// At the largest text size the switch is a "View" menu, the day numbers stop growing at xxxLarge and show in the
    /// Large Content Viewer.
    func testMonthAtTheLargestTextSize() throws {
        app.terminate()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        tab("Upcoming").tap()
        let menu = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "View:")).firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        menu.tap()
        app.buttons["Month"].tap()
        XCTAssertTrue(todayCell.waitForExistence(timeout: 5))
        try audit()
        menu.tap()
        app.buttons["List"].tap()
    }

    /// Settings, a rule being changed, and a folder's topics; then Settings again in dark.
    func testSettings() throws {
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        try audit()
        app.buttons["Letters from Finanzamt, Bank & Tax"].tap()
        let save = app.buttons["save-rule"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        try audit(pinnedAbove: save.frame.minY - 12)
        app.buttons["Cancel"].tap()
        let car = reveal(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Car")).firstMatch)
        XCTAssertTrue(car.waitForExistence(timeout: 5))
        car.tap()
        XCTAssertTrue(app.navigationBars["Car"].waitForExistence(timeout: 5))
        try audit()
        relaunchInDark()
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        try audit()
    }

    /// Settings › Reading and the Mistral key page, in light, then in dark.
    func testReadingSettings() throws {
        for dark in [false, true] {
            if dark { relaunchInDark() }
            app.buttons["Settings"].tap()
            XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
            let mistral = reveal(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Mistral,")).firstMatch)
            XCTAssertTrue(mistral.waitForExistence(timeout: 5))
            try audit()
            mistral.tap()
            XCTAssertTrue(element("Add your Mistral key").waitForExistence(timeout: 5))
            try audit()
            app.buttons["Cancel"].tap()
            app.buttons["Done"].tap()
        }
    }

    func testFoldersAndFolder() throws {
        tab("Folders").tap()
        let apartment = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Apartment")).firstMatch
        XCTAssertTrue(apartment.waitForExistence(timeout: 5))
        try audit()
        apartment.tap()
        XCTAssertTrue(app.navigationBars["Apartment"].waitForExistence(timeout: 5))
        try audit()
    }

    /// The Me page from Inbox's initials button, at the top and scrolled down.
    func testMePage() throws {
        app.buttons["me-button"].tap()
        XCTAssertTrue(app.navigationBars["Me"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["me-row"].firstMatch.waitForExistence(timeout: 5))
        try audit()
        app.swipeUp()
        app.swipeUp()
        try audit()
    }

    /// Car's home on cards: To check, the VW Golf and Coming up, at the top and scrolled down.
    func testFolderHome() throws {
        openCar()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "card-summary").firstMatch.waitForExistence(timeout: 10))
        try audit()
        app.swipeUp()
        app.swipeUp()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "coming-up").firstMatch.waitForExistence(timeout: 5))
        try audit()
    }

    /// The VW Golf's card page, opened at its Insurance section, then scrolled down.
    func testCardPage() throws {
        openCar()
        let insurance = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Insurance, Kestrel")).firstMatch
        XCTAssertTrue(insurance.waitForExistence(timeout: 10))
        insurance.tap()
        XCTAssertTrue(app.navigationBars["VW Golf"].waitForExistence(timeout: 5))
        try audit()
        app.swipeUp()
        app.swipeUp()
        try audit()
    }

    /// The edit form for the VW Golf's Insurance.
    func testCardEditForm() throws {
        openGolfInsurance()
        reveal(app.buttons["Edit Insurance"]).tap()
        XCTAssertTrue(app.textFields["Per year"].waitForExistence(timeout: 5))
        try audit()
    }

    /// The history sheet of the VW Golf's Insurance: the values now and the earlier Kestrel policy.
    func testSlotHistory() throws {
        openGolfInsurance()
        reveal(app.buttons["History, Insurance"]).tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Use th")).firstMatch.waitForExistence(timeout: 5))
        try audit()
    }

    /// Explain this letter with the fake explainer (Dom Test only): the preview of the lease's cleaned text, then the answer.
    func testExplainSheets() throws {
        app.terminate()
        app.launchArguments += ["-DomExplainFake", "YES", "-explainOn", "YES"]
        app.launch()
        tab("Search").tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("Hausverwaltung")
        // The lease's card, not the "Hausverwaltung Meier, sender" suggestion above it.
        let lease = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@", "Hausverwaltung Meier", "Lease")).firstMatch
        XCTAssertTrue(lease.waitForExistence(timeout: 5))
        lease.tap()
        reveal(app.buttons["explain-letter"]).tap()
        let send = app.buttons["Send and explain"]
        XCTAssertTrue(send.waitForExistence(timeout: 10))
        try audit(pinnedAbove: send.frame.minY)
        send.tap()
        XCTAssertTrue(app.descendants(matching: .any)["explain-answer"].waitForExistence(timeout: 10))
        try audit()
    }

    /// Scrolls until the element is on screen: down the page, then back up.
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

    private func openGolfInsurance() {
        openCar()
        let insurance = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Insurance, Kestrel")).firstMatch
        XCTAssertTrue(insurance.waitForExistence(timeout: 10))
        insurance.tap()
        XCTAssertTrue(app.navigationBars["VW Golf"].waitForExistence(timeout: 5))
    }

    /// A letter that asks "New car: BMW 320d · B-CD 567?", from the Car folder's list.
    func testDocumentWithACardQuestion() throws {
        openCar()
        let letter = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "HKV")).firstMatch
        var tries = 0
        while !(letter.exists && letter.isHittable) && tries < 12 {
            app.swipeUp()
            tries += 1
        }
        letter.tap()
        XCTAssertTrue(app.buttons["Open PDF"].waitForExistence(timeout: 10))
        app.swipeUp()
        app.swipeUp()
        XCTAssertTrue(element("New car: BMW 320d · B-CD 567?").waitForExistence(timeout: 5))
        try audit()
    }

    private func openCar() {
        tab("Folders").tap()
        let car = reveal(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Car")).firstMatch)
        XCTAssertTrue(car.waitForExistence(timeout: 5))
        car.tap()
        XCTAssertTrue(app.navigationBars["Car"].waitForExistence(timeout: 5))
    }

    func testFolderWithSubfolders() throws {
        tab("Folders").tap()
        let work = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Work")).firstMatch
        XCTAssertTrue(work.waitForExistence(timeout: 5))
        work.tap()
        XCTAssertTrue(app.navigationBars["Work"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Norvik GmbH")).firstMatch.exists)
        try audit()
    }

    func testLabelScreen() throws {
        tab("Folders").tap()
        let salary = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Salary")).firstMatch
        XCTAssertTrue(salary.waitForExistence(timeout: 5))
        salary.tap()
        XCTAssertTrue(app.navigationBars["Salary"].waitForExistence(timeout: 5))
        try audit()
    }

    func testAllSorted() throws {
        app.terminate()
        let inbox = folder.appending(path: "Inbox", directoryHint: .isDirectory)
        for file in try FileManager.default.contentsOfDirectory(at: inbox, includingPropertiesForKeys: nil) {
            try FileManager.default.removeItem(at: file)
        }
        app.launch()
        XCTAssertTrue(element("All sorted.").waitForExistence(timeout: 10))
        try audit()
    }

    func testSearch() throws {
        try auditSearch()
    }

    func testSearchAtTheLargestTextSize() throws {
        app.terminate()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        try auditSearch()
    }

    /// The empty state, Suggestions while typing, a token with results, Recent, then a Me suggestion and its token.
    private func auditSearch() throws {
        tab("Search").tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        try audit()
        field.tap()
        field.typeText("Lichtwerke")
        XCTAssertTrue(element("In the file name: 2026-10-28 · Lichtwerke").waitForExistence(timeout: 5))
        try audit()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: "Lichtwerke".count))
        field.typeText("Ins")
        let topic = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Insurance, topic")).firstMatch
        XCTAssertTrue(topic.waitForExistence(timeout: 5))
        try audit()
        topic.tap()
        XCTAssertTrue(element("Apartment › Insurance · 1 Aug 2026").waitForExistence(timeout: 5))
        try audit()
        field.tap()
        for _ in 0..<2 where (field.value as? String)?.contains("\u{FFFC}") == true {
            field.typeText(XCUIKeyboardKey.delete.rawValue)
        }
        XCTAssertTrue(app.buttons["Recent search, Insurance, topic"].waitForExistence(timeout: 5))
        try audit()
        field.tap()
        field.typeText("Ausweis")
        let me = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "ID papers, me")).firstMatch
        XCTAssertTrue(me.waitForExistence(timeout: 5))
        try audit()
        me.tap()
        XCTAssertTrue(app.buttons["search-me-entry"].firstMatch.waitForExistence(timeout: 5))
        try audit()
    }

    /// At half height the dimmed screen behind the sheet shows words VoiceOver rightly can't reach, which the audit flags
    /// as "potentially inaccessible" with no element to name.
    private func expandSheet() {
        let grabber = app.buttons["Sheet Grabber"]
        grabber.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.2, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.05)))
        let expanded = expectation(for: NSPredicate(format: "value == %@", "Expanded"), evaluatedWith: grabber)
        wait(for: [expanded], timeout: 5)
    }

    /// The same folder copy again, in dark mode (Dom Test's `-DomDark`).
    private func relaunchInDark() {
        app.terminate()
        app.launchArguments += ["-DomDark", "YES"]
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Ready to file")).firstMatch
            .waitForExistence(timeout: 10))
    }

    /// Dom's own bar, not the hidden system one.
    private func tab(_ name: String) -> XCUIElement {
        app.descendants(matching: .any)["Tabs"].buttons[name]
    }

    private func card(_ sender: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", sender)).firstMatch
    }

    private var todayCell: XCUIElement {
        app.buttons.matching(identifier: "day-cell").matching(NSPredicate(format: "label BEGINSWITH %@", "Today,")).firstMatch
    }

    private func element(_ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    private static let tabNames: Set<String> = ["Inbox", "Upcoming", "Folders", "Search"]

    /// Dynamic Type and clipping are checked by eye at the largest text size instead: in the simulator these two audits
    /// flag plain system fonts that do grow (and leave the screen mid-relayout for the contrast check).
    /// `letterPageIsAnImage`: the edit screen shows a whole page, and the audit finds its printed words "potentially
    /// inaccessible" with no element to name. The page is one labelled element ("Letter, 2 pages"), as on every other screen.
    /// `pinnedAbove`: the top of a sheet's pinned buttons; text scrolled under them is measured against the cut-off part.
    private func audit(letterPageIsAnImage: Bool = false, pinnedAbove: CGFloat? = nil) throws {
        try app.performAccessibilityAudit(for: .all.subtracting([.dynamicType, .textClipped])) {
            if letterPageIsAnImage, $0.auditType == .elementDetection, $0.element == nil { return true }
            if let pinnedAbove, $0.auditType == .contrast, let element = $0.element, element.frame.maxY > pinnedAbove { return true }
            return self.isExpected($0)
        }
    }

    private func isExpected(_ issue: XCUIAccessibilityAuditIssue) -> Bool {
        let suggestions = app.otherElements["SystemInputAssistantView"]
        if let element = issue.element, suggestions.exists, suggestions.frame.contains(element.frame) {
            // The keyboard's empty suggestion cells.
            return true
        }
        guard let element = issue.element, issue.auditType == .contrast else { return false }
        let top = app.navigationBars.firstMatch
        let tabs = app.descendants(matching: .any)["Tabs"]
        switch element.elementType {
        case .button where ["Edit", "Done", "Cancel", "Save", "Add", "Open PDF"].contains(element.label) && app.navigationBars.buttons[element.label].exists:
            // Measured against the bar's glass edge: it fails even as black on white. Any bar: with a sheet over
            // Settings, the first bar is the one behind it.
            return true
        case .button where element.frame.minY < top.frame.maxY && !top.buttons[element.label].exists:
            // A row read as one button (the Me page's) scrolled (even partly) under the top bar, faded on purpose
            // by the system's scroll edge effect, like the text below.
            return true
        case .searchField:
            // The system search field's grey placeholder.
            return true
        case .staticText where element.frame.minY < top.frame.maxY && !top.staticTexts[element.label].exists:
            // Content scrolled (even partly) under the top bar, faded on purpose by the system's scroll edge effect.
            return true
        case .staticText where top.staticTexts[element.label].exists:
            // The system's inline title on the bar's glass, measured against a white letter page scrolled under it.
            return true
        case .staticText where tabs.exists && element.frame.maxY > tabs.frame.minY:
            // A row scrolled under the glass tab bar, or below it at the screen's faded bottom edge.
            return true
        case .staticText where element.label.hasPrefix("Nothing in ") && element.label.hasSuffix(" yet"):
            // Apple's ContentUnavailableView styles its own title.
            return true
        case .staticText:
            // The tab bar's labels sit on glass.
            return Self.tabNames.contains(element.label) && element.frame.minY > app.frame.height - 100
        default:
            return false
        }
    }
}
