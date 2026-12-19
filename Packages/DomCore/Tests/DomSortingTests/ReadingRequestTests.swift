import DomCore
@testable import DomSorting
import Foundation
import Testing

struct ReadingRequestTests {
    let today = Day(year: 2026, month: 10, day: 31)!
    var request: ReadingRequest {
        ReadingRequest(topics: .starter, folders: ["Apartment", "Holidays", "Other"], today: today)
    }

    @Test func promptListsPlacesWithHintsForBuiltIns() {
        #expect(request.systemPrompt.contains("Today is 2026-10-31"))
        #expect(request.systemPrompt.contains("- Apartment: the home"))
        #expect(request.systemPrompt.contains("- Apartment/Rent\n"))
        #expect(request.systemPrompt.contains("- Holidays\n"))
        #expect(request.systemPrompt.contains("Folders are topics, never companies"))
        #expect(request.systemPrompt.contains("- Apartment/+ new topic\n- Holidays\n"))
        #expect(request.systemPrompt.contains("when suggestedFolder ends in \"+ new topic\" or \"+ new employer\", the new folder's name"))
        #expect(request.systemPrompt.contains("Pick \"<area>/+ new topic\" only when no listed topic in that area fits"))
        #expect(request.systemPrompt.contains("- payment: toPay only when the letter asks the owner to pay money now"))
        #expect(request.systemPrompt.contains("Always pick the most specific folder: in an area with topics a topic, never the area itself, and never just an employer; a folder listed without topics is a place of its own."))
        #expect(request.systemPrompt.contains("and never for a company, a person or the owner's own company"))
        #expect(!request.systemPrompt.contains("labels"))
    }

    @Test func schemaRequiresEveryFieldAndListsOnlyLeafPlaces() throws {
        guard case .object(let schema) = request.schema,
              case .array(let required) = schema["required"],
              case .object(let properties) = schema["properties"],
              case .object(let folder) = properties["suggestedFolder"]
        else { Issue.record("schema shape"); return }
        #expect(required.count == 15)
        #expect(required.contains(.string("appointmentStart")) && required.contains(.string("appointmentEnd")))
        #expect(properties["appointmentStart"] == .object(["type": .array([.string("string"), .string("null")])]))
        #expect(required.contains(.string("dueWithin")))
        #expect(required.contains(.string("payment")))
        #expect(required.contains(.string("addressee")))
        #expect(properties["addressee"] == .object(["type": .array([.string("string"), .string("null")])]))
        #expect(request.systemPrompt.contains("- addressee: who the letter is addressed to, from the address block"))
        #expect(properties["keepTrack"] == nil)
        #expect(!request.systemPrompt.contains("keepTrack"))
        let apartment = ["Apartment/Rent", "Apartment/Energy", "Apartment/Internet & Phone", "Apartment/Insurance", "Apartment/Building"]
        #expect(folder["enum"] == .array((apartment + ["Apartment/+ new topic", "Holidays", "Other"]).map(JSONValue.string)))
        #expect(properties["newSubfolder"] == .object(["type": .array([.string("string"), .string("null")])]))
        #expect(properties["payment"] == .object(["type": .string("string"), "enum": .array([.string("toPay"), .string("paid"), .string("none")])]))
        #expect(properties["labels"] == nil)
        #expect(!required.contains(.string("labels")))
    }

    @Test func aTopFolderWithOnlyHandMadeFoldersIsAChoiceNextToThemWithoutANewTopic() {
        let request = ReadingRequest(
            topics: .starter, folders: ["Apartment", "Example Ventures UG", "Example Ventures UG/Steuer", "Car/Kestrel", "Car"], today: today
        )
        #expect(request.places.contains("Example Ventures UG/Steuer"))
        #expect(!request.places.contains("Car/Kestrel"))
        #expect(request.topicAreas == ["apartment", "car"])
        #expect(request.choices.contains("Example Ventures UG"))
        #expect(request.choices.contains("Example Ventures UG/Steuer"))
        #expect(!request.choices.contains("Example Ventures UG/+ new topic"))
        #expect(!request.systemPrompt.contains("Example Ventures UG/+ new topic"))
        #expect(request.choices.contains("Car/+ new topic"))
        #expect(!request.choices.contains("Car"))
    }

