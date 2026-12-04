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
                if let payment = item.details?.payment {
                    Chip.payment(payment)
                        .accessibilityLabel(Self.paymentLabel(payment))
                }
                toDoChip
            }
        case .needsLook:
            LetterCard(
                title: item.fileName, line: Self.subtitle(of: item), thumbnail: Thumbnail(id: item.details?.id),
                status: .needsLook(Self.reason(item.details?.needsLookReason))
            )
        case .beingRead where detailsUnreadable:
            LetterCard(title: item.fileName, thumbnail: Thumbnail(), status: .needsLook("Dom couldn't read this letter's details"))
        case .beingRead, .filed, .ownFile:
            if let sort = firstSort {
                let suggestion = (path: sort.path, isNew: sort.isNew)
                LetterCard(title: item.fileName, thumbnail: Thumbnail(id: item.details?.id), status: .beingRead(beingReadWords)) {
                    Chip.folder(sort.path.display, isNew: sort.isNew, byRule: sort.byRule)
                        .accessibilityLabel(Self.suggestionLabel(suggestion, kind: model.placement.newKind(of: sort.path), byRule: sort.byRule))
                } footer: {
                    fileWhenNamed(sort)
                }
            } else {
                LetterCard(title: item.fileName, thumbnail: Thumbnail(id: item.details?.id), status: .beingRead(beingReadWords))
            }
        }
    }

    /// iPhone only: File, or once tapped, that the Mac files it after naming it. None for a folder filing would make.
    @ViewBuilder
    private func fileWhenNamed(_ sort: (path: FolderPath, isNew: Bool, byRule: Bool, requested: Bool)) -> some View {
        #if os(iOS)
        if sort.requested {
            Text("Filing in \(sort.path.display) once your Mac names it")
                .font(.subheadline)
                .foregroundStyle(DomTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
        } else if !sort.isNew, let found = model.firstSorts[item.id] {
            Button("File in \(sort.path.name)") { Task { await model.filing.fileWhenNamed(item, found) } }
                .buttonStyle(SecondaryButtonStyle(onCard: true))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityHint("Your Mac files it there once it has named it.")
        }
        #endif
    }

    private var beingReadWords: String {
        waitsForICloud ? "Waiting for iCloud to finish syncing this letter"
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
