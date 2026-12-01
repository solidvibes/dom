import DomCore
import DomSorting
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
        #expect(request.systemPrompt.contains("Always pick the most specific folder: a topic, never just an area or an employer."))
        #expect(request.systemPrompt.contains("the sender is added for you"))
    }

    @Test func schemaRequiresEveryFieldAndListsOnlyLeafPlaces() throws {
        guard case .object(let schema) = request.schema,
              case .array(let required) = schema["required"],
              case .object(let properties) = schema["properties"],
              case .object(let folder) = properties["suggestedFolder"]
        else { Issue.record("schema shape"); return }
        #expect(required.count == 14)
        #expect(required.contains(.string("payment")))
        #expect(required.contains(.string("addressee")))
        #expect(properties["addressee"] == .object(["type": .array([.string("string"), .string("null")])]))
        #expect(request.systemPrompt.contains("- addressee: who the letter is addressed to, from the address block"))
        #expect(required.contains(.string("keepTrack")))
        #expect(properties["keepTrack"] == .object(["type": .string("string"), "enum": .array(
            ["vehicle", "lease", "insurance", "contract", "checkDue", "expires", "none"].map(JSONValue.string)
        )]))
        #expect(request.systemPrompt.contains("Payslips, bills, bank statements and tax letters are none"))
        let apartment = ["Apartment/Rent", "Apartment/Energy", "Apartment/Internet & Phone", "Apartment/Insurance", "Apartment/Building"]
        #expect(folder["enum"] == .array((apartment + ["Apartment/+ new topic", "Holidays", "Other"]).map(JSONValue.string)))
        #expect(properties["newSubfolder"] == .object(["type": .array([.string("string"), .string("null")])]))
        #expect(properties["payment"] == .object(["type": .string("string"), "enum": .array([.string("toPay"), .string("paid"), .string("none")])]))
        guard case .object(let labels) = properties["labels"] else { Issue.record("labels shape"); return }
        #expect(labels["maxItems"] == .integer(3))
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

    @Test func promptAsksToReuseLabelsInUseAndKeepsLabelsApartFromFolders() {
        let labels = (1...50).map { "Label \($0)" }
        let request = ReadingRequest(topics: .starter, folders: ["Work", "Work/Norvik GmbH"], labels: labels, today: today)
        #expect(request.labels.count == ReadingRequest.maxLabels)
        #expect(request.systemPrompt.contains("- Work/Norvik GmbH: an employer"))
        #expect(request.systemPrompt.contains("- newSubfolder: when suggestedFolder ends in"))
        #expect(request.systemPrompt.contains("- Work/+ new employer\n"))
        #expect(request.systemPrompt.contains("Don't repeat the folder's names as labels."))
        #expect(request.systemPrompt.contains("Reuse a label from this list when one fits: Label 1, "))
        #expect(!request.systemPrompt.contains("Label 41"))
        #expect(!self.request.systemPrompt.contains("Reuse a label"))
    }

    @Test func textIsCapped() {
        let message = request.userMessage(text: String(repeating: "a", count: 20_000))
        #expect(message.filter { $0 == "a" }.count == ReadingRequest.maxCharacters)
    }
}
