@testable import DomCore
import CryptoKit
import Foundation
import Testing

struct SortingRulesTests {
    let folders = ["Car", "Car/Insurance", "Bank & Tax", "Example Ventures", "Work", "Work/Norvik GmbH"]

    func rule(_ kind: SortingRule.Kind, _ name: String, _ folder: String) -> SortingRule {
        SortingRule(kind: kind, name: name, folder: FolderPath(path: folder)!)
    }

    /// Made in this order, as a file from before doors reads.
    func ordered(_ rules: [SortingRule]) -> SortingRules {
        SortingRules(rules: rules.enumerated().map { index, rule in
            var rule = rule
            rule.created = .distantPast + Double(index)
            return rule
        })
    }

    @Test func fromFitsWholeWordsOneWayOnly() {
        let hkv = rule(.from, "HKV", "Car/Insurance")
        #expect(hkv.fits("HKV Versicherungen"))
        #expect(hkv.fits("Die hkv-Gruppe"))
        #expect(!hkv.fits("HKVX Versicherungen"))
        #expect(!hkv.fits(nil))
        let long = rule(.from, "HKV Versicherungen", "Car/Insurance")
        #expect(!long.fits("HKV"))
        #expect(long.fits("HKV Versicherungen AG"))
        #expect(!long.fits("Versicherungen HKV"))
    }

    @Test func aToRuleFitsWithoutItsLegalFormAndFromRulesStayExact() {
        #expect(rule(.to, "Example Ventures UG", "Example Ventures").fits("Example Ventures"))
        #expect(rule(.to, "Example Ventures UG", "Example Ventures").fits("Example Ventures UG (haftungsbeschränkt)"))
        #expect(rule(.from, "Example AG", "Car").fits("Example AG"))
        #expect(!rule(.from, "Example AG", "Car").fits("Example Bank"))
    }

    @Test func caseAndAccentsAreIgnored() {
        #expect(rule(.from, "Finanzamt Koln", "Bank & Tax").fits("FINANZAMT KÖLN"))
        #expect(rule(.to, "Société Générale", "Bank & Tax").fits("societe generale"))
    }

    @Test func aNameWithFewerThanTwoLettersNeverFits() {
        #expect(!rule(.from, "A", "Car").fits("A Versicherung"))
        #expect(!rule(.from, " - ", "Car").fits("-"))
        #expect(rule(.from, "AB", "Car").fits("AB Versicherung"))
    }

    @Test func namesAreCleaned() {
        #expect(rule(.from, "  HKV\n\tGroup ", "Car").fromOrTo?.name == "HKV Group")
        #expect(rule(.from, String(repeating: "x", count: 80), "Car").fromOrTo?.name.count == 60)
    }

    @Test func theFirstMatchWinsAndToLooksAtTheAddressee() {
        let rules = ordered([
            rule(.to, "Example Ventures", "Example Ventures"),
            rule(.from, "Finanzamt", "Bank & Tax"),
            rule(.from, "Finanzamt Köln", "Car"),
        ])
        #expect(rules.firstMatch(sender: "Finanzamt Köln", senderFull: nil, addressee: "Example Ventures GmbH", folders: folders)?.folder.path == "Example Ventures")
        #expect(rules.firstMatch(sender: "Finanzamt Köln", senderFull: nil, addressee: "Max Mustermann", folders: folders)?.folder.path == "Bank & Tax")
        #expect(rules.firstMatch(sender: "Example Ventures", senderFull: nil, addressee: nil, folders: folders) == nil)
        #expect(rules.firstMatch(sender: "Tax office", senderFull: "Finanzamt Berlin", addressee: nil, folders: folders)?.folder.path == "Bank & Tax")
    }

    @Test func letterHeadIsTheStartOfTheText() {
        let text = String(repeating: "a ", count: LetterHead.length) + "Finanzamt"
        #expect(LetterHead.head(of: text).count == LetterHead.length)
        #expect(rule(.from, "Finanzamt", "Bank & Tax").fit(text: text, number: nil, guess: true) == .no)
        #expect(LetterHead.head(of: "Finanzamt") == "Finanzamt")
    }

    @Test func aRuleWhoseTopFolderIsGoneIsSkipped() {
        let rules = ordered([
            rule(.from, "HKV", "Vehicle/Insurance"),
            rule(.from, "HKV", "car/Insurance"),
        ])
        #expect(rules.firstMatch(sender: "HKV", senderFull: nil, addressee: nil, folders: folders)?.folder.path == "car/Insurance")
        #expect(rules.firstMatch(sender: "HKV", senderFull: nil, addressee: nil, folders: ["Other"]) == nil)
    }

