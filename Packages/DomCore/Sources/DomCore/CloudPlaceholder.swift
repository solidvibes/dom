import Foundation

/// iCloud's placeholder for a file not yet downloaded: `.Scan.pdf.icloud` stands for `Scan.pdf`.
public enum CloudPlaceholder {
    public static func isPlaceholder(_ url: URL) -> Bool {
        let name = url.lastPathComponent
        return name.hasPrefix(".") && name.hasSuffix(".icloud") && name.count >= ".x.icloud".count
    }

    public static func placeholderURL(for url: URL) -> URL {
        url.deletingLastPathComponent().appending(path: ".\(url.lastPathComponent).icloud", directoryHint: .notDirectory)
    }

    public static func realURL(for url: URL) -> URL {
        let name = url.lastPathComponent.dropFirst().dropLast(".icloud".count)
        return url.deletingLastPathComponent().appending(path: String(name), directoryHint: .notDirectory)
    }
}
