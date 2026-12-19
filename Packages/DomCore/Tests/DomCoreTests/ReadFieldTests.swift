@testable import DomCore
import Foundation
import Testing

struct ReadFieldTests {
    func letter(_ f: DomFixture, payment: PaymentMark? = nil) throws -> DocumentDetails {
        var details = try f.document("Inbox", DomFixture.billName)
        details.payment = payment
        return details
    }

    @Test func aLetterWithNothingToPayAsksForNoPaymentFields() throws {
        let f = try DomFixture()
        let shown = ReadField.shown(for: try letter(f), corrections: Corrections(), readOnline: false)
        #expect(shown == [.sender, .amount, .payBy])
    }

    @Test func aBillShowsHowToPayEvenWhenNothingWasFound() throws {
        let f = try DomFixture()
        let shown = ReadField.shown(for: try letter(f, payment: .toPay), corrections: Corrections(), readOnline: false)
        #expect(shown == [.sender, .amount, .payBy, .payTo, .iban, .reference])
    }

    @Test func objectByShowsForAnOnlineReadOrAValue() throws {
        let f = try DomFixture()
        #expect(ReadField.shown(for: try letter(f), corrections: Corrections(), readOnline: true).contains(.objectBy))
        #expect(!ReadField.shown(for: try letter(f), corrections: Corrections(), readOnline: false).contains(.objectBy))
        var found = try letter(f)
        found.objectBy = Day(year: 2027, month: 1, day: 4)
        #expect(ReadField.shown(for: found, corrections: Corrections(), readOnline: false).contains(.objectBy))
    }

    @Test func aCorrectedFieldAlwaysShowsAndAnAppointmentNeedsADay() throws {
        let f = try DomFixture()
        var details = try letter(f)
        var corrections = Corrections()
        corrections.set(.iban, to: .null, at: .now)
        #expect(ReadField.shown(for: details, corrections: corrections, readOnline: false).contains(.iban))
        #expect(!ReadField.shown(for: details, corrections: Corrections(), readOnline: false).contains(.appointment))
        details.dueDate = Day(year: 2026, month: 12, day: 18)
        #expect(ReadField.shown(for: details, corrections: Corrections(), readOnline: false).contains(.appointment))
    }
}