    @Test func oldFoldersAreNotOffered() {
        let request = ReadingRequest(topics: .starter, folders: ["Car", "Car/Kestrel", "Car/insurance", "Work", "Work/Norvik GmbH", "Work/Norvik GmbH/Misc"], today: today)
        #expect(!request.places.contains("Car/Kestrel"))
        #expect(!request.places.contains("Work/Norvik GmbH/Misc"))
        #expect(request.places.contains("Car/insurance"))
        #expect(request.places.contains("Work/Norvik GmbH/Payroll"))
        #expect(request.folders.contains("Car/Kestrel"))
        #expect(request.employerArea == "Work")
        #expect(request.systemPrompt.contains("- Work/Norvik GmbH: an employer; pick one of its topics below\n"))
        #expect(request.systemPrompt.contains("a payslip goes to Work/<employer>/Payroll"))
        guard case .object(let schema) = request.schema, case .object(let properties) = schema["properties"],
              case .object(let folder) = properties["suggestedFolder"], case .array(let offered) = folder["enum"]
        else { Issue.record("schema shape"); return }
        #expect(offered.contains(.string("Work/+ new employer")))
        #expect(offered.contains(.string("Car/+ new topic")))
        #expect(!offered.contains(.string("Work/+ new topic")))
        #expect(!offered.contains(.string("Work")))
        #expect(!offered.contains(.string("Car")))
        #expect(!offered.contains(.string("Work/Norvik GmbH")))
    }

    @Test func placesAreCappedKeepingEveryTopFolder() {
        let employers = (1...30).map { "Work/Company \($0)" }
        let request = ReadingRequest(topics: .starter, folders: ["Apartment", "Work"] + employers + ["Zoo"], today: today)
        #expect(request.places.count == ReadingRequest.maxPlaces)
        #expect(request.places.first == "Apartment")
        #expect(request.places.last == "Zoo")
        #expect(request.places.contains("Work"))
        #expect(!request.places.contains("Work/Company 30"))
    }

    @Test func labelsInUseAreCappedAndNotInThePrompt() {
        let labels = (1...50).map { "Label \($0)" }
        let request = ReadingRequest(topics: .starter, folders: ["Work", "Work/Norvik GmbH"], labels: labels, today: today)
        #expect(request.labels.count == ReadingRequest.maxLabels)
        #expect(request.systemPrompt.contains("- Work/Norvik GmbH: an employer"))
        #expect(request.systemPrompt.contains("- Work/+ new employer\n"))
        #expect(!request.systemPrompt.contains("Label 1"))
    }

    @Test func knownCompaniesInTheLetterAreHintedOutsideTheDocument() {
        let hinted = request.userMessage(text: "Versicherungsschein-Nr. 40-112-993\nVHV Allgemeine Versicherung AG")
        #expect(hinted.contains("</document>\n\nKnown companies in this letter: VHV"))
        #expect(request.userMessage(text: "A letter from Example Ventures").hasSuffix("</document>"))
    }

    @Test func textIsCapped() {
        let message = request.userMessage(text: String(repeating: "a", count: 20_000))
        #expect(message.filter { $0 == "a" }.count == ReadingRequest.maxCharacters - ReadingRequest.gap.count)
    }

    @Test func aLongLetterKeepsItsEnd() {
        let text = String(repeating: "a", count: 20_000) + "Rechtsbehelfsbelehrung"
        let message = request.userMessage(text: text)
        #expect(message.contains("left out"))
        #expect(message.contains("aRechtsbehelfsbelehrung\n</document>"))
        let letter = message.dropFirst("<document>\n".count).prefix { $0 != "<" }
        #expect(letter.count <= ReadingRequest.maxCharacters + 1)
    }

