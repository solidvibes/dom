import CryptoKit
import UIKit
import XCTest

/// The iPhone reads a letter itself when the household chose an online AI: on a copy of `Fixture/Dom` with a made-up
/// `reading.json` (Mistral) and the fake reader (`-DomReadingFake YES`, Dom Test only), so the network is never touched
/// and no key is used. `-DomImport` adds a made-up PDF as the Files picker would.
final class PhoneReadingTests: XCTestCase {
    private static let readName = "2026-12-01 · Example Energy · Electricity bill · Test.pdf"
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
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    func testAnImportedLetterIsReadOnThisIPhoneAndNamedInInbox() throws {
        let scans = try inboxNames().filter { $0.hasPrefix("Scan ") }
        let letter = try madeUpPDF()
        launch(["-DomReaderState", "idle", "-DomImport", letter.path(percentEncoded: false), "-DomReadingFakeDelay", "15"])

        XCTAssertTrue(element("Reading on this iPhone…").waitForExistence(timeout: 20))
        screenshot("Reading on this iPhone")
        let named = expectation(for: NSPredicate { _, _ in (try? self.inboxNames().contains(Self.readName)) == true }, evaluatedWith: nil)
        wait(for: [named], timeout: 40)
        XCTAssertEqual(try inboxNames().filter { $0.contains("Example Energy") }, [Self.readName], "Named once, in Inbox")
        XCTAssertEqual(try inboxNames().filter { $0.hasPrefix("Scan ") }, scans, "The Mac's letters are left to the Mac")

        scrollTo(element("Example Energy"))
        element("Example Energy").tap()
        XCTAssertTrue(element("Read on this iPhone with Mistral.").waitForExistence(timeout: 10))
        screenshot("Read on this iPhone")
    }

    func testLettersAnotherDeviceClaimedOrGaveUpAreNotRead() throws {
        let scans = try inboxNames().filter { $0.hasPrefix("Scan ") }.sorted()
        // The first scan needs a look (it has details); the others are being read.
        let given = try XCTUnwrap(scans.last)
        for scan in scans {
            try writeClaim(for: scan, released: scan == given)
        }
        launch([])

        scrollTo(element("Waiting for your Mac"))
        XCTAssertTrue(element("Waiting for your Mac").waitForExistence(timeout: 10))
        screenshot("Waiting for your Mac")
        sleep(6)
        XCTAssertEqual(try inboxNames().filter { $0.hasPrefix("Scan ") }.sorted(), scans, "Nothing renamed")
        XCTAssertFalse(element("Example Energy").exists, "Nothing read on this iPhone")
    }

    private func launch(_ arguments: [String]) {
        app.launchArguments = [
            "-DomFolderPath", folder.path(percentEncoded: false), "-DomReadingFake", "YES", "-AppleLanguages", "(en-GB)",
            "-AppleLocale", "en_GB",
        ] + arguments
        app.launch()
    }

    private func inboxNames() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.appending(path: "Inbox").path(percentEncoded: false))
            .filter { !$0.hasPrefix(".") }
    }

    /// A one-page PDF with made-up text, unique each run, outside the Dom folder.
    private func madeUpPDF() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "Made-up letter \(UUID().uuidString).pdf")
        let page = CGRect(x: 0, y: 0, width: 595, height: 842)
        let text = "Example Energy\n01.12.2026\nMade-up electricity bill for the iPhone reading test\nReference \(UUID().uuidString)"
        try UIGraphicsPDFRenderer(bounds: page).writePDF(to: url) { context in
            context.beginPage()
            (text as NSString).draw(in: page.insetBy(dx: 60, dy: 80), withAttributes: [.font: UIFont.systemFont(ofSize: 16)])
        }
        return url
    }

    /// A fresh claim of another device (a Mac), or one an iPhone gave up (released), on an Inbox letter.
    private func writeClaim(for name: String, released: Bool) throws {
        let data = try Data(contentsOf: folder.appending(path: "Inbox").appending(path: name))
        let id = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let claims = folder.appending(path: ".dom/claims", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: claims, withIntermediateDirectories: true)
        let now = ISO8601DateFormatter().string(from: .now)
        try Data(#"{"installID": "other-device", "device": "\#(released ? "iPhone" : "mac")", "claimedAt": "\#(now)", "released": \#(released)}"#.utf8)
            .write(to: claims.appending(path: "\(id).json"))
    }

    private func element(_ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    private func scrollTo(_ element: XCUIElement) {
        var tries = 0
        while !element.isHittable && tries < 8 {
            app.swipeUp()
            tries += 1
        }
    }

    private func screenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
