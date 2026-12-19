import DomCore
import Foundation

/// Read-again requests whose file is missing or not downloaded: the request, since when this run saw it wait, and the
/// last pass that saw it. A wait ends after `patience`; a newer request, or a gap between passes longer than `gap`
/// (asleep, paused), starts it again.
struct ReadAgainWait: Sendable {
    /// How long a read again waits for its file to be found or downloaded before it fails with the reason.
    static let patience = ReadAgainStatus.patience
    /// Passes come at least every minute while a file waits; a longer gap means the Mac slept or sorting was paused.
    static let gap: TimeInterval = 5 * 60

    enum Step: Equatable {
        /// First seen waiting, or started again.
        case started
        case waiting
        case givesUp
    }

    private struct Wait: Sendable {
        let asked: Date
        let since: Date
        var seen: Date
    }

    private var waits: [DocumentID: Wait] = [:]

    /// Notes that the request made at `asked` still waits at `now`.
    mutating func note(_ id: DocumentID, asked: Date, now: Date) -> Step {
        guard let wait = waits[id], wait.asked == asked, now.timeIntervalSince(wait.seen) <= Self.gap else {
            waits[id] = Wait(asked: asked, since: now, seen: now)
            return .started
        }
        waits[id]?.seen = now
        return now.timeIntervalSince(wait.since) >= Self.patience ? .givesUp : .waiting
    }

    mutating func end(_ id: DocumentID) {
        waits[id] = nil
    }
}

/// The new answer applied to the current details of a letter read again; its "Not for you?" answer stays. A payment mark the owner switched, and the
/// to-do with it, stay as they are; so do a number the owner said none of and an answered number link whose card and
/// section still exist (with the suggestion and labels it gave, unless the new read gives the same link); a newer request stays for the next pass; the letter is read for cards again. A letter not read yet, or that needed
/// a look, and never renamed in Inbox finishes like a first read; any other such one counts as done.
struct ReadAgainUpdate {
    let result: ReadResult
    /// The owner's request this read answers; `nil` for Sort this folder.
    let asked: Date?
    let model: String
    let pageCount: Int?
    let usedOCR: Bool
    let now: Date
    /// Where it is read.
    var place: ReadPlace = .mac
    /// Every card, to tell whether an answered link still stands.
    var cards: [Card] = []

    /// The updated details, and whether they finish like a first read.
    func applied(to details: DocumentDetails) -> (details: DocumentDetails, firstRead: Bool) {
        var current = details
        let ownerMark = current.paymentByOwner == true ? (payment: current.payment, toDo: current.toDo) : nil
        current.apply(result)
        keepOwnerNumber(of: details, in: &current, result: result)
        // The owner switched the mark: it and the to-do stay as the owner left them.
        if let ownerMark {
            current.payment = ownerMark.payment
            current.toDo = ownerMark.toDo
        }
        current.pageCount = pageCount
        current.readAt = now
        current.rereadAt = now
        current.readWith = ReadWith(model: model, ocr: usedOCR, place: place)
        current.readAgainFailed = nil
        // A newer request made while this one was read stays, for the next pass.
        if let asked, current.readAgain == asked { current.readAgain = nil }
        // Read for cards again too: a filed letter at once (and on a later pass if that can't finish now), any
        // other once it is filed.
        current.cardsRead = nil
        if current.state == .filed, current.folder != DomFolder.inboxName, !current.isHeld {
            current.readCardsAgain = current.readCardsAgain ?? now
        }
        // Not read yet, or never renamed in Inbox: this is its first real read, so it finishes like one.
        let notRead = current.state == .reading || current.state == .needsLook
        if notRead, current.folder == DomFolder.inboxName, !current.done.renamed {
            current.state = .ready
            current.needsLookReason = nil
            return (current, true)
        }
        if notRead {
            current.state = .ready
            current.needsLookReason = nil
            current.done = Done(renamed: true, tagged: current.done.tagged, reminder: true, event: true)
        }
        return (current, false)
    }

    private func keepOwnerNumber(of old: DocumentDetails, in current: inout DocumentDetails, result: ReadResult) {
        guard let number = old.accountNumber else { return }
        if number.ignored == true, result.accountNumber == nil || result.accountNumber?.normalised == number.normalised {
            current.accountNumber = number
        } else if let card = number.card, let slot = number.slot, cards.first(where: { $0.id == card })?.slot(slot) != nil {
            current.accountNumber = number
            // The new read found the same link: its suggestion and labels are the fresh ones.
            guard result.accountNumber?.card != card || result.accountNumber?.slot != slot else { return }
            current.suggestedFolder = old.suggestedFolder
            current.suggestedByRule = old.suggestedByRule
            current.labels = old.labels
        }
    }
}