    private func noted(_ notes: [String: String], folders: [String], at day: Date = Date(timeIntervalSince1970: 1_793_481_243)) -> ReadingRequest {
        var list = TopicList.starter
        for (key, text) in notes { list.notes[key] = FolderNote(text: text, updated: day) }
        return ReadingRequest(topics: list, folders: folders, today: today)
    }

    @Test func notesEndTheirPlaceLines() {
        let request = noted(
            ["Car": "All about my cars.", "Car/Insurance": "All car insurance, also breakdown cover.", "Work/*/Payroll": "Payslips.", "Work/Norvik GmbH": "My job."],
            folders: ["Car", "Work", "Work/Norvik GmbH"]
        )
        let prompt = request.systemPrompt
        #expect(prompt.contains("- Car: the car: insurance"))
        #expect(prompt.contains(" — All about my cars.\n"))
        #expect(prompt.contains("- Car/Insurance — All car insurance, also breakdown cover.\n"))
        #expect(prompt.contains("- Work/Norvik GmbH: an employer; pick one of its topics below — My job.\n"))
        #expect(prompt.contains("- Work/Norvik GmbH/Payroll — Payslips.\n"))
        #expect(prompt.contains("- Car/Repairs & Service\n"))
        #expect(prompt.contains("The text after a dash on a folder line is the owner's own description"))
    }

    @Test func withoutNotesThePromptIsAsBefore() {
        #expect(request.notes.isEmpty)
        #expect(!request.systemPrompt.contains(" — "))
        #expect(!request.systemPrompt.contains("after a dash"))
    }

