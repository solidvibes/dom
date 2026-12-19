import XCTest

/// Runs the test app on a copy of `Fixture/Dom` (made-up letters): four ready (one suggesting `Work/Norvik GmbH/Payroll`,
/// a listed topic whose folder isn't made yet; Lichtwerke marked To pay, with a due date that has passed and payment details to copy;
/// a Sportverein Example letter to Jamie Muster asking "Not for you?", `NotForYouTests`), one that needs a look,
/// three being read (one a Heimschutz policy whose labelled number is on the Lindenstr. 12 card, so it goes to
/// `Apartment/Insurance`; one a Lichtwerke bill with a labelled total, pay-by day, recipient and IBAN, whose payment
/// details the iPhone shows before the Mac reads it; `Fixture/Bills` holds two more bills a test copies in), one filed in `Work/Norvik GmbH` waiting to be read again, one filed in `Car` marked Paid with a to-do due in 2030, two Kestrel letters in the old folder `Car/Kestrel` with a tidy-up guess (`TidyUpTests`), and two sorting rules, one of which made the Finanzamt suggestion (`RuleSheetTests`). British English, so dates read "15 Nov 2026" whatever the simulator's region.
final class InboxFlowTests: XCTestCase {
    private var folder: URL!
    private var app: XCUIApplication!

    private static let bill = "2026-10-28 · Lichtwerke · Electricity bill · October.pdf"
    private static let tax = "2026-10-20 · Finanzamt · Notice · Tax 2025.pdf"
    private static let payslip = "2026-10-30 · Norvik GmbH · Payslip · October.pdf"
    private static let notForYou = "2026-11-01 · Sportverein Example · Membership letter · 2027.pdf"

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

    func testInboxShowsEachKindOfLetter() {
        XCTAssertTrue(element("Ready to file, 4").waitForExistence(timeout: 10))
        XCTAssertTrue(element("4 letters are ready to file, 1 needs a look.").exists)
        XCTAssertTrue(element("Payment: to pay.").exists)
        XCTAssertTrue(element("Suggested folder: Apartment").exists)
        XCTAssertTrue(element("Pay Lichtwerke €84.20 by 15").exists)
        XCTAssertTrue(element("Nothing to do").exists)
        XCTAssertTrue(element("Suggested folder: Work, Norvik GmbH, Payroll.").exists)
        XCTAssertFalse(element("Payroll. New topic").exists, "Payroll is on the list, so it isn't new")
        scrollTo(element("Needs a look, 1"))
        XCTAssertTrue(element("Needs a look, 1").exists)
        scrollTo(element("Being read, 3"))
        XCTAssertTrue(element("Being read, 3").waitForExistence(timeout: 5))
        XCTAssertTrue(element("Dom couldn't read this one").exists)
        XCTAssertTrue(element("Waiting for the Mac").exists)
        screenshot("Inbox")
    }

    func testInboxSaysWhatTheMacReaderIsDoing() {
        XCTAssertTrue(element("Ready to file, 4").waitForExistence(timeout: 10))
        XCTAssertTrue(element("No Mac reads your letters yet.").exists, "The fixture has no sorter.json and two letters wait")

        relaunch(readerState: "reading")
        XCTAssertTrue(element("Reading 2 of 5 on MacBook Air").waitForExistence(timeout: 10))
        screenshot("Reader line: reading")

        relaunch(readerState: "cannotReachModel")
        XCTAssertTrue(element("can't reach the AI model on MacBook Air. Open Ollama there.").waitForExistence(timeout: 10))
        screenshot("Reader line: stuck")

        relaunch(readerState: "idle")
        XCTAssertTrue(element("Ready to file, 4").waitForExistence(timeout: 10))
        XCTAssertFalse(element("MacBook Air").exists, "Idle and fine: no line")
        XCTAssertFalse(element("No Mac reads your letters yet.").exists, "The idle sorter.json was written")
    }

