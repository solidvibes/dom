import Foundation

/// One letter "Sort this folder" would rename, move or both, from its details after it was read again.
public struct SortProposal: Identifiable, Equatable, Sendable {
    public let id: DocumentID
    public let fromFolder: String
    public let fromName: String
    public let toFolder: String
    public let toName: String
    /// A folder of the new place isn't made yet; Apply makes it below its top folder.
    public let isNewFolder: Bool

    public var moves: Bool { fromFolder.caseInsensitiveCompare(toFolder) != .orderedSame }
}

/// The list after a sort run: what would change, and what stays.
public struct SortList: Equatable, Sendable {
    public var proposals: [SortProposal] = []
    /// Letters read again (or lately) whose name and place already fit.
    public var fitting = 0
    /// Files in the folder that Dom didn't bring in.
    public var ownFiles = 0
    /// Letters not read again this time: they get no proposal and stay as they are.
    public var notRead = 0
    /// Letters whose new name an earlier one in the list already takes in the same place: they stay as they are.
    public var sameName = 0

    /// "18 letters already fit. 3 of your own files stay as they are. 4 letters weren't read again and stay as they are.
    /// 1 letter stays as it is because another gets the same name in the same place."
    public var footer: String {
        var lines: [String] = []
        if fitting > 0 { lines.append(fitting == 1 ? "1 letter already fits." : "\(fitting) letters already fit.") }
        if ownFiles > 0 {
            lines.append(ownFiles == 1 ? "1 of your own files stays as it is." : "\(ownFiles) of your own files stay as they are.")
        }
        if notRead > 0 {
            lines.append(
                notRead == 1 ? "1 letter wasn't read again and stays as it is." : "\(notRead) letters weren't read again and stay as they are."
            )
        }
        if sameName > 0 {
            lines.append(
                sameName == 1
                    ? "1 letter stays as it is because another gets the same name in the same place."
                    : "\(sameName) letters stay as they are because others get the same names in the same place."
            )
        }
        return lines.joined(separator: " ")
    }
}

/// What Apply did.
public struct SortApplied: Equatable, Sendable {
    public var filings: [Filing] = []
    /// Letters whose new name is already taken in the new place: they stayed.
    public var taken: [SortProposal] = []
    /// Letters that changed since the list, or whose move failed: they stayed.
    public var others = 0

    public var stayed: Int { taken.count + others }

    /// "Sorted 6 letters", or "Sorted 5 of 6. 1 stayed in Car › Kestrel because a file with the same name is already in
    /// Car › Insurance."
    public var message: String {
        let moved = filings.count
        guard stayed > 0 else { return moved == 1 ? "Sorted 1 letter" : "Sorted \(moved) letters" }
        let start = moved == 0 ? "" : "Sorted \(moved) of \(moved + stayed). "
        let who = moved == 0 ? (stayed == 1 ? "1 letter" : "\(stayed) letters") : "\(stayed)"
        if stayed == 1, let one = taken.first {
            return start + "\(who) stayed in \(FolderPath.display(of: one.fromFolder)) because a file with the same name is already in \(FolderPath.display(of: one.toFolder))."
        }
        if taken.count == stayed {
            return start + "\(who) stayed where they are because files with the same names are already there."
        }
        return start + (stayed == 1 ? "\(who) stayed where it is." : "\(who) stayed where they are.")
    }
}

/// "Sort this folder": which letters are read again, and the list of new names and places from their details. Pure;
/// Apply goes through `Filer.apply(_:items:)`.
public enum FolderSort {
    /// A letter read again this lately isn't read again.
    public static let freshFor: TimeInterval = 24 * 60 * 60
    /// A Mac reader seen this lately reads them through Read again when this device can't.
    public static let macSeenWithin: TimeInterval = 30 * 60

    /// Dom's filed letters among `items` (the folder and its subfolders).
    public static func letters(_ items: [LibraryItem]) -> [DocumentDetails] {
        items.compactMap(\.details).filter { $0.state == .filed && $0.folder != DomFolder.inboxName }
    }

    /// Files Dom didn't bring in.
    public static func ownFiles(_ items: [LibraryItem]) -> Int {
        items.filter { $0.details == nil }.count
    }

    /// The letters to read again: not read again in the last 24 hours, and no Read again waiting.
    public static func toRead(_ letters: [DocumentDetails], now: Date) -> [DocumentID] {
        letters
            .filter { details in
                details.readAgain == nil && !(details.rereadAt.map { now.timeIntervalSince($0) < freshFor } ?? false)
            }
            .map(\.id)
    }

    /// How many letters go to the online AI and how many stay on the owner's devices, by the gate (each letter's folder
    /// and saved text), with no model.
    public static func split(
        _ letters: [DocumentDetails], text: (DocumentID) -> String?, excluded: [String], mePapers: Bool
    ) -> (online: Int, local: Int) {
        var online = 0
        for details in letters {
            let verdict = OnlineGate.check(
                knownFolder: FolderPath(path: details.folder), certainFolder: nil, text: text(details.id) ?? "",
                excluded: excluded, mePapers: mePapers
            )
            if verdict == .allowed { online += 1 }
        }
        return (online, letters.count - online)
    }

    /// Another device's Mac reader wrote its heartbeat within 30 minutes and isn't paused or off.
    public static func macReads(_ heartbeat: ReaderHeartbeat?, except me: String?, now: Date) -> Bool {
        guard let heartbeat, let reader = heartbeat.readerID, reader != me,
              now.timeIntervalSince(heartbeat.heartbeat) <= macSeenWithin
        else { return false }
        return heartbeat.state != .paused && heartbeat.state != .off
    }

