@testable import DomCore
import Foundation
import Testing

struct FileRequestTests {
    let id = DocumentID(hex: String(repeating: "2e", count: 32))!
    let asked = Date(timeIntervalSince1970: 1_793_481_243.7)

    func store() throws -> (FileRequestStore, TempFolder) {
        let temp = try TempFolder()
        return (FileRequestStore(folder: DomFolder(root: temp.url)), temp)
    }

    @Test func noFileReadsAsNone() throws {
        let (store, _) = try store()
        #expect(store.read(id) == nil)
        #expect(try store.cancel(id) == false)
    }

    @Test func aNumberRequestRoundTrips() throws {
        let (store, _) = try store()
        let request = FileRequest(folder: "Apartment/Insurance", card: CardID(hex: "5f2c9e1a7b3d4e60"), slot: "homeContents", asked: asked)
        try store.write(request, for: id)
        #expect(store.read(id) == request)
        #expect(request.asked == Date(timeIntervalSince1970: 1_793_481_243))
        let json = try String(contentsOf: store.folder.fileRequestURL(for: id), encoding: .utf8)
        #expect(json.contains("\"folder\" : \"Apartment/Insurance\""))
        #expect(!json.contains("rule") && !json.contains("cancelled"))
        #expect(store.folder.fileRequestURL(for: id).path.hasSuffix(".dom/file-to/\(id.hex).json"))
    }

    @Test func aRuleRequestRoundTrips() throws {
        let (store, _) = try store()
        let request = FileRequest(folder: "Bank & Tax", rule: "rule-1", asked: asked)
        try store.write(request, for: id)
        #expect(store.read(id) == request)
    }

    @Test func cancelMarksItAndAnewRequestIsNotCancelled() throws {
        let (store, _) = try store()
        try store.write(FileRequest(folder: "Bank & Tax", rule: "rule-1", asked: asked), for: id)
        #expect(try store.cancel(id))
        #expect(store.read(id)?.cancelled == true)
        let again = FileRequest(folder: "Apartment", asked: asked.addingTimeInterval(60))
        try store.write(again, for: id)
        let read = try #require(store.read(id))
        #expect(read == again && !read.cancelled && read.rule == nil)
    }

    @Test func unknownKeysAreKept() throws {
        let (store, _) = try store()
        try FileManager.default.createDirectory(at: store.folder.fileRequestsFolder, withIntermediateDirectories: true)
        let json = #"{"asked":"2026-12-04T10:00:00Z","folder":"Apartment","shelf":"Drawer 2"}"#
        try Data(json.utf8).write(to: store.folder.fileRequestURL(for: id))
        #expect(store.read(id)?.folder == "Apartment")
        try store.cancel(id)
        try store.write(FileRequest(folder: "Car", asked: asked), for: id)
        let fields = try JSONDecoder().decode(DetailsStore.Fields.self, from: Data(contentsOf: store.folder.fileRequestURL(for: id)))
        #expect(fields["shelf"] == .string("Drawer 2"))
        #expect(fields["folder"] == .string("Car"))
    }

    @Test func theReaderFindsARequestOnItsWayFromICloudAsDownloading() throws {
        let (store, _) = try store()
        #expect(store.find(id) == .none)
        try FileManager.default.createDirectory(at: store.folder.fileRequestsFolder, withIntermediateDirectories: true)
        try Data().write(to: CloudPlaceholder.placeholderURL(for: store.folder.fileRequestURL(for: id)))
        #expect(store.find(id) == .downloading)
        let request = FileRequest(folder: "Car", asked: asked)
        try store.write(request, for: id)
        #expect(store.find(id) == .request(request))
    }

    @Test func aBrokenFileReadsAsNone() throws {
        let (store, _) = try store()
        try FileManager.default.createDirectory(at: store.folder.fileRequestsFolder, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: store.folder.fileRequestURL(for: id))
        #expect(store.read(id) == nil)
        try Data(#"{"folder":"Car"}"#.utf8).write(to: store.folder.fileRequestURL(for: id))
        #expect(store.read(id) == nil)
        #expect(store.find(id) == .none)
        #expect(try store.cancel(id) == false)
    }
}
