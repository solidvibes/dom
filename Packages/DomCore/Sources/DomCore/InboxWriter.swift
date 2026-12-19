import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum InboxWriterError: Error, Equatable {
    case notPDFOrImage
    case tooLarge
}

/// New files into Inbox: scans and shared PDFs or photos. Coordinated and never replacing: a taken name gets " (2)".
public enum InboxWriter {
    public static let maxFileSize = 100_000_000

    public enum Kind: Equatable, Sendable {
        case pdf, image
    }

    /// Checked at the door for anything shared: PDFs and photos only, at most 100 MB.
    public static func kind(of file: URL) throws -> Kind {
        let values = try file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard values.isRegularFile == true, let size = values.fileSize else { throw InboxWriterError.notPDFOrImage }
        guard size <= maxFileSize else { throw InboxWriterError.tooLarge }
        guard let type = UTType(filenameExtension: file.pathExtension) else { throw InboxWriterError.notPDFOrImage }
        if type.conforms(to: .pdf), hasPDFHeader(file) { return .pdf }
        if type.conforms(to: .image), isReadableImage(file) { return .image }
        throw InboxWriterError.notPDFOrImage
    }

    /// Dropped files as they are; a dropped folder becomes the files inside it and its subfolders. Hidden files and packages are skipped.
    public static func files(in dropped: [URL]) -> [URL] {
        dropped.flatMap { url -> [URL] in
            guard (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true else { return [url] }
            guard let walker = FileManager.default.enumerator(
                at: url, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles, .skipsPackageDescendants]
            ) else { return [] }
            return walker.compactMap { $0 as? URL }
                .filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true }
                .sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
        }
    }

    /// What a hand-off may keep for later: PDFs and photos up to 100 MB, also from inside folders. `skipped` counts the rest.
    public static func acceptable(in dropped: [URL]) -> (files: [URL], skipped: Int) {
        var files: [URL] = []
        var skipped = 0
        for item in dropped {
            let accessing = item.startAccessingSecurityScopedResource()
            defer { if accessing { item.stopAccessingSecurityScopedResource() } }
            for file in Self.files(in: [item]) {
                if (try? kind(of: file)) != nil { files.append(file) } else { skipped += 1 }
            }
        }
        return (files, skipped)
    }

    /// Copies dropped or picked PDFs and photos into Inbox, also from inside folders; the originals stay where they are.
    /// Files already in the Dom folder are left alone and not counted, so filed letters aren't read twice.
    /// `skipped` counts files that aren't a PDF or photo up to 100 MB, or that couldn't be copied.
    /// `beforeCopy` sees each accepted file before its copy lands in Inbox (to claim the letter first).
    public static func addDropped(
        _ dropped: [URL], into folder: DomFolder, beforeCopy: (URL, Kind) -> Void = { _, _ in }
    ) -> (added: Int, skipped: Int) {
        let domPath = folder.root.resolvingSymlinksInPath().path(percentEncoded: false)
        let domPrefix = domPath.hasSuffix("/") ? domPath : domPath + "/"
        var added = 0
        var skipped = 0
        for item in dropped {
            let accessing = item.startAccessingSecurityScopedResource()
            defer { if accessing { item.stopAccessingSecurityScopedResource() } }
            for file in files(in: [item]) where !file.resolvingSymlinksInPath().path(percentEncoded: false).hasPrefix(domPrefix) {
                do {
                    beforeCopy(file, try kind(of: file))
                    try copy(file, named: file.lastPathComponent, into: folder)
                    added += 1
                } catch {
                    skipped += 1
                }
            }
        }
        return (added, skipped)
    }

    /// Copies `file` into Inbox under `name`. Returns where it landed.
    @discardableResult
    public static func copy(_ file: URL, named name: String, into folder: DomFolder) throws -> URL {
        let target = FileMover.uniqueURL(for: folder.inbox.appending(path: safeName(name), directoryHint: .notDirectory), movingFrom: file)
        try Coordinated.copy(file, to: target)
        return target
    }

    /// `make` writes the file at a temporary URL; `beforeMove` sees it there (to claim the letter before it lands), then
    /// it is moved into Inbox under `name`. Returns where it landed.
    @discardableResult
    public static func write(
        named name: String, into folder: DomFolder, _ make: (URL) throws -> Void, beforeMove: (URL) -> Void = { _ in }
    ) throws -> URL {
        let temp = FileManager.default.temporaryDirectory.appending(path: "Dom-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }
        let name = safeName(name)
        let file = temp.appending(path: name, directoryHint: .notDirectory)
        try make(file)
        beforeMove(file)
        return try FileMover.move(file, to: folder.inbox.appending(path: name, directoryHint: .notDirectory))
    }

    /// "Scan 2026-10-31 at 21.14.08.pdf"
    public static func scanName(at date: Date) -> String {
        "Scan \(timestamp(date)).pdf"
    }

    /// "Photos 2026-10-31 at 21.14.08.pdf": several photos shared together, one letter.
    public static func photosName(at date: Date) -> String {
        "Photos \(timestamp(date)).pdf"
    }

    /// A shared file's own name, made safe: no folders, never hidden, no control or direction characters, short enough for " (2)".
    static func safeName(_ name: String) -> String {
        var scalars = String.UnicodeScalarView()
        for scalar in name.unicodeScalars {
            switch scalar {
            case "/", ":": scalars.append("-")
            case _ where [.control, .format].contains(scalar.properties.generalCategory): continue
            default: scalars.append(scalar)
            }
        }
        let visible = String(scalars).drop { $0 == "." || $0.isWhitespace }
        return visible.isEmpty ? "Shared file" : shortened(String(visible))
    }

    private static let maxNameBytes = 200

    private static func shortened(_ name: String) -> String {
        guard name.utf8.count > maxNameBytes else { return name }
        let ext = (name as NSString).pathExtension
        let tail = ext.isEmpty || ext.utf8.count > 16 ? "" : ".\(ext)"
        var base = name.dropLast(tail.count)
        while base.utf8.count + tail.utf8.count > maxNameBytes {
            base = base.dropLast()
        }
        return base + tail
    }

    private static func timestamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        return formatter.string(from: date)
    }

    private static func hasPDFHeader(_ file: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return false }
        defer { try? handle.close() }
        return (try? handle.read(upToCount: 5)) == Data("%PDF-".utf8)
    }

    /// Reads only the header, not the pixels.
    private static func isReadableImage(_ file: URL) -> Bool {
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil) else { return false }
        return CGImageSourceGetType(source) != nil
    }
}
