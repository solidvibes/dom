import DomCore
import Foundation

/// A letter a door files as-is: named by the door and never read by the model. Dom still keeps what it finds without
/// the AI: the first date printed (else the scan day), a labelled total, a pay-by date or a time to object, the
/// payment details, and a card door's number link.
enum AsIsReading {
    /// `path` is the certain walk before the model, with `asIs` set; `number` the known number the letter labels.
    static func result(
        _ asIs: SortingRule.Actions.AsIs, path: DoorWalk.Path, text: String, second: SecondReading?,
        number: (shown: String, slot: NumberSlot)?, doors: Doors, labels inUse: [String], today: Day, fileCreated: Date?, addedAt: Date
    ) -> ReadResult {
        let printed = LetterDates.day(in: text).flatMap { $0 >= ModelAnswer.earliestDay && $0 <= today.adding(years: 5) ? $0 : nil }
        let scanDay = TextFindings.scanDay(fileCreated: fileCreated, letterDate: printed, addedAt: addedAt)
        let letterDate = OldPaper.letterDate(model: nil, text: text, second: second, fallback: Day(date: fileCreated ?? addedAt))
        let isOld = OldPaper.isOld(letterDate, today: today)
        var findings = TextFindings.find(text: text, second: second, scanDay: scanDay, today: today)
        if isOld { findings.objectBy = nil }
        let reached = (path.folder ?? path.doors.last?.folder).map { $0.matched(in: doors.folders).path }
        var result = ReadResult(
            sender: asIs.sender, senderFull: nil, type: asIs.type, subject: nil, documentDate: printed ?? scanDay, amount: findings.total,
            dueDate: findings.payBy ?? findings.objectBy, toDo: nil, suggestedFolder: reached,
            labels: LabelRules.cleaned([KnownCompanies.match(sender: asIs.sender, full: nil)?.short ?? asIs.sender], folders: doors.folders, inUse: inUse),
            payment: nil, paymentDetails: LetterPayment.find(in: text, second: second, sender: asIs.sender)
        )
        if findings.total != nil || findings.payBy != nil {
            result.payment = .toPay
            result.toDo = PaymentMark.toDo(sender: asIs.sender, amount: findings.total)
        } else if findings.objectBy != nil {
            result.toDo = LetterObjection.toDo
        }
        if let reached { result = ModelAnswer.refiled(result, to: reached, employerArea: doors.topics.employerArea) }
        if isOld { ModelAnswer.forgetStale(&result, today: today) }
        if let door = path.cardDoor, case .card(let id, let slot) = door.source, let number, number.slot.card == id, number.slot.slot == slot,
           let card = doors.cards.first(where: { $0.id == id }) {
            result.accountNumber = AccountNumber(shown: number.shown, field: number.slot.field, card: id, slot: slot)
            result.labels = NumberPlacement.labels(card: card, slot: slot, company: NumberPlacement.company(sender: asIs.sender, full: nil), folders: doors.folders)
        }
        result.readByRule = path.doors.last?.id
        result.suggestedByRule = RuleUpkeep.mark(of: path)
        return RuleUpkeep.labelled(RuleUpkeep.acted(result, by: path), by: path)
    }
}