    @Test func notesPastTheBudgetAreLeftOutTopFoldersFirstThenListOrder() {
        let long = String(repeating: "x", count: 150)
        var notes = ["Health": long, "Bank & Tax": long]
        for topic in ["Insurance", "Repairs & Service", "Tax & Fees", "Purchase & Leasing", "Fines"] { notes["Car/\(topic)"] = long }
        for topic in ["Rent", "Energy", "Internet & Phone", "Insurance", "Building"] { notes["Apartment/\(topic)"] = long }
        notes["Car"] = long
        notes["Apartment"] = long
        let request = noted(notes, folders: ["Apartment", "Bank & Tax", "Car", "Health"])
        let total = request.notes.values.reduce(0) { $0 + $1.count }
        #expect(total <= ReadingRequest.maxNoteCharacters)
        #expect(request.notes.count == 10)
        for top in ["Apartment", "Bank & Tax", "Car", "Health"] { #expect(request.notes[top] != nil, "\(top)") }
        #expect(request.notes["Apartment/Rent"] != nil)
        #expect(request.notes["Apartment/Energy"] != nil)
        #expect(request.notes["Apartment/Internet & Phone"] != nil)
        #expect(request.notes["Apartment/Insurance"] != nil)
        #expect(request.notes["Apartment/Building"] != nil)
        #expect(request.notes["Car/Insurance"] != nil)
        #expect(request.notes["Car/Repairs & Service"] == nil)
    }

    // MARK: Inside a folder the doors reached

    func choices(_ request: ReadingRequest) -> [String] {
        guard case .object(let schema) = request.schema, case .object(let properties) = schema["properties"],
              case .object(let folder) = properties["suggestedFolder"], case .array(let values) = folder["enum"]
        else { return [] }
        return values.compactMap { if case .string(let value) = $0 { value } else { nil } }
    }

    @Test func withinAnAreaOnlyItsPlacesAndItsNewTopic() {
        let request = ReadingRequest(topics: .starter, folders: ["Apartment", "Car", "Work"], today: today, within: FolderPath(path: "car"))
        #expect(request.places.first == "Car")
        #expect(request.places.allSatisfy { $0 == "Car" || $0.hasPrefix("Car/") })
        #expect(choices(request).last == "Car/+ new topic")
        #expect(!request.systemPrompt.contains("- Apartment"))
        #expect(!request.systemPrompt.contains("+ new employer\n"))
    }

    @Test func withinAFolderWithoutTopicsOnlyThatFolder() {
        let request = ReadingRequest(
            topics: .starter, folders: ["Apartment", "Example Ventures", "Work"], today: today, within: FolderPath(path: "Example Ventures")
        )
        #expect(request.places == ["Example Ventures"])
        #expect(choices(request) == ["Example Ventures"], "No new topic: the model can't invent a subfolder there")
    }

    @Test func withinAnEmployerOnlyItsTopicsAndNoNewEmployer() {
        let request = ReadingRequest(
            topics: .starter, folders: ["Work", "Work/Norvik GmbH", "Work/Example GmbH"], today: today, within: FolderPath(path: "Work/Norvik GmbH")
        )
        #expect(request.places.first == "Work/Norvik GmbH")
        #expect(!request.places.contains("Work"))
        #expect(!request.places.contains { $0.hasPrefix("Work/Example GmbH") })
        #expect(choices(request).contains("Work/Norvik GmbH/Payroll"))
        #expect(!choices(request).contains { $0.hasSuffix(ReadingRequest.newEmployer) || $0.hasSuffix(ReadingRequest.newTopic) })
    }

    // MARK: Online reader

    static let snapshotFolders = ["Apartment", "Car", "Car/Insurance", "Work", "Work/Norvik GmbH", "Holidays", "Other"]

    static func snapshot(_ request: ReadingRequest) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes]
        return request.systemPrompt + "\n---\n" + String(decoding: try encoder.encode(request.schema), as: UTF8.self) + "\n"
    }

    /// A local reader's prompt and schema, byte for byte as before online reading read every field.
    @Test func aLocalReadersRequestIsUnchanged() throws {
        let url = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "GoldenAnswers/local request.txt")
        let request = ReadingRequest(topics: .starter, folders: Self.snapshotFolders, labels: ["Lichtwerke"], today: Day(year: 2026, month: 12, day: 19)!)
        #expect(try Self.snapshot(request) == String(contentsOf: url, encoding: .utf8))
    }

    @Test func anOnlineReaderIsAskedForEveryField() throws {
        let local = ReadingRequest(topics: .starter, folders: Self.snapshotFolders, today: today)
        let online = ReadingRequest(topics: .starter, folders: Self.snapshotFolders, today: today, readsEverything: true)
        guard case .object(let schema) = online.schema, case .array(let required) = schema["required"],
              case .object(let properties) = schema["properties"] else { Issue.record("schema shape"); return }
        let added = ["summary", "objectBy", "objectWithin", "payTo", "iban", "bic", "reference", "directDebit"]
        #expect(required.count == 23)
        #expect(added.allSatisfy { required.contains(.string($0)) && properties[$0] != nil })
        #expect(properties["iban"] == .object(["type": .string("string")]), "Empty for none, not nullable")
        #expect(properties["directDebit"] == .object(["type": .string("boolean")]))
        #expect(properties["objectWithin"] == properties["dueWithin"])
        for name in added {
            #expect(online.systemPrompt.contains("\n- \(name): "), "\(name)")
            #expect(!local.systemPrompt.contains("- \(name): "), "\(name)")
        }
        #expect(online.systemPrompt.contains("the total to pay with VAT (gross), never the net amount"))
        #expect(online.systemPrompt.contains("at most 6 words"))
        #expect(online.systemPrompt.contains("- directDebit: true when the letter says the amount is or will be taken by direct debit (Lastschrift), else false.\n- suggestedFolder:"))
        #expect(online.userMessage(text: "Brief") == local.userMessage(text: "Brief"), "The same text goes out")
    }
}
