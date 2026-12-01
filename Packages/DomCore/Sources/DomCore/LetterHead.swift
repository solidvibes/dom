import Foundation

/// The start of a new letter's first page, where the sender and the addressee are: read on the iPhone so the owner's
/// rules can suggest a folder before the Mac reads the letter. Kept in memory only; nothing is written.
public enum LetterHead {
    public static let length = 1500

    /// `nil` for a file that isn't a PDF or can't be read.
    public static func read(_ url: URL) async -> String? {
        guard url.pathExtension.lowercased() == "pdf",
              let data = try? Coordinated.read(url),
              let text = try? await TextReader().read(pdfData: data, pages: 1)
        else { return nil }
        return head(of: text.text)
    }

    public static func head(of text: String) -> String {
        String(text.prefix(length))
    }
}
