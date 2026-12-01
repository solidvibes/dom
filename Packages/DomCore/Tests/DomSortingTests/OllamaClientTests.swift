import DomCore
@testable import DomSorting
import Foundation
import Testing

struct OllamaClientTests {
    @Test func onlyLoopbackAddresses() throws {
        for address in ["http://127.0.0.1:11434", "http://localhost:11434", "http://[::1]:11434"] {
            #expect(OllamaClient.isLoopback(URL(string: address)!), "\(address)")
        }
        for address in ["http://192.168.1.20:11434", "https://ollama.example.com", "http://127.0.0.1.example.com", "file:///tmp"] {
            #expect(!OllamaClient.isLoopback(URL(string: address)!), "\(address)")
        }
        #expect(throws: OllamaError.notLoopback) { try OllamaClient(baseURL: URL(string: "http://10.0.0.5:11434")!) }
        #expect(OllamaClient().baseURL == URL(string: "http://127.0.0.1:11434"))
    }

    @Test func nothingListeningIsUnreachable() async throws {
        let client = try OllamaClient(baseURL: URL(string: "http://127.0.0.1:9")!)
        await #expect(throws: OllamaError.unreachable) { try await client.installedModels() }
    }

    @Test func aCloudModelIsRefusedBeforeAnyRequest() async throws {
        let client = try OllamaClient(baseURL: URL(string: "http://127.0.0.1:9")!)
        await #expect(throws: OllamaError.cloudModel) {
            try await client.chat(model: "kimi-k2:cloud", messages: [.user("Made-up letter")], format: .object([:]), think: nil, timeout: 1)
        }
    }

    @Test func pullLinesReportProgressSuccessAndErrors() throws {
        #expect(try OllamaClient.PullLine(Data(#"{"status":"pulling manifest"}"#.utf8)) == .progress(nil))
        #expect(try OllamaClient.PullLine(Data(#"{"status":"pulling ff82381e2bea","digest":"sha256:ff82","total":4000,"completed":1000}"#.utf8)) == .progress(0.25))
        #expect(try OllamaClient.PullLine(Data(#"{"status":"pulling ff82381e2bea","total":4000}"#.utf8)) == .progress(0))
        #expect(try OllamaClient.PullLine(Data(#"{"status":"success"}"#.utf8)) == .success)
        #expect(throws: OllamaError.pullFailed) { try OllamaClient.PullLine(Data(#"{"error":"pull model manifest: file does not exist"}"#.utf8)) }
    }

    @Test func aCloudModelIsNeverPulled() async throws {
        let client = try OllamaClient(baseURL: URL(string: "http://127.0.0.1:9")!)
        await #expect(throws: OllamaError.cloudModel) { try await client.pull("kimi-k2:cloud") { _ in } }
        await #expect(throws: OllamaError.unreachable) { try await client.pull("mistral") { _ in } }
    }

    @Test func aDownloadedModelIsFoundByItsInstalledName() {
        #expect(LocalModel.installedName(of: "mistral", in: ["llama3.2:3b", "mistral:latest"]) == "mistral:latest")
        #expect(LocalModel.installedName(of: "mistral", in: ["mistral", "mistral:latest"]) == "mistral")
        #expect(LocalModel.installedName(of: "mistral", in: ["mistral-nemo:latest"]) == nil)
    }
}
