@testable import DomCore
import Testing

/// Made-up people only: Alex Example lives here, Jamie Muster is someone else.
struct AddresseeCheckTests {
    static let names = ["Alex Example"]

    static func someoneElse(_ addressee: String?, names: [String] = names, rules: SortingRules = SortingRules()) -> Bool {
        AddresseeCheck.isSomeoneElse(addressee: addressee, names: names, rules: rules)
    }

    @Test func noNameKnownNeverHolds() {
        #expect(!Self.someoneElse("Jamie Muster", names: []))
        #expect(!Self.someoneElse("Jamie Muster", names: ["", " "]))
    }

    @Test func noAddresseeNeverHolds() {
        #expect(!Self.someoneElse(nil))
        #expect(!Self.someoneElse(""))
        #expect(!Self.someoneElse("  "))
    }

    @Test func someoneElse() {
        #expect(Self.someoneElse("Jamie Muster"))
        #expect(Self.someoneElse("Frau Jamie Muster"))
    }

    @Test func sameLastNameOtherFirstNameIsSomeoneElse() {
        #expect(Self.someoneElse("Jamie Example"))
        #expect(Self.someoneElse("Herrn J. Example"))
    }

    @Test(arguments: [
        "An alle Bewohner", "Hausbewohner Lindenstr. 12", "An die Mieter", "An alle Haushalte", "Familie Muster",
        "Eheleute Muster", "Herrn Alex und Frau Jamie Example", "Frau Jamie und Herrn Chris Muster", "To the residents",
        "The Occupant", "Household Muster", "AN ALLE BEWOHNER", "Famílie Muster",
    ])
    func householdNoticesAreYours(_ addressee: String) {
        #expect(!Self.someoneElse(addressee))
    }

    @Test(arguments: ["Example Ventures UG", "Muster Bau GmbH", "Jamie Muster e.K."])
    func companiesAreYours(_ addressee: String) {
        #expect(!Self.someoneElse(addressee))
    }

    @Test func toRuleNamesAreYours() {
        let rules = SortingRules(rules: [SortingRule(kind: .to, name: "Jamie Muster", folder: FolderPath(path: "Jamie")!)])
        #expect(!Self.someoneElse("Frau Jamie Muster", rules: rules))
        let from = SortingRules(rules: [SortingRule(kind: .from, name: "Jamie Muster", folder: FolderPath(path: "Jamie")!)])
        #expect(Self.someoneElse("Frau Jamie Muster", rules: from))
    }

    @Test func onlyTopLevelAddresseeOnlyDoorsCountAsToRules() {
        let jamie = FolderPath(path: "Jamie")!
        let typed = SortingRules(rules: [SortingRule(folder: jamie, when: .init(addressee: "Jamie Muster", type: "Invoice"))])
        #expect(Self.someoneElse("Frau Jamie Muster", rules: typed))
        let nested = SortingRules(rules: [
            SortingRule(kind: .from, name: "Kestrel", folder: jamie),
            SortingRule(kind: .to, name: "Jamie Muster", folder: FolderPath(path: "Jamie/Post")!),
        ])
        #expect(Self.someoneElse("Frau Jamie Muster", rules: nested))
    }

    @Test(arguments: [
        "Alex Example", "alex example", "Herrn Alex Example", "Herrn A. Example", "Herr A Example", "Example, Alex",
        "Prof. Dr. Alex Example", "Dipl.-Ing. Alex Example-Muster", "Alex Example Muster", "Mr Alex Example",
        "Alexander Example", "Álex Exámple", "Alex Example c/o Jamie Muster",
    ])
    func yourNameFits(_ addressee: String) {
        #expect(!Self.someoneElse(addressee))
    }

    @Test func aDoubleSurnameOnTheCardFitsEitherPart() {
        #expect(!Self.someoneElse("Alex Example", names: ["Alex Example-Muster"]))
        #expect(!Self.someoneElse("Frau A. Muster", names: ["Alex Example-Muster"]))
        #expect(!Self.someoneElse("Alex Muster", names: ["Alex Example Muster"]))
        #expect(Self.someoneElse("Jamie Muster", names: ["Alex Example-Muster"]))
    }

    @Test func anyOfYourNamesFits() {
        #expect(!Self.someoneElse("Alex Muster", names: ["Alex Example", "Alex Muster"]))
        #expect(!Self.someoneElse("Herrn Alex Example", names: ["Herrn Alex Example"]))
    }

    @Test func aShorterNameOnTheCardFitsTheLongerOne() {
        #expect(!Self.someoneElse("Alex Example", names: ["Alexander Example"]))
    }

    @Test func aLastNameAloneOrATitleAloneIsYours() {
        #expect(!Self.someoneElse("Herrn Example"))
        #expect(!Self.someoneElse("Frau Dr. Example"))
        #expect(!Self.someoneElse("Herrn"))
        #expect(Self.someoneElse("Herrn J. Example"))
        #expect(Self.someoneElse("Muster"))
    }

    @Test func aCardNameWrittenLastFirstFits() {
        #expect(!Self.someoneElse("Herrn A. Example", names: ["Example, Alex"]))
        #expect(!Self.someoneElse("Alex Example", names: ["Example, Alex"]))
        #expect(Self.someoneElse("Jamie Example", names: ["Example, Alex"]))
    }

    @Test func aOneWordNameFitsAsAWholeWord() {
        #expect(!Self.someoneElse("Alex", names: ["Alex"]))
        #expect(Self.someoneElse("Alexandra Muster", names: ["Alex"]))
    }

    @Test func eszettAndSsAreTheSame() {
        #expect(!Self.someoneElse("Alex Strauss", names: ["Alex Strauß"]))
    }
}
