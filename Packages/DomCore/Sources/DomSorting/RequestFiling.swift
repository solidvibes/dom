import DomCore
import Foundation

/// The owner's filing request (`.dom/file-to/<id>.json`, a tap on File on the iPhone) carried out for a ready letter
/// in Inbox after its one rename: everything checked again, the details set to the tapped folder, then filed through
/// `Filer`, never replacing. `fileRequestDone` is written whether it filed or not, so a request is carried out at most
/// once; one that can't be leaves the letter Ready to file with the tapped folder as its suggestion.
struct RequestFiling {
    enum Outcome: String, Sendable {
        case filed, cancelled, notReady, badFolder, newFolder, cardGone, moveFailed
    }

    enum Ended {
        /// No request, or this one was carried out already.
        case nothing
        /// Only iCloud's placeholder of the request is here; it waits for a later pass.
        case downloading
        /// The details as written and where the letter is now; `notReady` wrote nothing.
        case done(Outcome, details: DocumentDetails, url: URL)
    }

    let folder: DomFolder
    let store: DetailsStore
    let cards: CardStore

    /// `url` is where the letter is in Inbox now; `letters` are every letter's details.
    func carryOut(_ id: DocumentID, at url: URL, letters: [DocumentDetails]) throws -> Ended {
        let request: FileRequest
        switch FileRequestStore(folder: folder).find(id) {
        case .none: return .nothing
        case .downloading: return .downloading
        case .request(let found): request = found
        }
        guard let before = try store.read(id), before.fileRequestDone != request.asked else { return .nothing }
        guard before.state == .ready, before.folder == DomFolder.inboxName, before.fileName == url.lastPathComponent,
              FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
        else { return .done(.notReady, details: before, url: url) }

        var details = before
        details.fileRequestDone = request.asked
        guard !request.cancelled else { return try written(.cancelled, details, before: before, at: url) }
        guard let tapped = FolderPath(path: request.folder) else { return try written(.badFolder, details, before: before, at: url) }

        let folders = try folder.folderPaths()
        let topics = TopicStore(folder: folder).read()
        let placement = FolderPlacement(folderPaths: folders, topics: topics)
        let path = tapped.matched(in: folders)
        let allCards = cards.cards()
        let link = request.card.flatMap { id in allCards.first { $0.id == id } }.flatMap { card in
            request.slot.flatMap { card.slot($0) != nil ? (card: card, slot: $0) : nil }
        }
        details.suggestedFolder = path.path
        details.suggestedByRule = request.rule.flatMap { id in RuleStore(folder: folder).read().rules.contains { $0.id == id } ? id : nil }
        guard request.card == nil || link != nil else { return try written(.cardGone, details, before: before, at: url) }
        NumberReader.filedOnRequest(
            &details, link: link, into: path, numbers: CardNumbers(cards: allCards, letters: letters), cards: allCards,
            text: try? String(contentsOf: folder.textURL(for: id), encoding: .utf8), placement: placement
        )

        guard folders.contains(path.top) else { return try written(.badFolder, details, before: before, at: url) }
        guard folders.contains(path.path) || topics.isOnList(path, folders: folders) else {
            return try written(.newFolder, details, before: before, at: url)
        }

        try store.write(details)
        let item = LibraryItem(url: url, folder: DomFolder.inboxName, fileName: url.lastPathComponent, isPlaceholder: false, details: details)
        let filing: Filing
        do {
            filing = try Filer(folder: folder).file(item, in: path)
        } catch {
            return try written(.moveFailed, details, before: before, at: url)
        }
        var filed = try store.read(id) ?? details
        #if os(macOS)
        if before.done.tagged, let old = before.suggestedFolder { try? SuggestionTag.remove(old, from: filing.to) }
        if let tags = try? LabelTags.mirror(filed, at: filing.to) { filed.labelTags = tags.isEmpty ? nil : tags }
        #endif
        filed.done.tagged = true
        try store.write(filed)
        return .done(.filed, details: filed, url: filing.to)
    }

    /// Writes the details of a letter that stays in Inbox; a letter tagged already gets its tags in line, one not yet
    /// tagged is tagged after this by the sorter.
    private func written(_ outcome: Outcome, _ details: DocumentDetails, before: DocumentDetails, at url: URL) throws -> Ended {
        var details = details
        #if os(macOS)
        if details.done.tagged {
            if before.suggestedFolder != details.suggestedFolder {
                if let old = before.suggestedFolder { try? SuggestionTag.remove(old, from: url) }
                if let new = details.suggestedFolder { try? SuggestionTag.add(new, to: url) }
            }
            if let tags = try? LabelTags.mirror(details, at: url) { details.labelTags = tags.isEmpty ? nil : tags }
        }
        #endif
        try store.write(details)
        return .done(outcome, details: details, url: url)
    }
}
