@testable import DomCore
import Testing

struct TopicMatchTests {
    @Test func pluralsAndCaseAreTheSame() {
        #expect(TopicMatch.same("Invoice", "Invoices"))
        #expect(TopicMatch.same("tax", "Taxes"))
        #expect(TopicMatch.same("Receipt", "Receipts"))
        #expect(TopicMatch.same("Müller", "MULLER"))
    }

    @Test func andAndAmpersandAreIgnored() {
        #expect(TopicMatch.same("Repairs and Service", "Repairs & Service"))
        #expect(TopicMatch.same("Repairs und Service", "Repairs & Service"))
    }

    @Test func oneNameInsideTheOtherIsTheSame() {
        #expect(TopicMatch.same("Invoice", "Invoices & Receipts"))
        #expect(TopicMatch.same("Receipts", "Invoices & Receipts"))
        #expect(TopicMatch.same("Legal", "Registry & Legal"))
        #expect(TopicMatch.same("Tax Office", "Tax"))
    }

    @Test func otherNamesAreNot() {
        #expect(!TopicMatch.same("Garden", "Gardening"))
        #expect(!TopicMatch.same("Car Tax", "Tax & Fees"))
        #expect(!TopicMatch.same("Contracts", "Contacts"))
        #expect(!TopicMatch.same("", "Tax"))
        #expect(!TopicMatch.same("&", "Tax"))
    }
}
