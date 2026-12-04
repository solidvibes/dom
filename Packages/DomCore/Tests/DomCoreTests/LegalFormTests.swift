@testable import DomCore
import Testing

struct LegalFormTests {
    @Test func eachFormIsStripped() {
        let names = [
            "Example Ventures UG (haftungsbeschränkt)", "Example Ventures UG (haftungsbeschrankt)", "Example Ventures UG haftungsbeschränkt",
            "Example Ventures UG", "Example Ventures ug", "Example Ventures GmbH", "Example Ventures AG", "Example Ventures e.K.",
            "Example Ventures e. K.", "Example Ventures eK", "Example Ventures GbR", "Example Ventures, UG", "Example Ventures GMBH ",
        ]
        for name in names {
            #expect(LegalForm.strip(name) == "Example Ventures", "\(name)")
            #expect(LegalForm.has(name), "\(name)")
        }
    }

    @Test func onlyOneTrailingFormGoes() {
        #expect(LegalForm.strip("Example AG GmbH") == "Example AG")
        #expect(LegalForm.strip("Example GmbH UG") == "Example GmbH")
    }

    @Test func aNameWithoutAFormOrOnlyAFormStaysAsItIs() {
        for name in ["Example Ventures", "UG", "GmbH", "AG", "Bag", "Example Ventures Group", "Müller Haag", "Example UGly"] {
            #expect(LegalForm.strip(name) == name, "\(name)")
            #expect(!LegalForm.has(name), "\(name)")
        }
        #expect(LegalForm.strip("") == "")
    }

    @Test func aFormInTheMiddleStays() {
        #expect(LegalForm.strip("Example AG Versicherungen") == "Example AG Versicherungen")
        #expect(!LegalForm.has("Example AG Versicherungen"))
    }
}