    func testAddOffersScanAndBrowse() {
        XCTAssertTrue(element("Ready to file, 4").waitForExistence(timeout: 10))
        app.descendants(matching: .any)["Add"].tap()
        XCTAssertTrue(app.buttons["Scan"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Browse"].exists)
        XCTAssertTrue(element("Or share a PDF to Dom Test from any app.").exists)
        screenshot("Add to Inbox")
    }

    func testCardsShowTheFirstPageOrAPlaceholder() {
        let bill = card("Lichtwerke")
        XCTAssertTrue(bill.waitForExistence(timeout: 10))
        let picture = app.descendants(matching: .any).matching(identifier: "letter-card-picture")
            .matching(NSPredicate(format: "label BEGINSWITH %@", "Lichtwerke")).firstMatch
        XCTAssertTrue(picture.waitForExistence(timeout: 5), "Dom Sorter wrote a thumbnail for this letter")
        let scan = app.descendants(matching: .any).matching(identifier: "letter-card-placeholder")
            .matching(NSPredicate(format: "label CONTAINS %@", "Dom couldn't read this one")).firstMatch
        scrollTo(scan)
        XCTAssertTrue(scan.exists, "The needs-a-look scan has no thumbnail, so it shows the drawn page")
    }

    func testAllSortedWhenInboxIsEmpty() throws {
        XCTAssertTrue(element("Ready to file, 4").waitForExistence(timeout: 10))
        app.terminate()
        let inbox = folder.appending(path: "Inbox", directoryHint: .isDirectory)
        for file in try FileManager.default.contentsOfDirectory(at: inbox, includingPropertiesForKeys: nil) {
            try FileManager.default.removeItem(at: file)
        }
        app.launch()
        XCTAssertTrue(app.staticTexts["All sorted."].waitForExistence(timeout: 10))
        XCTAssertFalse(element("Ready to file").exists)
        screenshot("All sorted")
    }

    func testNewLetterGetsItsRuleSuggestionBeforeTheMacReadsIt() throws {
        XCTAssertTrue(element("Ready to file, 4").waitForExistence(timeout: 10))
        app.terminate()
        let inbox = folder.appending(path: "Inbox", directoryHint: .isDirectory)
        try FileManager.default.copyItem(at: inbox.appending(path: Self.tax), to: inbox.appending(path: "Scan 2026-11-02 at 08.15.00.pdf"))
        app.launch()
        let file = app.buttons["File in Bank & Tax"]
        scrollTo(file)
        let card = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Scan 2026-11-02")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        let suggestion = NSPredicate(format: "label CONTAINS %@", "Suggested folder: Bank & Tax. From your rule.")
        expectation(for: suggestion, evaluatedWith: card)
        waitForExpectations(timeout: 10)
        XCTAssertTrue(file.isHittable)
        XCTAssertTrue(exists("Inbox", "Scan 2026-11-02 at 08.15.00.pdf"), "The iPhone only suggests; the letter stays as it is")
        XCTAssertTrue(exists(".dom/text", "bbe9913a277e450e8f4a11337adb94568ebeb6f49a0573b374246c8cd0c59bbe.txt"), "The iPhone saved the letter's text")
        screenshot("Rule suggestion before reading")
    }

    func testFileANumberLetterBeforeTheMacNamesItThenUndo() throws {
        let file = app.buttons["File in Insurance"]
        XCTAssertTrue(element("Ready to file, 4").waitForExistence(timeout: 10))
        scrollTo(file)
        XCTAssertTrue(file.waitForExistence(timeout: 10))
        let card = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Scan 2026-11-03")).firstMatch
        XCTAssertTrue(card.label.contains("Suggested folder: Apartment, Insurance."))
        XCTAssertFalse(card.label.contains("From your rule"), "A known number decides; no rule")
        screenshot("Number letter being read")

        file.tap()
        let waiting = element("Filing in Apartment › Insurance once your Mac names it")
        XCTAssertTrue(waiting.waitForExistence(timeout: 5))
        XCTAssertFalse(file.exists)
        XCTAssertTrue(card.label.contains("Suggested folder: Apartment, Insurance."), "The chip stays")
        XCTAssertTrue(exists("Inbox", "Scan 2026-11-03 at 08.30.00.pdf"), "Only the Mac moves it, after naming it")
        let request = try fileRequest()
        XCTAssertEqual(request["folder"] as? String, "Apartment/Insurance")
        XCTAssertEqual(request["slot"] as? String, "homeContents")
        XCTAssertNil(request["cancelled"])
        screenshot("Filing once the Mac names it")

        app.buttons["Undo"].tap()
        XCTAssertTrue(file.waitForExistence(timeout: 5))
        XCTAssertFalse(waiting.exists)
        XCTAssertEqual(try fileRequest()["cancelled"] as? Bool, true)
    }

    func testBillBeingReadShowsWhatToPay() {
        XCTAssertTrue(element("Ready to file, 4").waitForExistence(timeout: 10))
        let details = app.buttons["payment-details"]
        scrollTo(details)
        XCTAssertTrue(details.waitForExistence(timeout: 30))
        scrollTo(details)
        let card = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Scan 2026-11-04")).firstMatch
        XCTAssertTrue(card.label.contains("Amount due €84.20, pay by 17 December."))
        app.swipeUp()
        screenshot("Bill being read")

        details.tap()
        XCTAssertTrue(app.descendants(matching: .any)["payment-sheet"].waitForExistence(timeout: 10))
        XCTAssertTrue(element("Recipient").exists)
        XCTAssertTrue(element("Lichtwerke GmbH").exists)
        XCTAssertTrue(element("DE89 3704 0044 0532 0130 00").exists)
        let copy = app.buttons["copy-iban"]
        copy.tap()
        XCTAssertTrue(copy.staticTexts["Copied"].exists, "Shown for 1.5 seconds after the tap")
        screenshot("Payment details before the Mac")
        let code = app.descendants(matching: .any)["giro-code"]
        scrollTo(code)
        XCTAssertTrue(code.exists)
        let line = element("Found on your iPhone. Your Mac adds the rest when it reads the letter.")
        scrollTo(line)
        XCTAssertTrue(line.exists)
        screenshot("GiroCode before the Mac")
    }

    func testBillsWithoutARecipientOrWithTwoIBANs() throws {
        XCTAssertTrue(element("Ready to file, 4").waitForExistence(timeout: 10))
        app.terminate()
        try useBill("Scan 2026-11-05 at 10.00.00.pdf")
        app.launch()
        let details = app.buttons["payment-details"]
        scrollTo(details)
        XCTAssertTrue(details.waitForExistence(timeout: 30))
        XCTAssertTrue(element("Amount due €312.40.").exists)
        details.tap()
        XCTAssertTrue(element("DE02 1203 0000 0000 2020 51").waitForExistence(timeout: 10))
        XCTAssertFalse(element("Recipient").exists, "No labelled recipient")
        XCTAssertFalse(app.descendants(matching: .any)["giro-code"].exists)
        XCTAssertTrue(element("Your Mac adds the recipient and the GiroCode when it reads the letter.").exists)
        screenshot("Payment details without a GiroCode")

        app.terminate()
        try useBill("Scan 2026-11-06 at 10.00.00.pdf")
        app.launch()
        scrollTo(details)
        XCTAssertTrue(details.waitForExistence(timeout: 30))
        XCTAssertTrue(element("Amount due €145.00, pay by 15 January.").exists)
        details.tap()
        let differ = app.descendants(matching: .any)["readings-differ"]
        XCTAssertTrue(differ.waitForExistence(timeout: 10))
        XCTAssertTrue(element("DE89 3704 0044 0532 0130 00").exists, "The own text's IBAN is kept")
        XCTAssertFalse(app.descendants(matching: .any)["giro-code"].exists)
        XCTAssertFalse(element("Your Mac adds").exists)
        screenshot("Payment details, two IBANs")
    }

    /// Only this bill from `Fixture/Bills` waits in Inbox with payment details, with any saved texts it comes with.
    private func useBill(_ name: String) throws {
        let manager = FileManager.default
        let inbox = folder.appending(path: "Inbox", directoryHint: .isDirectory)
        for other in ["Scan 2026-11-04 at 10.00.00.pdf", "Scan 2026-11-05 at 10.00.00.pdf", "Scan 2026-11-06 at 10.00.00.pdf"] {
            try? manager.removeItem(at: inbox.appending(path: other))
        }
        let bills = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Fixture/Bills", directoryHint: .isDirectory)
        try manager.copyItem(at: bills.appending(path: "Inbox").appending(path: name), to: inbox.appending(path: name))
        let text = folder.appending(path: ".dom/text", directoryHint: .isDirectory)
        try manager.createDirectory(at: text, withIntermediateDirectories: true)
        for file in try manager.contentsOfDirectory(at: bills.appending(path: ".dom/text"), includingPropertiesForKeys: nil)
        where !manager.fileExists(atPath: text.appending(path: file.lastPathComponent).path(percentEncoded: false)) {
            try manager.copyItem(at: file, to: text.appending(path: file.lastPathComponent))
        }
    }

    /// The one filing request in the fixture copy.
    private func fileRequest() throws -> [String: Any] {
        let requests = folder.appending(path: ".dom/file-to", directoryHint: .isDirectory)
        let files = try FileManager.default.contentsOfDirectory(at: requests, includingPropertiesForKeys: nil)
        XCTAssertEqual(files.count, 1)
        let file = try XCTUnwrap(files.first)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
    }

    func testEditThenFileOneLetter() throws {
        XCTAssertTrue(card("Lichtwerke").waitForExistence(timeout: 10))
        card("Lichtwerke").tap()
        scrollTo(app.buttons["File in Apartment"])
        XCTAssertTrue(app.buttons["File in Apartment"].isHittable)
        screenshot("Document")

        let edit = app.buttons["Edit"]
        scrollTo(edit, back: true)
        edit.tap()
        let subject = app.textFields["Subject"]
        XCTAssertTrue(subject.waitForExistence(timeout: 5))
        subject.tap()
        subject.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 12) + "November")
        let renamed = "2026-10-28 · Lichtwerke · Electricity bill · November.pdf"
        scrollTo(element(renamed))
        XCTAssertTrue(element(renamed).waitForExistence(timeout: 5))
        screenshot("Editing")
        let done = app.buttons["Done"]
        scrollTo(done, back: true)
        done.tap()

        let fileButton = app.buttons["File in Apartment"]
        scrollTo(fileButton)
        XCTAssertTrue(fileButton.isHittable)
        fileButton.tap()
        XCTAssertTrue(element("Ready to file, 3").waitForExistence(timeout: 10))
        XCTAssertTrue(exists("Apartment", renamed))
        XCTAssertFalse(exists("Inbox", Self.bill))
        screenshot("Filed one")
    }

