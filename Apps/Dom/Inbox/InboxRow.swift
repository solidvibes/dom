import DomCore
import SwiftUI

/// One letter in Inbox as a card: its first page, the sender, type and date, then Dom's suggestion and the to-do,
/// the reason it needs a look, or that it is still being read.
struct InboxRow: View {
    @Environment(AppModel.self) private var model
    let item: LibraryItem
    let reader: ReaderStatus
    /// Dom Sorter's suggested folder as spelled on disk, and whether filing would make it.
    var suggestion: (path: FolderPath, isNew: Bool)?
    /// Dom Sorter couldn't read this letter's details and leaves it alone.
    var detailsUnreadable = false
    /// Dom Sorter waits for iCloud to bring a newer version of this letter's details.
    var waitsForICloud = false
    /// Before the Mac reads it: where it goes judging by its text (a known number, or one of the owner's rules), and
    /// whether the owner already asked for it to be filed there (`AppModel.firstSort(for:)`).
    var firstSort: (path: FolderPath, isNew: Bool, byRule: Bool, requested: Bool)?
    /// Before the Mac reads it: what its saved texts say about paying or objecting (`AppModel.findings(for:)`).
    var findings: TextFindings?
    @State private var showsPayment = false

    var body: some View {
        switch item.status {
        case .ready:
            LetterCard(title: Self.sender(of: item), line: Self.line(of: item), thumbnail: Thumbnail(id: item.details?.id)) {
                if let suggestion {
                    let byRule = model.suggestingRule(for: item) != nil
                    Chip.folder(suggestion.path.display, isNew: suggestion.isNew, byRule: byRule)
                        .accessibilityLabel(Self.suggestionLabel(suggestion, kind: model.placement.newKind(of: suggestion.path), byRule: byRule))
                }
                if item.details?.accountNumber?.isOpen == true {
                    Chip(text: "New number")
                }
                if let details = item.details, details.isHeld {
                    // Not the owner's until answered: no payment or to-do chips.
                    if let line = AddresseeCard.forLine(details) {
                        Text(line)
                            .font(.subheadline)
                            .foregroundStyle(DomTheme.muted)
                    }
                } else {
                    if let payment = item.details?.payment {
                        Chip.payment(payment)
                            .accessibilityLabel(Self.paymentLabel(payment))
                    }
                    toDoChip
                }
            }
        case .needsLook:
            LetterCard(
                title: item.fileName, line: Self.subtitle(of: item), thumbnail: Thumbnail(id: item.details?.id),
                status: .needsLook(Self.reason(item.details?.needsLookReason))
            )
        case .beingRead where detailsUnreadable:
            LetterCard(title: item.fileName, thumbnail: Thumbnail(), status: .needsLook("Dom couldn't read this letter's details"))
        case .beingRead, .filed, .ownFile:
            if firstSort != nil || Self.payChip(findings) != nil || findings?.objectBy != nil {
                LetterCard(title: item.fileName, thumbnail: Thumbnail(id: item.details?.id), status: .beingRead(beingReadWords)) {
                    if let sort = firstSort {
                        let suggestion = (path: sort.path, isNew: sort.isNew)
                        Chip.folder(sort.path.display, isNew: sort.isNew, byRule: sort.byRule)
                            .accessibilityLabel(Self.suggestionLabel(suggestion, kind: model.placement.newKind(of: sort.path), byRule: sort.byRule))
                    }
                    if let pay = Self.payChip(findings) {
                        Chip(text: pay.text)
                            .accessibilityLabel(pay.spoken)
                    } else if let objectBy = findings?.objectBy {
                        Chip.toDo("Object by \(DomFormat.day(objectBy))")
                            .accessibilityLabel("Object by \(Self.spokenDay(objectBy)) if needed.")
                    }
                } footer: {
                    beingReadFooter
                }
            } else {
                LetterCard(title: item.fileName, thumbnail: Thumbnail(id: item.details?.id), status: .beingRead(beingReadWords))
            }
        }
    }

