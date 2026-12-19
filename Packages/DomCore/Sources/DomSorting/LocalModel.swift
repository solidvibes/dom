import Foundation

/// Ollama can run a model on ollama.com, which would send a letter's text off this Mac. Dom uses only models that run here:
/// cloud models stay refused, as the reader and as `SorterSettings.localModel`. Online reading is only Mistral and Claude
/// (`OnlineReader.swift`), behind the gate.
public enum LocalModel {
    /// The model "Get model" asks Ollama to download: its name in Ollama, a name for people and its download size.
    public static let recommended = (name: "gemma4:12b", displayName: "Gemma 4 12B", bytes: Int64(7_714_091_504))

    /// The installed name Ollama gives a downloaded model: `mistral` is listed as `mistral:latest`.
    public static func installedName(of model: String, in installed: [String]) -> String? {
        installed.first { $0 == model } ?? installed.first { $0 == "\(model):latest" }
    }

    /// A cloud model by its name: `gpt-oss:120b-cloud`, `kimi-k2:cloud`.
    public static func isCloud(_ name: String) -> Bool {
        let name = name.lowercased()
        return name.hasSuffix(":cloud") || name.hasSuffix("-cloud")
    }

    /// The names in Ollama's `/api/tags` answer that run on this Mac: no cloud name, nothing Ollama reports as remote.
    public static func names(inTags data: Data) throws -> [String] {
        struct Tags: Decodable {
            struct Model: Decodable {
                let name: String
                let remoteHost: String?
                let remoteModel: String?

                enum CodingKeys: String, CodingKey {
                    case name
                    case remoteHost = "remote_host"
                    case remoteModel = "remote_model"
                }

                var isRemote: Bool { remoteHost?.isEmpty == false || remoteModel?.isEmpty == false }
            }

            let models: [Model]
        }
        return try JSONDecoder().decode(Tags.self, from: data).models
            .filter { !$0.isRemote && !isCloud($0.name) }
            .map(\.name)
    }
}