    func testFileAllAsSuggestedThenUndo() {
        let fileAll = app.buttons["File all as suggested"]
        XCTAssertTrue(element("Ready to file, 4").waitForExistence(timeout: 10))
        scrollTo(fileAll)
        XCTAssertTrue(fileAll.exists)
        fileAll.tap()
        XCTAssertTrue(element("Filed 3 letters").waitForExistence(timeout: 5))
        XCTAssertTrue(exists("Apartment", Self.bill))
        XCTAssertTrue(exists("Bank & Tax", Self.tax))
        XCTAssertTrue(exists("Work/Norvik GmbH/Payroll", Self.payslip), "A topic on the list gets its folder")
        XCTAssertTrue(exists("Inbox", Self.notForYou), "A letter that asks Not for you? stays")
        screenshot("Filed all")

        app.buttons["Undo"].tap()
        XCTAssertTrue(element("Ready to file, 4").waitForExistence(timeout: 10))
        XCTAssertTrue(exists("Inbox", Self.bill))
        XCTAssertTrue(exists("Inbox", Self.tax))
        XCTAssertTrue(exists("Inbox", Self.payslip))
        XCTAssertTrue(exists("Inbox", "Scan 2026-10-30 at 09.12.44.pdf"))
    }

    func testFileIntoAListedTopicMakesItsFolder() {
        XCTAssertTrue(card("Norvik GmbH").waitForExistence(timeout: 10))
        card("Norvik GmbH").tap()
        let fileButton = app.buttons["File in Payroll"]
        scrollTo(fileButton)
        XCTAssertTrue(fileButton.isHittable)
        XCTAssertFalse(element("joins the topics").exists, "A listed topic joins nothing")
        screenshot("Document, listed topic")

        app.buttons["Folder: Work, Norvik GmbH, Payroll"].tap()
        XCTAssertTrue(element("Suggested").waitForExistence(timeout: 5))
        let payroll = app.buttons["Work, Norvik GmbH, Payroll. Made when you file"]
        scrollTo(payroll)
        XCTAssertTrue(payroll.exists, "The suggestion's folder is open, its topic made when you file")
        screenshot("Folder picker")
        app.buttons["Cancel"].tap()

        scrollTo(fileButton)
        fileButton.tap()
        XCTAssertTrue(element("Ready to file, 3").waitForExistence(timeout: 10))
        XCTAssertTrue(exists("Work/Norvik GmbH/Payroll", Self.payslip))

        app.descendants(matching: .any)["Tabs"].buttons["Folders"].tap()
        let work = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Work")).firstMatch
        XCTAssertTrue(work.waitForExistence(timeout: 5))
        work.tap()
        XCTAssertTrue(element("Norvik GmbH").waitForExistence(timeout: 5))
        screenshot("Folder with subfolders")
    }

