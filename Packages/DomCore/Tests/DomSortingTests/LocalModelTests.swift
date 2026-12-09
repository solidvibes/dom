@testable import DomSorting
import Foundation
import Testing

struct LocalModelTests {
    @Test func gemmaIsTheSuggestedModel() {
        #expect(LocalModel.recommended.name == "gemma4:12b")
        #expect(LocalModel.recommended.displayName == "Gemma 4 12B")
        #expect(!LocalModel.isCloud(LocalModel.recommended.name))
        #expect(LocalModel.installedName(of: "gemma4:12b", in: ["gemma4:12b"]) == "gemma4:12b")
    }

    @Test func cloudNamesAreCloud() {
        for name in ["gpt-oss:120b-cloud", "kimi-k2:cloud", "Qwen3-Coder:480B-CLOUD", "deepseek-v3.1:671b-cloud"] {
            #expect(LocalModel.isCloud(name), "\(name)")
        }
        for name in ["mistral", "mistral:latest", "llama3.2:3b", "cloudy:7b", "cloud-model:latest"] {
            #expect(!LocalModel.isCloud(name), "\(name)")
        }
    }

    @Test func theListLeavesOutCloudAndRemoteModels() throws {
        let tags = """
        {"models": [
          {"name": "mistral:latest", "model": "mistral:latest", "size": 4113301824},
          {"name": "gpt-oss:120b-cloud", "model": "gpt-oss:120b-cloud", "remote_model": "gpt-oss:120b", "remote_host": "https://ollama.com:443"},
          {"name": "kimi-k2:cloud", "model": "kimi-k2:cloud"},
          {"name": "renamed:latest", "model": "renamed:latest", "remote_host": "https://ollama.com:443"},
          {"name": "llama3.2:3b", "model": "llama3.2:3b", "remote_host": ""}
        ]}
        """
        #expect(try LocalModel.names(inTags: Data(tags.utf8)) == ["mistral:latest", "llama3.2:3b"])
    }

    @Test func aChosenCloudModelIsRefusedWithNothingSent() async throws {
        let h = try Harness()
        try h.inboxFile("Scan.pdf", "Made-up electricity bill")
        h.model.installed = ["mistral:latest", "gpt-oss:120b-cloud"]
        h.settings.model = "gpt-oss:120b-cloud"
        let sorter = h.sorter()

        await sorter.sortInbox()
        #expect(await sorter.status.activity == .cloudModel("gpt-oss:120b-cloud"))
        #expect(h.model.calls.isEmpty)
        #expect(try h.inboxNames() == ["Scan.pdf"])
        #expect(try h.details().isEmpty)
    }
}
