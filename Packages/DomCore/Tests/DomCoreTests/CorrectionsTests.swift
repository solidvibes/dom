@testable import DomCore
import Foundation
import Testing

struct CorrectionsTests {
    static let today = Day(year: 2026, month: 12, day: 19)!
    static let early = Date(timeIntervalSince1970: 1_793_000_000)
    static let late = Date(timeIntervalSince1970: 1_793_000_100)
    static let window = Appointment(start: TimeOfDay(hour: 8, minute: 0)!, end: TimeOfDay(hour: 12, minute: 0)!)!

    func fields(
        sender: String? = "Beispiel Verlag", amount: Amount? = Amount(minor: 4130, currency: "EUR"), dueDate: Day? = Day(year: 2026, month: 12, day: 18)!,
        objectBy: Day? = nil, appointment: Appointment? = nil, toDo: String? = "Pay Beispiel Verlag €41.30", payment: PaymentMark? = .toPay,
        paymentDetails: PaymentDetails? = nil
    ) -> CorrectableFields {
        CorrectableFields(
            sender: sender, amount: amount, dueDate: dueDate, objectBy: objectBy, appointment: appointment, toDo: toDo, payment: payment,
            paymentDetails: paymentDetails
        )
    }

    func corrections(_ list: (Corrections.Name, JSONValue, Date)...) -> Corrections {
        var corrections = Corrections()
        for (name, value, date) in list { corrections.set(name, to: value, at: date) }
        return corrections
    }

    @Test func noCorrectionsChangeNothing() {
        let before = fields()
        #expect(Corrections().applied(to: before, today: Self.today) == before)
    }

    @Test func aCorrectedAmountWritesThePayToDoAgain() {
        let c = corrections((.amount, Corrections.json(Amount(minor: 4915, currency: "EUR")), Self.early))
        let after = c.applied(to: fields(), today: Self.today)
        #expect(after.amount == Amount(minor: 4915, currency: "EUR"))
        #expect(after.toDo == "Pay Beispiel Verlag €49.15")
    }

    @Test func aCorrectedSenderLeavesAToDoThatIsNotAPaymentAlone() {
        let c = corrections((.sender, .string("Verlag"), Self.early))
        #expect(c.applied(to: fields(toDo: "Send the form"), today: Self.today).toDo == "Send the form")
        #expect(c.applied(to: fields(), today: Self.today).toDo == "Pay Verlag €41.30")
    }

    @Test func removedMeansNone() {
        let c = corrections((.amount, .null, Self.early), (.dueDate, .null, Self.early))
        let after = c.applied(to: fields(appointment: Self.window), today: Self.today)
        #expect(after.amount == nil)
        #expect(after.dueDate == nil)
        #expect(after.appointment == nil)
    }

    @Test func aCorrectedDayDropsTheAppointmentUnlessItWasCorrectedAfterIt() {
        let day = Corrections.json(Day(year: 2026, month: 12, day: 22)!)
        let window = Corrections.json(Self.window)
        let dueOnly = corrections((.dueDate, day, Self.early))
        #expect(dueOnly.applied(to: fields(appointment: Self.window), today: Self.today).appointment == nil)
        let appointmentAfter = corrections((.dueDate, day, Self.early), (.appointment, window, Self.late))
        #expect(appointmentAfter.applied(to: fields(), today: Self.today).appointment == Self.window)
        let appointmentBefore = corrections((.appointment, window, Self.early), (.dueDate, day, Self.late))
        #expect(appointmentBefore.applied(to: fields(), today: Self.today).appointment == nil)
    }

    @Test func aCorrectedObjectByMovesTheReminderItIsFor() {
        let old = Day(year: 2027, month: 1, day: 4)!
        let new = Day(year: 2027, month: 1, day: 10)!
        let decision = fields(dueDate: old, objectBy: old, toDo: LetterObjection.toDo, payment: nil)
        let c = corrections((.objectBy, Corrections.json(new), Self.early))
        let after = c.applied(to: decision, today: Self.today)
        #expect(after.objectBy == new)
        #expect(after.dueDate == new)
        #expect(after.toDo == LetterObjection.toDo)

        let removed = corrections((.objectBy, .null, Self.early)).applied(to: decision, today: Self.today)
        #expect(removed.objectBy == nil && removed.dueDate == nil && removed.toDo == nil)
    }

    @Test func aCorrectedObjectByLeavesABillsPayByAlone() {
        let new = Day(year: 2027, month: 1, day: 10)!
        let bill = fields(objectBy: Day(year: 2027, month: 1, day: 4)!)
        let after = corrections((.objectBy, Corrections.json(new), Self.early)).applied(to: bill, today: Self.today)
        #expect(after.objectBy == new)
        #expect(after.dueDate == Day(year: 2026, month: 12, day: 18)!)
        #expect(after.toDo == "Pay Beispiel Verlag €41.30")
    }

    @Test func aLetterWithNothingToPayAndNoDueDayIsRemindedOfACorrectedObjectBy() {
        let new = Day(year: 2027, month: 1, day: 10)!
        let letter = fields(dueDate: nil, toDo: nil, payment: nil)
        let c = corrections((.objectBy, Corrections.json(new), Self.early))
        let after = c.applied(to: letter, today: Self.today)
        #expect(after.dueDate == new)
        #expect(after.toDo == LetterObjection.toDo)
        #expect(c.applied(to: letter, today: Day(year: 2027, month: 2, day: 1)!).dueDate == nil)
    }

    @Test func aCorrectedPayByDayIsNeverReplacedByTheObjectByRule() {
        let c = corrections((.dueDate, .null, Self.early), (.objectBy, Corrections.json(Day(year: 2027, month: 1, day: 10)!), Self.late))
        #expect(c.applied(to: fields(payment: nil), today: Self.today).dueDate == nil)
    }

    @Test func paymentDetailsTakeTheCorrectedValues() {
        let read = PaymentDetails(iban: "DE89370400440532013000", bic: "COBADEFFXXX", recipient: "Example", reference: "123456", readingsDiffer: true)
        let c = corrections((.iban, .string("DE02120300000000202051"), Self.early), (.reference, .null, Self.early), (.recipient, .string("Beispiel Verlag GmbH"), Self.early))
        let details = c.applied(to: fields(paymentDetails: read), today: Self.today).paymentDetails
        #expect(details?.iban == "DE02120300000000202051")
        #expect(details?.bic == nil)
        #expect(details?.readingsDiffer == nil)
        #expect(details?.reference == nil)
        #expect(details?.recipient == "Beispiel Verlag GmbH")
    }

    @Test func aCorrectionFillsPaymentDetailsThereWereNoneOf() {
        let c = corrections((.iban, .string("DE02120300000000202051"), Self.early))
        #expect(c.applied(to: fields(), today: Self.today).paymentDetails?.iban == "DE02120300000000202051")
    }

    @Test func layingOverTheDetailsTwiceChangesNothingMore() throws {
        let f = try DomFixture()
        var details = try f.document("Inbox", "Scan 1.pdf")
        details.dueDate = Day(year: 2027, month: 1, day: 4)!
        details.objectBy = Day(year: 2027, month: 1, day: 4)!
        details.toDo = LetterObjection.toDo
        let c = corrections((.objectBy, Corrections.json(Day(year: 2027, month: 1, day: 10)!), Self.early))
        let once = c.applied(to: details, today: Self.today)
        #expect(c.applied(to: once, today: Self.today) == once)
    }
}
