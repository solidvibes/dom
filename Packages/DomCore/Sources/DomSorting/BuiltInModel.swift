import DomCore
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

    /// Gemma 4 12B, 4-bit. Loads text-only through `LLMModelFactory` (`gemma4_unified`); the vision weights are skipped.
    public static let gemma4 = BuiltInModel(
        id: "Gemma 4 12B (built in)",
        displayName: "Gemma 4",
        repo: "mlx-community/gemma-4-12B-it-4bit",
        revision: "73bcf09092aa277861d5a191b989b666f7f32e8f",
        files: [
            File(name: "chat_template.jinja", bytes: 17466, sha256: nil),
            File(name: "config.json", bytes: 5415, sha256: nil),
            File(name: "generation_config.json", bytes: 260, sha256: nil),
            File(name: "processor_config.json", bytes: 868, sha256: nil),
            File(name: "tokenizer_config.json", bytes: 2719, sha256: nil),
            File(
                name: "tokenizer.json", bytes: 32_169_626,
                sha256: "cc8d3a0ce36466ccc1278bf987df5f71db1719b9ca6b4118264f45cb627bfe0f"
            ),
            File(name: "model.safetensors.index.json", bytes: 135_329, sha256: nil),
            File(
                name: "model-00001-of-00002.safetensors", bytes: 5_351_756_584,
                sha256: "0d58feed0c98a69c07317b4481aeae5ab2785f12a496ea96ab24c4842808de78"
            ),
            File(
                name: "model-00002-of-00002.safetensors", bytes: 1_389_282_927,
                sha256: "5b00a1bcb596ce6e827b4cdea6ecf2a0f35bb01306eb87c1ea4b3bcde36c7755"
            ),
        ]
    )

    /// Macs with this much memory or less keep Qwen3 4B; Gemma 4 needs room beside the system and the apps.
    public static let smallMemory: UInt64 = 8 << 30

    /// Dom's own AI on a Mac with this much memory.
    public static func forThisMac(memory: UInt64) -> BuiltInModel {
        memory <= smallMemory ? .qwen3 : .gemma4
    }

    /// The built-in model that reads now: this Mac's own once its files are complete, else Qwen3 4B while it is
    /// still here from before; `nil` when neither is.
    public static func reading(own: BuiltInModel, ownComplete: Bool, qwen3Complete: Bool) -> BuiltInModel? {
        if ownComplete { return own }
        return qwen3Complete ? .qwen3 : nil
    }

    /// Qwen3 4B's files go only once this Mac's own model is a different one, is complete and gave one valid answer.
    public static func removesQwen3(own: BuiltInModel, ownComplete: Bool, ownAnswered: Bool) -> Bool {
        own != .qwen3 && ownComplete && ownAnswered
    }

    /// An answer counts as valid when it is a JSON object, as the reader's schema asks.
    public static func isValidAnswer(_ answer: String) -> Bool {
        guard case .object = try? JSONDecoder().decode(JSONValue.self, from: Data(answer.utf8)) else { return false }
        return true
    }

    public func url(of file: File) -> URL {
        URL(string: "https://\(Self.downloadHost)/\(repo)/resolve/\(revision)/\(file.name)")!
    }

    /// Only Hugging Face over HTTPS: the download host, or its CDN after a redirect.
    public static func isAllowedDownload(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https", let host = url.host(percentEncoded: false)?.lowercased() else { return false }
        return host == downloadHost || host == cdnDomain || host.hasSuffix(".\(cdnDomain)")
    }
}
