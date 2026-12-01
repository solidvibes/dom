#if os(macOS)
@testable import DomCore
import Foundation
import Testing

struct LabelTagsTests {
    private func tags(_ url: URL) throws -> [String] {
        try SuggestionTag.tags(of: url)
    }

    private func setTags(_ tags: [String], _ url: URL) throws {
        try (url as NSURL).setResourceValue(tags, forKey: .tagNamesKey)
    }

    @Test func addsLabelsAndLeavesTheOwnersTags() throws {
        let f = try DomFixture()
        var details = try f.document("Inbox", DomFixture.billName)
        let url = f.url("Inbox", DomFixture.billName)
        try setTags(["Important", "Apartment"], url)
        details.labels = ["Lichtwerke", "Electricity"]

        let written = try LabelTags.mirror(details, at: url)
        #expect(written == ["Lichtwerke", "Electricity"])
        #expect(try tags(url) == ["Important", "Apartment", "Lichtwerke", "Electricity"])

        details.labelTags = written
        #expect(try LabelTags.mirror(details, at: url) == written)
        #expect(try tags(url) == ["Important", "Apartment", "Lichtwerke", "Electricity"])

        details.labels = ["Electricity"]
        details.labelTags = try LabelTags.mirror(details, at: url)
        #expect(details.labelTags == ["Electricity"])
        #expect(try tags(url) == ["Important", "Apartment", "Electricity"])
    }

    @Test func aTagTheOwnerAlreadyHadIsNeverClaimedOrRemoved() throws {
        let f = try DomFixture()
        var details = try f.document("Inbox", DomFixture.billName)
        let url = f.url("Inbox", DomFixture.billName)
        try setTags(["Payroll"], url)
        details.labels = ["Payroll"]

        details.labelTags = try LabelTags.mirror(details, at: url)
        #expect(details.labelTags == [])
        #expect(try tags(url) == ["Payroll"])

        details.labels = []
        details.labelTags = try LabelTags.mirror(details, at: url)
        #expect(details.labelTags == [])
        #expect(try tags(url) == ["Payroll"])
    }

    @Test func aTagTheOwnerHasInAnotherCaseIsNotAddedAgain() throws {
        let f = try DomFixture()
        var details = try f.document("Inbox", DomFixture.billName)
        let url = f.url("Inbox", DomFixture.billName)
        try setTags(["payroll"], url)
        details.labels = ["Payroll"]

        details.labelTags = try LabelTags.mirror(details, at: url)
        #expect(details.labelTags == [])
        #expect(try tags(url) == ["payroll"])
    }
}
#endif
