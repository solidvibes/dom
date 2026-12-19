import Foundation

public struct BuiltInFolder: Sendable, Equatable {
    public let name: String
    public let hint: String
}

public struct DomFolder: Sendable, Equatable {
    public static let inboxName = "Inbox"
    public static let builtInFolders: [BuiltInFolder] = [
        BuiltInFolder(name: "Car", hint: "the car: insurance, tax, repairs, fines, leasing"),
        BuiltInFolder(name: "Apartment", hint: "the home: rent, electricity, gas, internet, building management, broadcasting fee"),
        BuiltInFolder(name: "Health", hint: "doctors, health insurance, prescriptions, lab results"),
        BuiltInFolder(name: "Bank & Tax", hint: "banks, pensions, other insurance, tax office, tax returns"),
        BuiltInFolder(name: "Work", hint: "employer, payslips, contracts, work certificates"),
        BuiltInFolder(name: "Other", hint: "anything that fits nowhere else"),
    ]

    public let root: URL

    public init(root: URL) {
        self.root = root
    }

    public static var defaultRoot: URL {
        URL.documentsDirectory.appending(path: "Dom", directoryHint: .isDirectory)
    }

    public var inbox: URL { root.appending(path: Self.inboxName, directoryHint: .isDirectory) }
    public var dataFolder: URL { root.appending(path: ".dom", directoryHint: .isDirectory) }
    public var textFolder: URL { dataFolder.appending(path: "text", directoryHint: .isDirectory) }
    public var originalsFolder: URL { dataFolder.appending(path: "originals", directoryHint: .isDirectory) }
    /// `.dom/thumbs/`: Dom Sorter's pictures of each letter's first page. Derived; deleting it only brings placeholders back.
    public var thumbnailsFolder: URL { dataFolder.appending(path: "thumbs", directoryHint: .isDirectory) }

    /// `.dom/sorter.json`: the reader's heartbeat.
    public var readerStatusURL: URL { dataFolder.appending(path: "sorter.json", directoryHint: .notDirectory) }

    /// `.dom/upcoming.json`: which calendars and lists Upcoming shows.
    public var upcomingChoicesURL: URL { dataFolder.appending(path: "upcoming.json", directoryHint: .notDirectory) }

    /// `.dom/topics.json`: the topic list per area. Grow-only; written through `TopicStore`.
    public var topicsURL: URL { dataFolder.appending(path: "topics.json", directoryHint: .notDirectory) }

    /// `.dom/rules.json`: the owner's sorting rules, in order. Written through `RuleStore`.
    public var rulesURL: URL { dataFolder.appending(path: "rules.json", directoryHint: .notDirectory) }

    /// The rule ideas the owner declined (`RuleIdeaChoices`).
    public var ruleIdeasURL: URL { dataFolder.appending(path: "rule-ideas.json", directoryHint: .notDirectory) }

    /// `.dom/tidy.json`: Dom Sorter's topic guesses for letters in old folders. Derived; only Dom Sorter writes it.
    public var tidyURL: URL { dataFolder.appending(path: "tidy.json", directoryHint: .notDirectory) }

    /// `.dom/cards/`: each card's companion (sources, history, reminders).
    public var cardsFolder: URL { dataFolder.appending(path: "cards", directoryHint: .isDirectory) }

    public func cardSourcesURL(for id: CardID) -> URL {
        cardsFolder.appending(path: "\(id.hex).json", directoryHint: .notDirectory)
    }

    /// `.dom/file-to/`: the owner's filing requests, one per letter. Written only by the apps.
    public var fileRequestsFolder: URL { dataFolder.appending(path: "file-to", directoryHint: .isDirectory) }

    public func fileRequestURL(for id: DocumentID) -> URL {
        fileRequestsFolder.appending(path: "\(id.hex).json", directoryHint: .notDirectory)
    }

    /// `.dom/corrections/`: what the owner corrected on each letter. Written only by the apps, through `CorrectionStore`.
    public var correctionsFolder: URL { dataFolder.appending(path: "corrections", directoryHint: .isDirectory) }

    public func correctionsURL(for id: DocumentID) -> URL {
        correctionsFolder.appending(path: "\(id.hex).json", directoryHint: .notDirectory)
    }

    /// `.dom/reading.json`: the household's choice of AI. Written through `ReadingChoiceStore`.
    public var readingChoiceURL: URL { dataFolder.appending(path: "reading.json", directoryHint: .notDirectory) }

    /// `.dom/claims/`: which device reads each new letter, one file per letter. Created once, never deleted.
    public var claimsFolder: URL { dataFolder.appending(path: "claims", directoryHint: .isDirectory) }

    public func claimURL(for id: DocumentID) -> URL {
        claimsFolder.appending(path: "\(id.hex).json", directoryHint: .notDirectory)
    }

    public func detailsURL(for id: DocumentID) -> URL {
        dataFolder.appending(path: "\(id.hex).json", directoryHint: .notDirectory)
    }

    public func textURL(for id: DocumentID) -> URL {
        textFolder.appending(path: "\(id.hex).txt", directoryHint: .notDirectory)
    }

    public func secondTextURL(for id: DocumentID) -> URL {
        textFolder.appending(path: "\(id.hex).second.json", directoryHint: .notDirectory)
    }

