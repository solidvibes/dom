import DomCore
import Testing

struct FolderPathTests {
    @Test func pathAndDisplay() throws {
        let path = try #require(FolderPath(path: "Work/Norvik GmbH/Payroll"))
        #expect(path.components == ["Work", "Norvik GmbH", "Payroll"])
        #expect(path.path == "Work/Norvik GmbH/Payroll")
        #expect(path.display == "Work › Norvik GmbH › Payroll")
        #expect(path.name == "Payroll")
        #expect(path.top == "Work")
        #expect(FolderPath(path: "Work")?.display == "Work")
        #expect(FolderPath.display(of: "Bank & Tax/ING") == "Bank & Tax › ING")
    }

    @Test func traversalAndHiddenNamesAreRefused() {
        #expect(FolderPath(path: "Work/..") == nil)
        #expect(FolderPath(path: "../Work") == nil)
        #expect(FolderPath(path: "Work/.hidden") == nil)
        #expect(FolderPath(path: "Work/ .hidden") == nil)
        #expect(FolderPath(path: "/Users/x") == nil)
        #expect(FolderPath(path: "Work//Norvik") == nil)
        #expect(FolderPath(path: "") == nil)
        #expect(FolderPath(["Work", "  "]) == nil)
    }

    @Test func slashesAndArrowsInAPartAreRemoved() {
        #expect(FolderPath(["Work", "Norvik/GmbH"])?.path == "Work/NorvikGmbH")
        #expect(FolderPath(["Work", "a›b"])?.path == "Work/ab")
        #expect(FolderPath(["Work", "a:b\\c·d"])?.path == "Work/abcd")
        #expect(FolderPath(["Work", "Norvik\u{202E}GmbH"])?.path == "Work/NorvikGmbH")
    }

    @Test func depthAndLength() {
        #expect(FolderPath(path: "A/B/C") != nil)
        #expect(FolderPath(path: "A/B/C/D") == nil)
        #expect(FolderPath(path: "A/B")?.appending("C")?.path == "A/B/C")
        #expect(FolderPath(path: "A/B/C")?.appending("D") == nil)
        #expect(FolderPath(["Work", String(repeating: "x", count: 41)]) != nil)
        #expect(FolderPath.cleanName(String(repeating: "x", count: 40)) != nil)
        #expect(FolderPath.cleanName(String(repeating: "x", count: 41)) == nil)
    }

    @Test func inboxIsNeverAFolderToFileInto() {
        #expect(FolderPath(path: "Inbox") == nil)
        #expect(FolderPath(path: "inbox/Old") == nil)
        #expect(FolderPath(path: "Work/Inbox") != nil)
    }

    @Test func matchingTakesTheDiskSpelling() throws {
        let existing = ["Bank & Tax", "Work", "Work/Norvik GmbH", "Work/Norvik GmbH/Payroll"]
        #expect(FolderPath(path: "work/norvik gmbh")?.matched(in: existing).path == "Work/Norvik GmbH")
        #expect(FolderPath(path: "WORK/norvik gmbh/payroll")?.matched(in: existing).path == "Work/Norvik GmbH/Payroll")
        #expect(FolderPath(path: "work/norvik gmbh/Contracts")?.matched(in: existing).path == "Work/Norvik GmbH/Contracts")
        #expect(FolderPath(path: "Garden/Tools")?.matched(in: existing).path == "Garden/Tools")
        #expect(FolderPath(path: "Notes A B")?.matched(in: ["Notes A · B"]).path == "Notes A · B")
    }
}