    /// iPhone only: File, or once tapped, that the Mac files it after naming it (none for a folder filing would make);
    /// and Payment details when the letter prints an IBAN and a total or pay-by day.
    @ViewBuilder
    private var beingReadFooter: some View {
        #if os(iOS)
        let payment = Self.paymentToShow(findings)
        if let sort = firstSort, sort.requested {
            Text("Filing in \(sort.path.display) once your Mac names it")
                .font(.subheadline)
                .foregroundStyle(DomTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        let fileable = firstSort.flatMap { sort in
            !sort.requested && !sort.isNew ? model.firstSorts[item.id].map { (path: sort.path, found: $0) } : nil
        }
        if fileable != nil || payment != nil {
            FlowLayout {
                if let fileable {
                    Button("File in \(fileable.path.name)") { Task { await model.filing.fileWhenNamed(item, fileable.found) } }
                        .buttonStyle(SecondaryButtonStyle(onCard: true))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityHint("Your Mac files it there once it has named it.")
                }
                if let payment {
                    Button("Payment details") { showsPayment = true }
                        .buttonStyle(SecondaryButtonStyle(onCard: true))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("payment-details")
                        .sheet(isPresented: $showsPayment) { PaymentSheet(payment: payment, amount: findings?.total) }
                }
            }
        }
        #endif
    }

    /// "€84.20 · pay by 17 Dec", "€84.20" or "Pay by 17 Dec", with its spoken words; none for a direct debit.
    static func payChip(_ findings: TextFindings?) -> (text: String, spoken: String)? {
        guard let findings, findings.payment?.directDebit != true else { return nil }
        switch (findings.total, findings.payBy) {
        case let (total?, payBy?):
            return ("\(DomFormat.amount(total)) · pay by \(DomFormat.day(payBy))",
                    "Amount due \(DomFormat.amount(total)), pay by \(spokenDay(payBy)).")
        case let (total?, nil):
            return (DomFormat.amount(total), "Amount due \(DomFormat.amount(total)).")
        case let (nil, payBy?):
            return ("Pay by \(DomFormat.day(payBy))", "Pay by \(spokenDay(payBy)).")
        case (nil, nil):
            return nil
        }
    }

    /// The payment details to show before the Mac reads the letter: an IBAN with a total or pay-by day, no direct debit.
    static func paymentToShow(_ findings: TextFindings?) -> PaymentDetails? {
        guard let findings, findings.total != nil || findings.payBy != nil,
              let payment = findings.payment, payment.iban != nil, payment.directDebit != true else { return nil }
        return payment
    }

    /// "17 December"
    static func spokenDay(_ day: Day) -> String {
        let date = Calendar.current.date(from: DateComponents(year: day.year, month: day.month, day: day.day)) ?? .now
        return date.formatted(.dateTime.day().month(.wide))
    }

    private var beingReadWords: String {
        #if os(iOS)
        if model.isReadingHere(item) { return "Reading on this iPhone…" }
        if model.leftForMac.contains(item.id) { return "Waiting for your Mac" }
        #endif
        return waitsForICloud ? "Waiting for iCloud to finish syncing this letter"
            : reader.isOn ? "Reading on the Mac…" : "Waiting for the Mac"
    }

    @ViewBuilder
    private var toDoChip: some View {
        let text = Self.toDo(of: item.details)
        if item.details?.toDo != nil {
            Chip.toDo(text)
        } else if item.details?.dueDate != nil {
            Chip.due(text)
        } else {
            Text(text)
                .font(.subheadline)
                .foregroundStyle(DomTheme.muted)
        }
    }

    /// The sender, else the file name.
    static func sender(of item: LibraryItem) -> String {
        item.details?.sender ?? item.fileName
    }

    /// "Electricity bill · 28 Oct"
    static func line(of item: LibraryItem) -> String? {
        guard let details = item.details else { return nil }
        let date = DomFormat.day(details.documentDate ?? Day(date: details.addedAt))
        return [details.type, date].compactMap { $0 }.joined(separator: " · ")
    }

    static func title(of item: LibraryItem) -> String {
        guard let details = item.details, let sender = details.sender else { return item.fileName }
        return [sender, details.type].compactMap { $0 }.joined(separator: " · ")
    }

    static func subtitle(of item: LibraryItem) -> String? {
        guard let details = item.details else { return nil }
        let date = DomFormat.day(details.documentDate ?? Day(date: details.addedAt))
        return ([date] + [details.pageCount.map(DomFormat.pages)].compactMap { $0 }).joined(separator: " · ")
    }

    /// "Suggested folder: Car, Parking. New topic.", "Suggested folder: Car, Insurance. From your rule."
    static func suggestionLabel(_ suggestion: (path: FolderPath, isNew: Bool), kind: NewFolderKind, byRule: Bool) -> String {
        let folder = "Suggested folder: \(suggestion.path.components.joined(separator: ", "))."
        return [folder, suggestion.isNew ? "New \(kind.noun)." : nil, byRule ? "From your rule." : nil].compactMap { $0 }.joined(separator: " ")
    }

    /// "Payment: to pay."
    static func paymentLabel(_ mark: PaymentMark) -> String {
        "Payment: \(DomFormat.payment(mark).lowercased())."
    }

    static func toDo(of details: DocumentDetails?) -> String {
        let due = details?.dueDate.map { DomFormat.day($0) }
        switch (details?.toDo, due) {
        case let (toDo?, due?): return "\(toDo) by \(due)"
        case let (toDo?, nil): return toDo
        case let (nil, due?): return "Due \(due)"
        case (nil, nil): return "Nothing to do"
        }
    }

    static func reason(_ reason: NeedsLookReason?) -> String {
        switch reason {
        case .unsupported: "Dom reads PDFs and photos only"
        case .unreadable, .locked, .modelAnswer, .modelTimeout, nil: "Dom couldn't read this one"
        }
    }
}
