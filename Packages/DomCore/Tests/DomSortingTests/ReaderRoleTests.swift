import DomCore
@testable import DomSorting
import Foundation
import Testing

struct ReaderRoleTests {
    static let kitchen = ReaderIdentity(id: "A1", name: "MacBook Air")
    /// Another install on a Mac with the same name.
    static let study = ReaderIdentity(id: "B2", name: "MacBook Air")

    private func heartbeat(at date: Date, reader: ReaderIdentity? = nil) -> ReaderHeartbeat {
        var heartbeat = ReaderHeartbeat(hostName: "Old Mac", heartbeat: date, lastReadAt: nil)
        heartbeat.readerID = reader?.id
        heartbeat.readerName = reader?.name
        return heartbeat
    }

    private func verdict(_ heartbeat: ReaderHeartbeat?, me: ReaderIdentity = kitchen, running: Bool = false) -> ReaderVerdict {
        ReaderRole.verdict(heartbeat, me: me, oldSorterRunning: running, now: Harness.today)
    }

    @Test func nobodyNamedMayTakeTheRole() {
        #expect(verdict(nil) == .noneNamed)
    }

    @Test func twoMacsWithTheSameNameAreToldApartByID() {
        let named = heartbeat(at: Harness.today, reader: Self.study)
        #expect(verdict(named, me: Self.study) == .thisMac)
        #expect(verdict(named, me: Self.kitchen) == .otherMac(name: "MacBook Air"))
    }

    @Test func anOtherMacStaysTheReaderHoweverOldItsHeartbeat() {
        let weekOld = heartbeat(at: Harness.today.addingTimeInterval(-7 * 24 * 3600), reader: Self.study)
        #expect(verdict(weekOld) == .otherMac(name: "MacBook Air"))
    }

    @Test func anOldSorterHeartbeatCountsWhileFresh() {
        #expect(verdict(heartbeat(at: Harness.today.addingTimeInterval(-29 * 60))) == .oldSorter)
        #expect(verdict(heartbeat(at: Harness.today.addingTimeInterval(-30 * 60))) == .oldSorter)
        #expect(verdict(heartbeat(at: Harness.today.addingTimeInterval(-31 * 60))) == .noneNamed)
    }

    @Test func aRunningOldSorterAlwaysCounts() {
        #expect(verdict(nil, running: true) == .oldSorter)
        #expect(verdict(heartbeat(at: Harness.today, reader: Self.kitchen), running: true) == .oldSorter)
    }

    @Test func theOldSorterIsFoundByItsSuffixWhateverThePrefix() {
        #expect(ReaderRole.isOldSorter(bundleID: "app.dom.sorter", test: false))
        #expect(ReaderRole.isOldSorter(bundleID: "com.example.dom.sorter", test: false))
        #expect(!ReaderRole.isOldSorter(bundleID: "app.dom.sorter.test", test: false))
        #expect(ReaderRole.isOldSorter(bundleID: "com.example.dom.sorter.test", test: true))
        #expect(!ReaderRole.isOldSorter(bundleID: "app.dom.sorter", test: true))
        #expect(!ReaderRole.isOldSorter(bundleID: "app.dom", test: false))
        #expect(!ReaderRole.isOldSorter(bundleID: nil, test: false))
    }

    @Test func readHereInsteadMovesTheRoleAndKeepsTheLastRead() throws {
        let h = try Harness()
        var old = heartbeat(at: Harness.today, reader: Self.study)
        old.lastReadAt = Harness.today.addingTimeInterval(-3600)
        old.cardsSince = Harness.today.addingTimeInterval(-86_400)
        try old.write(in: h.folder)

        try ReaderRole.claim(in: h.folder, by: Self.kitchen, oldSorterRunning: false, now: Harness.today)
        let now = try #require(ReaderHeartbeat.read(in: h.folder))
        #expect(now.readerID == "A1")
        #expect(now.lastReadAt == old.lastReadAt)
        #expect(now.cardsSince == old.cardsSince)
        #expect(verdict(now, me: Self.kitchen) == .thisMac)
        #expect(verdict(now, me: Self.study) == .otherMac(name: "MacBook Air"))
    }

    @Test func readHereIsRefusedWhileDomSorterReads() throws {
        let h = try Harness()
        let fresh = heartbeat(at: Harness.today.addingTimeInterval(-5 * 60))
        try fresh.write(in: h.folder)
        #expect(throws: ReaderRole.OldSorterReading.self) {
            try ReaderRole.claim(in: h.folder, by: Self.kitchen, oldSorterRunning: false, now: Harness.today)
        }
        #expect(ReaderHeartbeat.read(in: h.folder)?.readerID == nil)

