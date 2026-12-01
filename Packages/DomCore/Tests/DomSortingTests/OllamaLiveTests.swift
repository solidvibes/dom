import DomCore
@testable import DomSorting
import Foundation
import Testing

/// Real Ollama on this Mac, made-up letters, a temp Dom folder and a fake to-do writer.
/// Runs only with `DOM_TEST_MODEL=<installed model> swift test --filter OllamaLiveTests`.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["DOM_TEST_MODEL"] != nil))
struct OllamaLiveTests {
    static let letters: [(name: String, lines: [String])] = [
        ("Scan 1.pdf", TextReaderTests.germanLetter),
        ("Scan 2.pdf", TextReaderTests.englishLetter),
        ("Scan 3.pdf", [
            "Finanzamt Musterstadt",
            "Bescheid für 2025 über Einkommensteuer",
            "Datum: 20.10.2026",
            "Erstattung: 312,50 EUR",
            "Einspruch ist bis zum 20.11.2026 möglich.",
        ]),
        ("Scan 4.pdf", [
            "Norvik GmbH",
            "Andreasstraße 72, 10243 Berlin",
            "Gehaltsabrechnung Oktober 2026",
            "Datum: 28.10.2026",
            "Auszahlungsbetrag: 3.120,00 EUR",
        ]),
        ("Scan 5.pdf", [
            "Müller & Partner Versicherungsmakler",
            "Kfz-Versicherung für Ihren VW Golf, Kennzeichen B-XY 123",
            "Datum: 28.10.2026",
            "Jahresbeitrag Kfz-Haftpflicht und Vollkasko: 486,00 EUR",
            "Bitte überweisen Sie den Betrag bis zum 30.11.2026.",
        ]),
        ("Scan 6.pdf", [
            "Kestrel Versicherungs-AG",
            "Versicherungsschein Kfz-Versicherung Nr. AS-123456789",
            "Datum: 12.11.2026",
            "Fahrzeug: VW Golf, Kennzeichen K-AB 1234",
            "Versicherungsbeginn: 01.01.2027, Ablauf: 31.12.2027",
            "Der Vertrag verlängert sich um ein Jahr, wenn er nicht einen Monat vor Ablauf gekündigt wird.",
            "Jahresbeitrag: 612,00 EUR",
        ]),
    ]

    @Test func readsAndNamesMadeUpLetters() async throws {
        let model = try #require(ProcessInfo.processInfo.environment["DOM_TEST_MODEL"])
        let temp = try TempFolder()
        let folder = DomFolder(root: temp.url.appending(path: "Dom", directoryHint: .isDirectory))
        try folder.setUp()
        try FileManager.default.createDirectory(at: folder.root.appending(path: "Work/Norvik GmbH"), withIntermediateDirectories: true)
        let paths = try folder.folderPaths()
        let places = TopicList.starter.places(in: paths).map(\.path)
        for letter in Self.letters {
            try TextReaderTests.makePDF([.text(letter.lines)], at: folder.inbox.appending(path: letter.name))
        }
        let sorter = Sorter(
            settings: SorterSettings(folder: folder.root, model: model, answerTimeout: 300),
            documentReader: OllamaClient(), toDoWriter: FakeToDo(), readiness: FileReadiness(stabilityInterval: .zero)
        )

        let started = ContinuousClock.now
        await sorter.sortInbox()
        let elapsed = ContinuousClock.now - started
        print("OllamaLiveTests: \(Self.letters.count) letters in \(elapsed), about \(elapsed / Self.letters.count) each")

        #expect(await sorter.status.activity == .allSorted)
        let details = try DetailsStore(folder: folder).all()
        #expect(details.count == Self.letters.count)
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.inbox.path(percentEncoded: false))
            .filter { !$0.hasPrefix(".") }
        #expect(names.count == Self.letters.count)
        for item in details {
            #expect(item.state == .ready)
            #expect(item.done == Done(renamed: true, tagged: true, reminder: true, event: true))
            #expect(item.fileName.wholeMatch(of: #/\d{4}-\d{2}-\d{2} · .+\.pdf/#) != nil)
            let url = folder.inbox.appending(path: item.fileName)
            let tags = try url.resourceValues(forKeys: [.tagNamesKey]).tagNames ?? []
            let suggested = try #require(item.suggestedFolder)
            let path = try #require(FolderPath(path: suggested))
            // A place (a top folder, a list topic, an employer), or one new name under a top folder or employer.
            #expect(places.contains(suggested) || path.depth <= 2 || suggested.hasPrefix("Work/Norvik GmbH/"))
            let labels = item.labels ?? []
            #expect(labels.count <= 3)
            if let sender = item.sender, LabelRules.clean(sender, folders: paths) != nil {
                #expect(labels.first == sender)
            }
            #expect(tags == [path.display] + labels)
            if item.sender?.localizedCaseInsensitiveContains("Norvik") == true {
                #expect(suggested == "Work/Norvik GmbH/Payroll")
                #expect(item.facts == nil)
                #expect(item.factsPending == nil)
            }
            if item.fileName.localizedCaseInsensitiveContains("Kestrel") {
                let facts = try #require(item.facts)
                #expect(facts.kind == .insurance)
                #expect(facts.text("insurer")?.localizedCaseInsensitiveContains("Kestrel") == true)
                #expect(facts.day("end") == Day(year: 2027, month: 12, day: 31))
                #expect(facts.period("noticePeriod") == FactPeriod(count: 1, unit: .month))
                #expect(item.factsPending == nil)
            }
            if item.sender?.localizedCaseInsensitiveContains("Müller") == true {
                #expect(suggested == "Car/Insurance")
                #expect(item.payment == .toPay)
                #expect(item.toDo != nil)
            }
        }
        #expect(try folder.folderPaths() == paths)
    }
}
