import DomCore
import Foundation
import Observation
import UniformTypeIdentifiers

/// PDFs are copied as they are; one photo is copied as it is, several become one PDF (one letter).
/// Anything else, or over 100 MB, is left out. Writes only into Inbox and never replaces.
@MainActor
@Observable
final class ShareModel {
    enum State: Equatable {
        case saving
        case saved(skipped: Int)
        case nothingToSave
        case noFolder
        case failed
    }

    private(set) var state: State = .saving

    func save(_ providers: [NSItemProvider]) async {
        guard case .folder(let root) = FolderAccess.resolve() else {
            state = .noFolder
            return
        }
        defer { root.stopAccessingSecurityScopedResource() }
        let folder = DomFolder(root: root)
        let temp = FileManager.default.temporaryDirectory.appending(path: "DomShare-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: temp) }

        var pdfs: [URL] = []
        var images: [URL] = []
        var skipped = 0
        for provider in providers {
            guard let type = Self.acceptedType(of: provider),
                  let (file, kind) = try? await Self.loadFile(provider, type: type, into: temp)
            else {
                skipped += 1
                continue
            }
            switch kind {
            case .pdf: pdfs.append(file)
            case .image: images.append(file)
            }
        }
        guard !pdfs.isEmpty || !images.isEmpty else {
            state = .nothingToSave
            return
        }

        let saved = await Task.detached { [pdfs, images] in
            do {
                for pdf in pdfs {
                    try InboxWriter.copy(pdf, named: pdf.lastPathComponent, into: folder)
                }
                if images.count == 1, let image = images.first {
                    try InboxWriter.copy(image, named: image.lastPathComponent, into: folder)
                } else if images.count > 1 {
                    try InboxWriter.write(named: InboxWriter.photosName(at: .now), into: folder) {
                        try ImageToPDF.makePDF(from: images, to: $0)
                    }
                }
                return true
            } catch {
                return false
            }
        }.value
        state = saved ? .saved(skipped: skipped) : .failed
    }

    private static func acceptedType(of provider: NSItemProvider) -> UTType? {
        if provider.hasItemConformingToTypeIdentifier(UTType.pdf.identifier) { return .pdf }
        if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) { return .image }
        return nil
    }

    /// The shared file is only lent for the callback: it is checked there, then copied into `folder`.
    private static func loadFile(_ provider: NSItemProvider, type: UTType, into folder: URL) async throws -> (URL, InboxWriter.Kind) {
        try await withCheckedThrowingContinuation { continuation in
            _ = provider.loadFileRepresentation(for: type, openInPlace: false) { url, _, error in
                guard let url else {
                    continuation.resume(throwing: error ?? CocoaError(.fileReadUnknown))
                    return
                }
                continuation.resume(with: Result {
                    let kind = try InboxWriter.kind(of: url)
                    let own = folder.appending(path: UUID().uuidString, directoryHint: .isDirectory)
                    try FileManager.default.createDirectory(at: own, withIntermediateDirectories: true)
                    let copy = own.appending(path: url.lastPathComponent, directoryHint: .notDirectory)
                    try FileManager.default.copyItem(at: url, to: copy)
                    return (copy, kind)
                })
            }
        }
    }
}