    func testNewTopicSaysItJoinsTheList() {
        XCTAssertTrue(card("Lichtwerke").waitForExistence(timeout: 10))
        card("Lichtwerke").tap()
        let folderRow = app.buttons["Folder: Apartment"]
        scrollTo(folderRow)
        folderRow.tap()
        XCTAssertTrue(element("Suggested").waitForExistence(timeout: 5))
        app.buttons["disclose-Apartment"].tap()
        let newFolder = app.buttons["new-folder-in-Apartment"]
        scrollTo(newFolder)
        XCTAssertTrue(newFolder.isHittable, "The last row of an open folder")
        newFolder.tap()
        let name = app.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertTrue(element("A new folder in Apartment joins its topics.").exists)
        name.typeText("Parking\n")
        XCTAssertTrue(app.buttons["Apartment, Parking. Made when you file"].waitForExistence(timeout: 5))
        app.buttons["Choose"].tap()

        let fileButton = app.buttons["File in new topic “Parking”"]
        scrollTo(fileButton)
        XCTAssertTrue(fileButton.isHittable)
        XCTAssertTrue(element("“Parking” joins the topics for Apartment, so Dom can use it next time.").exists)
        screenshot("Document, new topic")
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appending(path: "Apartment/Parking").path(percentEncoded: false)))
    }

    func testSwitchingThePaymentMark() {
        let bill = card("Lichtwerke")
        XCTAssertTrue(bill.waitForExistence(timeout: 10))
        XCTAssertTrue(bill.label.contains("Payment: to pay."))
        bill.tap()
        let menu = app.buttons["Payment: To pay"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        screenshot("Document, to pay")
        menu.tap()
        XCTAssertTrue(app.buttons["No payment"].waitForExistence(timeout: 5))
        screenshot("Payment menu")
        app.buttons["Paid"].tap()
        XCTAssertTrue(app.buttons["Payment: Paid"].waitForExistence(timeout: 5))
        screenshot("Document, paid")

        app.buttons["BackButton"].tap()
        XCTAssertTrue(card("Lichtwerke").waitForExistence(timeout: 5))
        XCTAssertTrue(card("Lichtwerke").label.contains("Payment: paid."))
    }

    func testNewSubfolder() {
        app.descendants(matching: .any)["Tabs"].buttons["Folders"].tap()
        let work = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Work")).firstMatch
        XCTAssertTrue(work.waitForExistence(timeout: 5))
        work.tap()
        let newFolder = app.buttons["new-folder"]
        XCTAssertTrue(newFolder.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["New subfolder"].exists, "The toolbar button is gone")
        newFolder.tap()
        let name = app.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.typeText("Travel\n")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Travel")).firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appending(path: "Work/Travel").path(percentEncoded: false)))
        XCTAssertTrue(newFolder.waitForExistence(timeout: 5), "The New folder row comes back after the field closes")

        newFolder.tap()
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.typeText("norvik gmbh\n")
        XCTAssertTrue(element("There's already a folder called").waitForExistence(timeout: 5))
        screenshot("New folder, name taken")

        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Norvik GmbH")).firstMatch.tap()
        XCTAssertTrue(app.buttons["new-folder"].waitForExistence(timeout: 5), "Level 2 can have subfolders")
        screenshot("New folder")
    }

    func testRemoveALabel() throws {
        XCTAssertTrue(card("Lichtwerke").waitForExistence(timeout: 10))
        card("Lichtwerke").tap()
        let remove = app.buttons["Remove Lichtwerke"]
        scrollTo(remove)
        XCTAssertTrue(remove.isHittable)
        screenshot("Labels")
        remove.tap()
        XCTAssertTrue(app.buttons["Remove Lichtwerke"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Remove Electricity"].exists)
        let details = folder.appending(path: ".dom/0207f0cdceb6f69fcdc6eda852dbfdc63dff309dbf09418fb0337cb0121f3f33.json")
        let fields = try JSONSerialization.jsonObject(with: Data(contentsOf: details)) as? [String: Any]
        XCTAssertEqual(fields?["labels"] as? [String], ["Electricity"])
    }

    func testLetterWithAPastDueDate() {
        XCTAssertTrue(card("Lichtwerke").waitForExistence(timeout: 10))
        card("Lichtwerke").tap()
        XCTAssertTrue(app.staticTexts["Lichtwerke"].waitForExistence(timeout: 5), "The sender heads the summary card")
        XCTAssertTrue(element("Ready to file").exists)
        XCTAssertTrue(element("15 Nov 2026").exists)
        XCTAssertTrue(element("€84.20").exists)
        XCTAssertTrue(app.switches.firstMatch.exists)
        screenshot("Document, top")
    }

    func testPaymentDetailsToCopyAndScan() {
        XCTAssertTrue(card("Lichtwerke").waitForExistence(timeout: 10))
        card("Lichtwerke").tap()
        let copy = app.buttons["copy-iban"]
        scrollTo(copy)
        XCTAssertTrue(element("DE89 3704 0044 0532 0130 00").exists)
        XCTAssertTrue(element("RE-2026-10-4471").exists)
        XCTAssertEqual(copy.label, "Copy IBAN")
        copy.tap()
        XCTAssertTrue(element("Copied").waitForExistence(timeout: 2))
        let code = element("GiroCode")
        scrollTo(code)
        XCTAssertTrue(code.exists)
        screenshot("Payment details")
        app.swipeUp()
        screenshot("GiroCode")
    }

    func testLetterThatNeedsALook() {
        let scan = card("Scan 2026-10-30")
        XCTAssertTrue(card("Lichtwerke").waitForExistence(timeout: 10))
        scrollTo(scan)
        XCTAssertTrue(scan.exists)
        scan.tap()
        XCTAssertTrue(element("Check the details and fix them with Edit.").waitForExistence(timeout: 5))
        XCTAssertTrue(element("Needs a look").exists)
        XCTAssertTrue(element("Sender not found").exists)
        screenshot("Document, needs a look")
    }

    func testFiledLetterWithAnUpcomingDueDate() {
        app.descendants(matching: .any)["Tabs"].buttons["Folders"].tap()
        let car = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Car")).firstMatch
        XCTAssertTrue(car.waitForExistence(timeout: 5))
        car.tap()
        scrollTo(card("HKV"))
        XCTAssertTrue(card("HKV").waitForExistence(timeout: 5))
        XCTAssertTrue(card("HKV").label.contains("Paid"), "The folder card line ends with the payment mark")
        card("HKV").tap()
        XCTAssertTrue(element("Filed in Car").waitForExistence(timeout: 5))
        XCTAssertTrue(element("1 Jan 2030").exists)
        XCTAssertTrue(element("Pay the car insurance").exists)
        XCTAssertTrue(app.buttons["Payment: Paid"].exists)
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "File in")).firstMatch.exists)
        screenshot("Document, filed")
    }

    func testMoveAFiledLetterThenUndo() {
        let renewal = "2026-11-02 · HKV · Car insurance · Renewal.pdf"
        app.descendants(matching: .any)["Tabs"].buttons["Folders"].tap()
        let car = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Car")).firstMatch
        XCTAssertTrue(car.waitForExistence(timeout: 5))
        car.tap()
        scrollTo(card("HKV"))
        card("HKV").tap()
        let moveTo = app.buttons["Move to…"]
        scrollTo(moveTo)
        moveTo.tap()
        let search = app.searchFields["Search folders"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("bank")
        let bank = app.buttons["Bank & Tax"]
        XCTAssertTrue(bank.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Move here"].isEnabled, "A pick is needed first")
        bank.tap()
        app.buttons["Move here"].tap()

        XCTAssertTrue(element("Moved to Bank & Tax").waitForExistence(timeout: 5))
        XCTAssertTrue(exists("Bank & Tax", renewal))
        XCTAssertFalse(exists("Car", renewal))
        screenshot("Moved a filed letter")

        app.buttons["Undo"].tap()
        let back = expectation(for: NSPredicate { _, _ in self.exists("Car", renewal) }, evaluatedWith: nil)
        wait(for: [back], timeout: 5)
        XCTAssertFalse(exists("Bank & Tax", renewal))
    }

    func testMoveAnInboxLetterIntoANewFolder() throws {
        XCTAssertTrue(card("Lichtwerke").waitForExistence(timeout: 10))
        card("Lichtwerke").tap()
        let moveTo = app.buttons["Move to…"]
        scrollTo(moveTo)
        XCTAssertTrue(app.buttons["Folder: Apartment"].exists, "Inbox letters keep the folder row and File in")
        moveTo.tap()
        XCTAssertTrue(element("Suggested").waitForExistence(timeout: 5))
        app.buttons["disclose-Apartment"].tap()
        let newFolder = app.buttons["new-folder-in-Apartment"]
        scrollTo(newFolder)
        XCTAssertTrue(newFolder.isHittable, "The last row of an open folder")
        newFolder.tap()
        let name = app.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.typeText("Garden\n")
        app.buttons["File here"].tap()

        let filed = expectation(for: NSPredicate { _, _ in
            let tops = (try? FileManager.default.contentsOfDirectory(atPath: self.folder.path(percentEncoded: false))) ?? []
            return tops.contains { self.exists("\($0)/Garden", Self.bill) }
        }, evaluatedWith: nil)
        wait(for: [filed], timeout: 5)
        XCTAssertFalse(exists("Inbox", Self.bill))
    }

    func testReadAgainWaitsForTheMac() {
        XCTAssertTrue(card("Lichtwerke").waitForExistence(timeout: 10))
        card("Lichtwerke").tap()
        app.buttons["More"].tap()
        let readAgain = app.buttons["Read again"]
        XCTAssertTrue(readAgain.waitForExistence(timeout: 5))
        XCTAssertTrue(readAgain.isEnabled)
        readAgain.tap()
        XCTAssertTrue(element("Dom Test on your Mac hasn't been seen yet. Open it there to finish this.").waitForExistence(timeout: 5))
        app.buttons["More"].tap()
        XCTAssertTrue(app.buttons["Read again"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Read again"].isEnabled)
        screenshot("Document, read again")
    }

    /// The fixture's request is weeks old, so it counts as stalled; asked a minute ago, it waits.
    func testFiledLetterAlreadyWaitingToBeReadAgain() throws {
        let file = folder.appending(path: ".dom/1c5856cebf11e176591b3ed92e453814679d7c4a9ee6aa62055cab673a84a278.json")
        let asked = ISO8601DateFormatter().string(from: Date().addingTimeInterval(-60))
        let json = try String(contentsOf: file, encoding: .utf8)
            .replacingOccurrences(of: #""readAgain" : "2026-11-29T08:00:00Z""#, with: #""readAgain" : "\#(asked)""#)
        try Data(json.utf8).write(to: file)
        app.terminate()
        app.launch()

        openNorvikPayslip()
        XCTAssertTrue(element("Dom Test on your Mac hasn't been seen yet.").waitForExistence(timeout: 5))
        app.buttons["More"].tap()
        XCTAssertTrue(app.buttons["Read again"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Read again"].isEnabled)
    }

    /// Dom Sorter was seen a minute ago and reads one other letter first.
    func testWaitingToBeReadAgainSaysHowManyLettersAreAhead() throws {
        let other = String(repeating: "2e", count: 32)
        let payslip = "1c5856cebf11e176591b3ed92e453814679d7c4a9ee6aa62055cab673a84a278"
        let seen = ISO8601DateFormatter().string(from: Date().addingTimeInterval(-60))
        let heartbeat = #"{"hostName": "Made-up Mac", "heartbeat": "\#(seen)", "reading": "\#(other)", "queue": ["\#(other)", "\#(payslip)"]}"#
        try Data(heartbeat.utf8).write(to: folder.appending(path: ".dom/sorter.json"))
        app.terminate()
        app.launch()

        openNorvikPayslip()
        XCTAssertTrue(
            element("In line to be read again. Dom Test on your Mac checks about once a minute. 1 letter ahead.")
                .waitForExistence(timeout: 5)
        )
        screenshot("Document, in line to be read again")
    }

    private func openNorvikPayslip() {
        app.descendants(matching: .any)["Tabs"].buttons["Folders"].tap()
        let work = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Work")).firstMatch
        XCTAssertTrue(work.waitForExistence(timeout: 5))
        work.tap()
        let subfolder = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Norvik GmbH")).firstMatch
        XCTAssertTrue(subfolder.waitForExistence(timeout: 5))
        subfolder.tap()
        XCTAssertTrue(card("Norvik GmbH").waitForExistence(timeout: 5))
        card("Norvik GmbH").tap()
    }

    func testOpenPDFShowsACopyWithoutMarkup() {
        XCTAssertTrue(card("Lichtwerke").waitForExistence(timeout: 10))
        card("Lichtwerke").tap()
        let open = app.buttons["Open PDF"]
        XCTAssertTrue(open.waitForExistence(timeout: 5))
        for _ in 1...2 {
            open.tap()
            let done = app.buttons["QLOverlayDoneButtonAccessibilityIdentifier"]
            XCTAssertTrue(done.waitForExistence(timeout: 10))
            XCTAssertFalse(app.buttons["Markup"].exists)
            screenshot("Open PDF")
            done.tap()
            XCTAssertTrue(open.waitForExistence(timeout: 5))
        }
        XCTAssertTrue(exists("Inbox", Self.bill), "The original stays where it is")
    }

    func testEditingKeepsThePages() {
        XCTAssertTrue(card("Lichtwerke").waitForExistence(timeout: 10))
        card("Lichtwerke").tap()
        app.buttons["Edit"].tap()
        XCTAssertTrue(app.textFields["Subject"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["letter-pages"].exists)
        screenshot("Editing, pages")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["Open PDF"].waitForExistence(timeout: 5))
    }

    /// Scrolls until the element is on screen: lists only hold rows near the screen, and on a short screen
    /// (the closed iPhone Duo) a lot sits below the fold. `back` scrolls up, where a scrolled-away nav bar shows Edit again.
    /// With the keyboard up a swipe in the middle can land on the focused field and only move its cursor, so it drags along the left edge.
    private func scrollTo(_ element: XCUIElement, back: Bool = false) {
        var tries = 0
        while !element.isHittable && tries < 12 {
            if app.keyboards.count > 0 {
                let top = app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.15))
                let bottom = app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.5))
                if back { top.press(forDuration: 0.05, thenDragTo: bottom) } else { bottom.press(forDuration: 0.05, thenDragTo: top) }
            } else if back {
                app.swipeDown()
            } else {
                app.swipeUp()
            }
            tries += 1
        }
    }

    private func relaunch(readerState: String) {
        app.terminate()
        if let flag = app.launchArguments.firstIndex(of: "-DomReaderState") { app.launchArguments.removeSubrange(flag...flag + 1) }
        app.launchArguments += ["-DomReaderState", readerState]
        app.launch()
    }

    /// A letter card in a list, by its first words (the sender).
    private func card(_ sender: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", sender)).firstMatch
    }

    private func element(_ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    private func exists(_ folderName: String, _ fileName: String) -> Bool {
        FileManager.default.fileExists(atPath: folder.appending(path: folderName).appending(path: fileName).path(percentEncoded: false))
    }

    private func screenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