    /// The new name (`FileNamer`, as Edit names it) and place (the suggested folder, when its top folder exists) of a
    /// filed letter; `nil` when both already fit. A name with " (2)" from an earlier clash fits while the place stays.
    public static func proposal(for details: DocumentDetails, folderPaths: [String]) -> SortProposal? {
        guard details.state == .filed, let from = FolderPath(path: details.folder) else { return nil }
        let name = DetailsEditor.previewName(DetailsEdit(details), addedAt: details.addedAt)
        var to = from
        if let suggested = details.suggestedFolder.flatMap(FolderPath.init(path:)) {
            let matched = suggested.matched(in: folderPaths)
            if matched.path.caseInsensitiveCompare(from.path) != .orderedSame, folderPaths.contains(matched.top) {
                to = matched
            }
        }
        let moves = to.path.caseInsensitiveCompare(from.path) != .orderedSame
        guard moves || !fits(details.fileName, name: name) else { return nil }
        return SortProposal(
            id: details.id, fromFolder: details.folder, fromName: details.fileName, toFolder: to.path, toName: name,
            isNewFolder: !folderPaths.contains(to.path)
        )
    }

    /// The list for these items after a run; letters in `notRead` get no proposal. A later letter given the same new name
    /// in the same place as an earlier one stays, so Apply never meets its own clash.
    public static func list(_ items: [LibraryItem], folderPaths: [String], notRead: Set<DocumentID>) -> SortList {
        var list = SortList(ownFiles: ownFiles(items))
        for details in letters(items) {
            if notRead.contains(details.id) {
                list.notRead += 1
            } else if let proposal = proposal(for: details, folderPaths: folderPaths) {
                list.proposals.append(proposal)
            } else {
                list.fitting += 1
            }
        }
        list.proposals.sort { ($0.fromFolder, $0.fromName) < ($1.fromFolder, $1.fromName) }
        var places = Set<String>()
        list.proposals.removeAll { proposal in
            let place = (proposal.toFolder + "/" + proposal.toName).lowercased()
            guard places.insert(place).inserted else {
                list.sameName += 1
                return true
            }
            return false
        }
        return list
    }

    /// At Apply: the letter is still filed where the list saw it, under the same name, and its details still give the
    /// same new name and place.
    public static func stillHolds(_ proposal: SortProposal, details: DocumentDetails?, folderPaths: [String]) -> Bool {
        guard let details, details.state == .filed, details.folder == proposal.fromFolder, details.fileName == proposal.fromName,
              let now = Self.proposal(for: details, folderPaths: folderPaths)
        else { return false }
        return now.toName == proposal.toName && now.toFolder.caseInsensitiveCompare(proposal.toFolder) == .orderedSame
    }

    /// The name, or the name with " (2)", " (3)"… that a clash gave it.
    static func fits(_ fileName: String, name: String) -> Bool {
        guard fileName != name else { return true }
        let base = String(name.dropLast(FileNamer.suffix.count))
        guard fileName.hasPrefix(base + " ("), fileName.hasSuffix(")" + FileNamer.suffix) else { return false }
        let number = fileName.dropFirst(base.count + 2).dropLast(FileNamer.suffix.count + 1)
        return !number.isEmpty && number.allSatisfy(\.isNumber)
    }
}

/// When a sort run ends: 2 minutes without a letter done, or 15 minutes in all.
public enum SortLimits {
    public static let withoutProgress: TimeInterval = 2 * 60
    public static let inAll: TimeInterval = 15 * 60

    public static func isOver(started: Date, lastProgress: Date, now: Date) -> Bool {
        now.timeIntervalSince(lastProgress) >= withoutProgress || now.timeIntervalSince(started) >= inAll
    }
}

extension Filer {
    /// Applies the ticked proposals on the owner's tap: each letter checked again (still there, not changed since the
    /// list), then renamed and moved; a taken name stays where it is. Never replaces or deletes. `undo` puts them back.
    public func apply(_ proposals: [SortProposal], items: [LibraryItem]) -> SortApplied {
        let store = DetailsStore(folder: folder)
        var result = SortApplied()
        for proposal in proposals {
            let folderPaths = (try? folder.folderPaths()) ?? []
            let details = (try? store.read(proposal.id)) ?? nil
            guard let item = items.first(where: { $0.details?.id == proposal.id }),
                  item.folder == proposal.fromFolder, item.fileName == proposal.fromName,
                  FolderSort.stillHolds(proposal, details: details.map(corrected), folderPaths: folderPaths),
                  let to = FolderPath(path: proposal.toFolder)
            else {
                result.others += 1
                continue
            }
            let current = LibraryItem(url: item.url, folder: item.folder, fileName: item.fileName, isPlaceholder: item.isPlaceholder, details: details)
            do {
                result.filings.append(try renameAndMove(current, to: to, name: proposal.toName))
            } catch FilerError.nameTaken {
                result.taken.append(proposal)
            } catch {
                result.others += 1
            }
        }
        return result
    }

    /// The owner's corrections laid over, as the list saw the letter (`Library` lays them over too).
    private func corrected(_ details: DocumentDetails) -> DocumentDetails {
        guard case .corrections(let corrections) = CorrectionStore(folder: folder).find(details.id) else { return details }
        return corrections.applied(to: details, today: Day(date: .now))
    }
}