    public func originalURL(for id: DocumentID, pathExtension: String) -> URL {
        originalsFolder.appending(path: "\(id.hex).\(pathExtension.lowercased())", directoryHint: .notDirectory)
    }

    public func thumbnailURL(for id: DocumentID) -> URL {
        thumbnailsFolder.appending(path: "\(id.hex).jpg", directoryHint: .notDirectory)
    }

    /// Writes `.dom/thumbs/<id>.jpg` whole or not at all, replacing only an earlier thumbnail of the same letter.
    public func writeThumbnail(_ data: Data, for id: DocumentID) throws {
        try FileManager.default.createDirectory(at: thumbnailsFolder, withIntermediateDirectories: true)
        try Coordinated.replace(thumbnailURL(for: id), with: data)
    }

    /// Removes `.dom/thumbs/<id>.jpg`, if it is there. Never touches anything else.
    public func removeThumbnail(for id: DocumentID) throws {
        let url = thumbnailURL(for: id)
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return }
        try Coordinated.delete(url)
    }

    /// The IDs of the thumbnails in `.dom/thumbs/`, read from their names; anything else there is ignored.
    public func thumbnailIDs() throws -> [DocumentID] {
        guard FileManager.default.fileExists(atPath: thumbnailsFolder.path(percentEncoded: false)) else { return [] }
        return try FileManager.default
            .contentsOfDirectory(at: thumbnailsFolder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
            .filter { $0.pathExtension == "jpg" }
            .compactMap { DocumentID(hex: $0.deletingPathExtension().lastPathComponent) }
    }

    public enum PickError: Error, Equatable {
        /// The pick is the other app's folder: Dom Test's folder for Dom, or a real Dom folder for Dom Test.
        case otherAppsFolder
    }

    /// The Dom folder for a folder the owner picked. A folder called `name` is used as it is, as is one holding an
    /// Inbox when `inboxMeansOurs`; any other folder gets a folder called `name` inside it, made when it isn't there.
    /// Only ever creates that one folder. The other app's folder (called `otherName`, or holding an Inbox when
    /// `inboxMeansOurs` is false) is refused, so the test app never touches the real one.
    public static func root(forPick pick: URL, name: String, otherName: String, inboxMeansOurs: Bool) throws -> URL {
        let fileManager = FileManager.default
        if pick.lastPathComponent == name { return pick }
        let hasInbox = fileManager.fileExists(atPath: pick.appending(path: inboxName, directoryHint: .isDirectory).path(percentEncoded: false))
        if pick.lastPathComponent == otherName || (hasInbox && !inboxMeansOurs) { throw PickError.otherAppsFolder }
        if hasInbox { return pick }
        let child = pick.appending(path: name, directoryHint: .isDirectory)
        if !fileManager.fileExists(atPath: child.path(percentEncoded: false)) {
            try fileManager.createDirectory(at: child, withIntermediateDirectories: false)
        }
        return child
    }

    /// The first run creates every built-in folder; later runs only bring back Inbox and `.dom`,
    /// so a folder the owner renamed or removed stays that way.
    public func setUp() throws {
        let fileManager = FileManager.default
        let firstRun = try visibleSubfolders().isEmpty
        var folders = [inbox, dataFolder]
        if firstRun {
            folders += Self.builtInFolders.map { root.appending(path: $0.name, directoryHint: .isDirectory) }
        }
        for folder in folders where !fileManager.fileExists(atPath: folder.path(percentEncoded: false)) {
            try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        }
    }

    /// Folders a document can be filed into, read from disk: every visible subfolder except Inbox.
    public func folderNames() throws -> [String] {
        try visibleSubfolders()
            .filter { $0 != Self.inboxName }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// Every folder a document can be filed into, down to 3 levels (`Work`, `Work/Norvik GmbH`), as a tree:
    /// each folder followed by its subfolders. Skips Inbox, hidden folders and packages.
    public func folderPaths() throws -> [String] {
        try folderPaths(in: root, prefix: [])
            .sorted { lhs, rhs in
                for (l, r) in zip(lhs, rhs) where l != r { return l.localizedStandardCompare(r) == .orderedAscending }
                return lhs.count < rhs.count
            }
            .map { $0.joined(separator: FolderPath.separator) }
    }

    private func folderPaths(in url: URL, prefix: [String]) throws -> [[String]] {
        guard prefix.count < FolderPath.maxDepth, FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return [] }
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isPackageKey]
        return try FileManager.default
            .contentsOfDirectory(at: url, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles])
            .filter { child in
                let values = try? child.resourceValues(forKeys: keys)
                return values?.isDirectory == true && values?.isPackage != true
                    && !(prefix.isEmpty && child.lastPathComponent == Self.inboxName)
            }
            .flatMap { child in
                let path = prefix + [child.lastPathComponent]
                return [path] + (try folderPaths(in: child, prefix: path))
            }
    }

    private func visibleSubfolders() throws -> [String] {
        guard FileManager.default.fileExists(atPath: root.path(percentEncoded: false)) else { return [] }
        return try FileManager.default
            .contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
            .map(\.lastPathComponent)
    }
}
