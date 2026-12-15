import Foundation
import Testing

@testable import DomCore

struct ReaderStatusTests {
    private func folder() throws -> (DomFolder, TempFolder) {
        let temp = try TempFolder()
        return (DomFolder(root: temp.url), temp)
    }

    private func beat(_ state: ReaderState?) -> ReaderHeartbeat {
        var heartbeat = ReaderHeartbeat(hostName: "Mac", heartbeat: Date(timeIntervalSince1970: 1_800_000_000), lastReadAt: nil)
        heartbeat.readerID = "A1"
        heartbeat.model = "llama"
        heartbeat.state = state
        return heartbeat
    }

    @Test(arguments: [
        ReaderState.idle, .reading(current: 2, total: 5), .cannotReachModel, .chooseModel, .modelNotInstalled,
        .onlineModel, .needsKey, .paused, .off, .cannotOpenFolder,
    ])
    func everyStateRoundTrips(state: ReaderState) throws {
        let (folder, temp) = try folder()
        _ = temp
        try beat(state).write(in: folder)
        #expect(ReaderHeartbeat.read(in: folder)?.state == state)
    }

    @Test func readingIsWrittenAsKindWithCounts() throws {
        let data = try JSONEncoder().encode(ReaderState.reading(current: 2, total: 5))
        let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(json["kind"] as? String == "reading")
        #expect(json["current"] as? Int == 2)
        #expect(json["total"] as? Int == 5)
    }

    @Test(arguments: [#"{"kind": "dreaming"}"#, #"{"kind": "reading"}"#, #""idle""#, "12"])
    func anUnknownOrBrokenStateReadsAsNilAndKeepsTheOtherFields(state: String) throws {
        let (folder, temp) = try folder()
        _ = temp
        let json = """
        {"hostName": "Mac", "heartbeat": "2027-01-15T08:00:00Z", "readerID": "A1", "model": "llama", "state": \(state)}
        """
        try FileManager.default.createDirectory(at: folder.dataFolder, withIntermediateDirectories: true)
        try Data(json.utf8).write(to: folder.readerStatusURL)
        let read = try #require(ReaderHeartbeat.read(in: folder))
        #expect(read.state == nil)
        #expect(read.readerID == "A1")
        #expect(read.model == "llama")
    }

    @Test func aFileWithoutAStateStillReads() throws {
        let (folder, temp) = try folder()
        _ = temp
        try beat(nil).write(in: folder)
        let read = try #require(ReaderHeartbeat.read(in: folder))
        #expect(read.state == nil)
        #expect(read.readerID == "A1")
    }
}
