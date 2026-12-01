import Foundation

/// The model Dom runs itself on the Mac, so nobody has to install Ollama. Its files come from one fixed revision of one
/// Hugging Face repo; only those files come down, and no letter or text is ever sent.
public struct BuiltInModel: Equatable, Sendable {
    public struct File: Equatable, Sendable {
        public let name: String
        public let bytes: Int64
        /// SHA-256 of the big files, checked after the download.
        public let sha256: String?
    }

    /// The name reading uses for this model; never an Ollama name (Ollama names have no spaces).
    public let id: String
    public let displayName: String
    public let repo: String
    public let revision: String
    public let files: [File]

    public var bytes: Int64 { files.reduce(0) { $0 + $1.bytes } }

    public static let downloadHost = "huggingface.co"
    /// Hugging Face sends the big files from its own CDN under `hf.co`.
    static let cdnDomain = "hf.co"

    public static let qwen3 = BuiltInModel(
        id: "Qwen3 4B (built in)",
        displayName: "Qwen3 4B",
        repo: "mlx-community/Qwen3-4B-Instruct-2507-4bit",
        revision: "50d427756c6b1b2fe0c0a10f67fbda1fc8e82c1b",
        files: [
            File(name: "config.json", bytes: 938, sha256: nil),
            File(name: "generation_config.json", bytes: 238, sha256: nil),
            File(name: "added_tokens.json", bytes: 707, sha256: nil),
            File(name: "special_tokens_map.json", bytes: 613, sha256: nil),
            File(name: "tokenizer_config.json", bytes: 5440, sha256: nil),
            File(name: "chat_template.jinja", bytes: 4040, sha256: nil),
            File(name: "vocab.json", bytes: 2_776_833, sha256: nil),
            File(name: "merges.txt", bytes: 1_671_853, sha256: nil),
            File(
                name: "tokenizer.json", bytes: 11_422_654,
                sha256: "aeb13307a71acd8fe81861d94ad54ab689df773318809eed3cbe794b4492dae4"
            ),
            File(name: "model.safetensors.index.json", bytes: 63964, sha256: nil),
            File(
                name: "model.safetensors", bytes: 2_263_022_417,
                sha256: "2a73c6c248601ab904e035548abd8e6abb65ea27dcb5f342fb0a8910eb44173f"
            ),
        ]
    )

    public func url(of file: File) -> URL {
        URL(string: "https://\(Self.downloadHost)/\(repo)/resolve/\(revision)/\(file.name)")!
    }

    /// Only Hugging Face over HTTPS: the download host, or its CDN after a redirect.
    public static func isAllowedDownload(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https", let host = url.host(percentEncoded: false)?.lowercased() else { return false }
        return host == downloadHost || host == cdnDomain || host.hasSuffix(".\(cdnDomain)")
    }
}
