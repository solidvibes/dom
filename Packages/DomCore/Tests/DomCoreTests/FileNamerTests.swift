import DomCore
import Testing

struct FileNamerTests {
    let day = Day(year: 2026, month: 10, day: 28)!

    @Test func format() {
        #expect(FileNamer.name(date: day, sender: "Lichtwerke", type: "Electricity bill", subject: "October")
            == "2026-10-28 · Lichtwerke · Electricity bill · October.pdf")
    }

    @Test func emptySubjectIsDropped() {
        #expect(FileNamer.name(date: day, sender: "Lichtwerke", type: "Bill", subject: nil) == "2026-10-28 · Lichtwerke · Bill.pdf")
        #expect(FileNamer.name(date: day, sender: "Lichtwerke", type: "Bill", subject: " / ") == "2026-10-28 · Lichtwerke · Bill.pdf")
    }

    @Test func emptySenderIsUnknown() {
        #expect(FileNamer.name(date: day, sender: "  ", type: "Letter", subject: "Hello") == "2026-10-28 · Unknown · Letter · Hello.pdf")
    }

    @Test func sanitising() {
        #expect(FileNamer.clean("../../etc/passwd") == "etcpasswd")
        #expect(FileNamer.clean("A:B\\C·D") == "ABCD")
        #expect(FileNamer.clean("  Stadtwerke\n\t Köln\u{0} ") == "Stadtwerke Köln")
        #expect(FileNamer.clean("...hidden") == "hidden")
        #expect(FileNamer.clean("Müller & Söhne GmbH") == "Müller & Söhne GmbH")
        #expect(FileNamer.clean("Invoice \u{202E}fdp.exe\u{202C}") == "Invoice fdp.exe")
    }

    @Test func capShortensSubjectFirst() {
        let name = FileNamer.name(
            date: day, sender: String(repeating: "S", count: 40), type: String(repeating: "T", count: 30),
            subject: String(repeating: "ü", count: 200)
        )
        #expect(name.utf8.count <= FileNamer.maxBytes)
        #expect(name.contains(String(repeating: "S", count: 40)))
        #expect(name.contains(String(repeating: "T", count: 30)))
        #expect(name.hasSuffix(".pdf"))
    }

    @Test func capShortensSenderWhenSubjectIsNotEnough() {
        let name = FileNamer.name(date: day, sender: String(repeating: "€", count: 80), type: "Bill", subject: "October")
        #expect(name.utf8.count <= FileNamer.maxBytes)
        #expect(name.hasPrefix("2026-10-28 · €"))
        #expect(name.hasSuffix(" · Bill.pdf"))
    }
}