    @Test func thatSendersFromRule() {
        let rules = SortingRules(rules: [
            rule(.to, "HKV", "Car"),
            rule(.from, "HKV Group", "Car"),
            rule(.from, "hkv", "Car/Insurance"),
        ])
        #expect(rules.fromRule(forSender: "HKV")?.folder.path == "Car/Insurance")
        #expect(rules.fromRule(forSender: "HKV Versicherungen") == nil)
    }

    @Test func theFingerprintFollowsTheDoorsNotTheOrderTheyWereRead() {
        let a = rule(.from, "HKV", "Car/Insurance")
        let b = rule(.to, "Example Ventures", "Example Ventures")
        #expect(SortingRules(rules: [a, b]).fingerprint == SortingRules(rules: [b, a]).fingerprint)
        var labelled = a
        labelled.then.labels = ["Car"]
        #expect(SortingRules(rules: [labelled, b]).fingerprint != SortingRules(rules: [a, b]).fingerprint)
        var moved = a
        moved.folder = FolderPath(path: "Car")!
        #expect(SortingRules(rules: [moved, b]).fingerprint != SortingRules(rules: [a, b]).fingerprint)
        #expect(SortingRules().fingerprint.count == 16)
    }

    @Test func theFingerprintCarriesAFitVersion() {
        let before = SHA256.hash(data: Data()).prefix(8).map { String(format: "%02x", $0) }.joined()
        #expect(SortingRules().fingerprint != before, "Fits changed, so Dom Sorter looks at ready letters once more")
    }

    // MARK: Sentence

    func door(_ when: SortingRule.Conditions, source: SortingRule.Source = .owner) -> SortingRule {
        SortingRule(folder: FolderPath(path: "Car")!, when: when, source: source)
    }

    @Test func eachConditionAloneReadsAsASentence() {
        #expect(door(.init(sender: "Finanzamt")).summary == "Letters from Finanzamt")
        #expect(door(.init(addressee: "Stojanov Ventures")).summary == "Letters for Stojanov Ventures")
        #expect(door(.init(words: "Grundsteuer")).summary == "Letters that mention Grundsteuer")
        #expect(door(.init(number: "40-112-993")).summary == "Letters that mention 40112993")
    }

    @Test func pairsReadInOneSentence() {
        #expect(door(.init(words: "Schaden", sender: "Kestrel")).summary == "Letters from Kestrel that mention Schaden")
        #expect(door(.init(sender: "HKV", addressee: "Example Ventures")).summary == "Letters from HKV for Example Ventures")
        #expect(door(.init(words: "Mahnung", number: "40112993")).summary == "Letters that mention Mahnung and 40112993")
    }

    @Test func olderConditionsStillReadAsASentence() {
        #expect(door(.init(sender: "Kestrel", type: "Invoice")).summary == "Invoice letters from Kestrel")
        let euros = Amount(minor: 10_000, currency: "EUR")
        #expect(door(.init(sender: "HKV", amount: .init(.over, euros), payment: .toPay)).summary == "Letters from HKV over €100.00 to pay")
        #expect(door(.init(amount: .init(.under, euros))).summary == "Letters under €100.00")
        #expect(door(.init(sender: "HKV", payment: .paid)).summary == "Letters from HKV marked paid")
        #expect(door(.init(sender: "HKV", payment: SortingRule.Payment.none)).summary == "Letters from HKV with nothing to pay")
    }

    @Test func aCardDoorReadsAsItsNumber() {
        let card = door(.init(number: "40112993"), source: .card(.random(), slot: "insurance"))
        #expect(card.summary == "Letters that mention 40112993")
    }

    @Test func numbersShowUppercasedAndIBANsInGroups() {
        #expect(door(.init(number: "HRB 12345")).summary == "Letters that mention HRB 12345")
        #expect(door(.init(number: "ab-123-cd")).summary == "Letters that mention AB123CD")
        #expect(door(.init(number: "DE89 3704 0044 0532 0130 00")).summary == "Letters that mention DE89 3704 0044 0532 0130 00")
    }

    @Test func wordsOfMoreThanOneWordAreQuoted() {
        #expect(door(.init(words: "Steuer ID")).summary == "Letters that mention “Steuer ID”")
    }

    @Test func joinedSentencesStartLowerCaseAfterTheFirst() {
        let line = SortingRule.joined([door(.init(sender: "Kestrel")), door(.init(number: "40112993"))])
        #expect(line == "Letters from Kestrel · letters that mention 40112993")
        #expect(SortingRule.joined([]) == "")
        let typed = SortingRule.joined([door(.init(sender: "Kestrel")), door(.init(sender: "IHK", type: "eRechnung"))])
        #expect(typed == "Letters from Kestrel · eRechnung letters from IHK", "A type keeps its spelling")
    }
}