        try heartbeat(at: Harness.today.addingTimeInterval(-3600)).write(in: h.folder)
        #expect(throws: ReaderRole.OldSorterReading.self) {
            try ReaderRole.claim(in: h.folder, by: Self.kitchen, oldSorterRunning: true, now: Harness.today)
        }
        try ReaderRole.claim(in: h.folder, by: Self.kitchen, oldSorterRunning: false, now: Harness.today)
        #expect(ReaderHeartbeat.read(in: h.folder)?.readerID == "A1")
    }

    @Test func whenBothTapAtOnceTheLastWriteWinsAndTheOtherStopsAtItsNextPass() async throws {
        let h = try Harness()
        try h.inboxFile("Scan.pdf", "Made-up electricity bill")
        try ReaderRole.claim(in: h.folder, by: Self.kitchen, oldSorterRunning: false, now: Harness.today)
        try ReaderRole.claim(in: h.folder, by: Self.study, oldSorterRunning: false, now: Harness.today)

        let loser = h.sorter(reader: Self.kitchen)
        await loser.sortInbox()
        #expect(await loser.status.activity == .otherReader(name: "MacBook Air"))
        #expect(h.model.calls.isEmpty)
        #expect(try h.inboxNames() == ["Scan.pdf"])
        #expect(ReaderHeartbeat.read(in: h.folder)?.readerID == "B2")

        let winner = h.sorter(reader: Self.study)
        await winner.sortInbox()
        #expect(await winner.status.activity == .allSorted)
        #expect(try h.inboxNames() == [Harness.sortedName])
        #expect(ReaderHeartbeat.read(in: h.folder)?.readerID == "B2")
    }

    @Test func theFirstPassNamesThisMacWhenNobodyIs() async throws {
        let h = try Harness()
        let sorter = h.sorter(reader: Self.kitchen)
        await sorter.sortInbox()
        let written = try #require(ReaderHeartbeat.read(in: h.folder))
        #expect(written.readerID == "A1")
        #expect(written.readerName == "MacBook Air")
    }

    @Test func aFreshOldSorterHeartbeatOrARunningOldSorterReadsNothing() async throws {
        let h = try Harness()
        try h.inboxFile("Scan.pdf", "Made-up electricity bill")
        try heartbeat(at: Harness.today.addingTimeInterval(-10 * 60)).write(in: h.folder)

        let fresh = h.sorter(reader: Self.kitchen)
        await fresh.sortInbox()
        #expect(await fresh.status.activity == .oldSorterReading)
        #expect(ReaderHeartbeat.read(in: h.folder)?.readerID == nil)

        let running = h.sorter(now: Harness.today.addingTimeInterval(3600), reader: Self.kitchen, oldSorterRunning: true)
        await running.sortInbox()
        #expect(await running.status.activity == .oldSorterReading)
        #expect(h.model.calls.isEmpty)
        #expect(try h.inboxNames() == ["Scan.pdf"])

        let stale = h.sorter(now: Harness.today.addingTimeInterval(3600), reader: Self.kitchen)
        await stale.sortInbox()
        #expect(await stale.status.activity == .allSorted)
        #expect(ReaderHeartbeat.read(in: h.folder)?.readerID == "A1")
    }

    @Test func aMacThatLostTheRoleMidPassDoesNotWriteOverTheNewReader() async throws {
        let h = try Harness()
        try h.inboxFile("Scan.pdf", "Made-up electricity bill")
        h.model.whileAnswering = {
            try ReaderRole.claim(in: h.folder, by: Self.study, oldSorterRunning: false, now: Harness.today)
        }
        let sorter = h.sorter(reader: Self.kitchen)
        await sorter.sortInbox()
        #expect(ReaderHeartbeat.read(in: h.folder)?.readerID == "B2")

        await sorter.sortInbox()
        #expect(await sorter.status.activity == .otherReader(name: "MacBook Air"))
    }

    @Test func domSorterNamesNobodyAndIsNotStopped() async throws {
        let h = try Harness()
        try ReaderRole.claim(in: h.folder, by: Self.study, oldSorterRunning: false, now: Harness.today)
        let sorter = h.sorter()
        await sorter.sortInbox()
        #expect(await sorter.status.activity == .allSorted)
        #expect(ReaderHeartbeat.read(in: h.folder)?.readerID == nil)
    }
}
