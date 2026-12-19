import DomCore

extension Corrections {
    /// The owner's corrections laid over a read, by the same rules as over the details (`applied(to:today:)`). The
    /// sender stays the model's when the owner removed it: a letter always has one.
    public func applied(to result: ReadResult, today: Day) -> ReadResult {
        guard !isEmpty else { return result }
        let fields = applied(
            to: CorrectableFields(
                sender: result.sender, amount: result.amount, dueDate: result.dueDate, objectBy: result.objectBy,
                appointment: result.appointment, toDo: result.toDo, payment: result.payment, paymentDetails: result.paymentDetails
            ),
            today: today
        )
        var result = result
        result.sender = fields.sender ?? result.sender
        result.amount = fields.amount
        result.dueDate = fields.dueDate
        result.objectBy = fields.objectBy
        result.appointment = fields.appointment
        result.toDo = fields.toDo
        result.paymentDetails = fields.paymentDetails
        return result
    }
}
