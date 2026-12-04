import DomCore
import Testing

struct LabelRulesTests {
    let folders = ["Bank & Tax", "Work", "Work/Norvik GmbH"]

    @Test func cleaning() {
        #expect(LabelRules.clean("  Payroll\n", folders: folders) == "Payroll")
        #expect(LabelRules.clean("Pay\u{0007}roll", folders: folders) == "Payroll")
        #expect(LabelRules.clean("Norvik › GmbH", folders: folders) == "Norvik GmbH")
        #expect(LabelRules.clean("A/B", folders: folders) == "AB")
        #expect(LabelRules.clean(".hidden", folders: folders) == "hidden")
        #expect(LabelRules.clean(" › ", folders: folders) == nil)
    }

    @Test func lengthAndWords() {
        #expect(LabelRules.clean(String(repeating: "x", count: 30), folders: folders) != nil)
        #expect(LabelRules.clean(String(repeating: "x", count: 31), folders: folders) == nil)
        #expect(LabelRules.clean("One two three", folders: folders) == "One two three")
        #expect(LabelRules.clean("Extra or dental insurance", folders: folders) == "Extra or dental insurance")
        #expect(LabelRules.clean("One two three four five", folders: folders) == nil)
    }

    @Test func neverAFolderName() {
        #expect(LabelRules.clean("inbox", folders: folders) == nil)
        #expect(LabelRules.clean("work", folders: folders) == nil)
        #expect(LabelRules.clean("Bank & Tax", folders: folders) == nil)
        // `›` is removed, so a label can never equal a subfolder's suggestion tag.
        #expect(LabelRules.clean("Work › Norvik GmbH", folders: folders) == "Work Norvik GmbH")
        #expect(LabelRules.clean("Norvik GmbH", folders: folders) == "Norvik GmbH")
    }

    @Test func dedupeExistingSpellingAndCap() {
        #expect(LabelRules.cleaned(["payroll", "Payroll", "PAYROLL"], folders: folders) == ["payroll"])
        #expect(LabelRules.cleaned(["payroll", "norvik"], folders: folders, inUse: ["Payroll"]) == ["Payroll", "norvik"])
        #expect(LabelRules.cleaned(["Work", "A", "", "B", "C", "D"], folders: folders) == ["A", "B", "C"])
    }
}
