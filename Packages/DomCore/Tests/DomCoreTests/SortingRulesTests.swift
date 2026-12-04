@testable import DomCore
import CryptoKit
import Foundation
import Testing

struct SortingRulesTests {
    let folders = ["Car", "Car/Insurance", "Bank & Tax", "Example Ventures", "Work", "Work/Norvik GmbH"]

    func rule(_ kind: SortingRule.Kind, _ name: String, _ folder: String) -> SortingRule {
        SortingRule(kind: kind, name: name, folder: FolderPath(path: folder)!)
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
        #expect(rule(.from, "  HKV\n\tGroup ", "Car").name == "HKV Group")
        #expect(rule(.from, String(repeating: "x", count: 80), "Car").name.count == 60)
    }

    @Test func theFirstMatchWinsAndToLooksAtTheAddressee() {
        let rules = SortingRules(rules: [
            rule(.to, "Example Ventures", "Example Ventures"),
            rule(.from, "Finanzamt", "Bank & Tax"),
            rule(.from, "Finanzamt Köln", "Car"),
        ])
        #expect(rules.firstMatch(sender: "Finanzamt Köln", senderFull: nil, addressee: "Example Ventures GmbH", folders: folders)?.folder.path == "Example Ventures")
        #expect(rules.firstMatch(sender: "Finanzamt Köln", senderFull: nil, addressee: "Max Mustermann", folders: folders)?.folder.path == "Bank & Tax")
        #expect(rules.firstMatch(sender: "Example Ventures", senderFull: nil, addressee: nil, folders: folders) == nil)
        #expect(rules.firstMatch(sender: "Tax office", senderFull: "Finanzamt Berlin", addressee: nil, folders: folders)?.folder.path == "Bank & Tax")
    }

    @Test func letterHeadFitsFromAndToRulesInOrder() {
        let rules = SortingRules(rules: [
            rule(.from, "HKV", "Vehicle/Insurance"),
            rule(.to, "Example Ventures", "Example Ventures"),
            rule(.from, "Finanzamt", "Bank & Tax"),
        ])
        let head = "Finanzamt Köln\nExample Ventures GmbH\nMusterstraße 1\nHKV renewal notice"
        #expect(rules.firstMatch(letterHead: head, folders: folders)?.folder.path == "Example Ventures")
        #expect(rules.firstMatch(letterHead: "Finanzamt Köln\nNotice", folders: folders)?.folder.path == "Bank & Tax")
        #expect(rules.firstMatch(letterHead: "Lichtwerke\nElectricity bill", folders: folders) == nil)
        #expect(SortingRules().firstMatch(letterHead: head, folders: folders) == nil)
    }

    @Test func letterHeadIsTheStartOfTheText() {
        let text = String(repeating: "a ", count: LetterHead.length) + "Finanzamt"
        #expect(LetterHead.head(of: text).count == LetterHead.length)
        let rules = SortingRules(rules: [rule(.from, "Finanzamt", "Bank & Tax")])
        #expect(rules.firstMatch(letterHead: LetterHead.head(of: text), folders: folders) == nil)
        #expect(LetterHead.head(of: "Finanzamt") == "Finanzamt")
    }

    @Test func aRuleWhoseTopFolderIsGoneIsSkipped() {
        let rules = SortingRules(rules: [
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

    @Test func theFingerprintFollowsTheRulesAndTheirOrder() {
        let a = rule(.from, "HKV", "Car/Insurance")
        let b = rule(.to, "Example Ventures", "Example Ventures")
        #expect(SortingRules(rules: [a, b]).fingerprint == SortingRules(rules: [a, b]).fingerprint)
        #expect(SortingRules(rules: [a, b]).fingerprint != SortingRules(rules: [b, a]).fingerprint)
        var moved = a
        moved.folder = FolderPath(path: "Car")!
        #expect(SortingRules(rules: [moved, b]).fingerprint != SortingRules(rules: [a, b]).fingerprint)
        #expect(SortingRules().fingerprint.count == 16)
    }

    @Test func theFingerprintCarriesAFitVersion() {
        let before = SHA256.hash(data: Data()).prefix(8).map { String(format: "%02x", $0) }.joined()
        #expect(SortingRules().fingerprint != before, "Fits changed, so Dom Sorter looks at ready letters once more")
    }
}
