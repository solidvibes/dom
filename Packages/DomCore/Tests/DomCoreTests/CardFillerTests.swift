@testable import DomCore
import Foundation
import Testing

struct CardFillerTests {
    let now = CardSample.now

    func insurance(_ letter: CardLetter, _ insurer: String = "Kestrel", perYear: String = "1164.00 EUR", policy: String? = "K-100") -> CardReading {
        var values = ["insurer": insurer, "costPerYear": perYear, "end": "\(letter.day.year + 1)-12-31", "noticePeriod": "1 month"]
        values["policyNumber"] = policy
        return CardReading(letter: letter, slot: "insurance", values: values)
    }

    func text(_ card: Card, _ slot: String, _ field: String) -> String? {
        card.slot(slot)?.field(field)?.text
    }

    @Test func anEmptyFieldIsFilled() {
        let letter = CardSample.letter(1, 2025)
        let card = CardFiller.fill(CardSample.card(), with: insurance(letter), now: now)

        #expect(text(card, "insurance", "insurer") == "Kestrel")
        #expect(text(card, "insurance", "costPerYear") == "1164.00 EUR")
        #expect(card.slot("insurance")?.field("insurer")?.origin == .letter(letter))
        #expect(card.sources.slots["insurance"]?.history.isEmpty == true)
        #expect(card.sources.slots["insurance"]?.updated == now)
        #expect(card.file.text.contains("Insurer: Kestrel\nCovers:\nPolicy number: K-100\nPer year: 1164.00 EUR\n"))
    }

    @Test func aNewerLetterUpdatesAndTheOldValueGoesToHistory() {
        let old = CardSample.letter(1, 2025)
        let new = CardSample.letter(2, 2026)
        var card = CardFiller.fill(CardSample.card(), with: insurance(old), now: now)
        card = CardFiller.fill(card, with: insurance(new, perYear: "1212.00 EUR"), now: now)

        #expect(text(card, "insurance", "costPerYear") == "1212.00 EUR")
        #expect(card.slot("insurance")?.field("costPerYear")?.origin == .letter(new))
        #expect(card.slot("insurance")?.field("insurer")?.origin == .letter(new))
        #expect(card.sources.slots["insurance"]?.history == [
            .init(letter: old, fields: ["costPerYear": "1164.00 EUR", "end": "2026-12-31"]),
        ])
    }

    @Test func anOlderLetterOnlyAddsHistory() {
        let old = CardSample.letter(1, 2025)
        let new = CardSample.letter(2, 2026)
        var card = CardFiller.fill(CardSample.card(), with: insurance(new, perYear: "1212.00 EUR"), now: now)
        card = CardFiller.fill(card, with: insurance(old), now: now)

        #expect(text(card, "insurance", "costPerYear") == "1212.00 EUR")
        #expect(card.sources.slots["insurance"]?.history == [
            .init(letter: old, fields: ["costPerYear": "1164.00 EUR", "end": "2026-12-31"]),
        ])
    }

    @Test func theSameLetterAgainReplacesItsOwnValues() {
        let letter = CardSample.letter(1, 2025)
        var card = CardFiller.fill(CardSample.card(), with: insurance(letter), now: now)
        card = CardFiller.fill(card, with: insurance(letter, perYear: "1170.00 EUR"), now: now)

        #expect(text(card, "insurance", "costPerYear") == "1170.00 EUR")
        #expect(card.sources.slots["insurance"]?.history.isEmpty == true)
        #expect(card.sources.slots["insurance"]?.fields["costPerYear"]?.wrote == ["1164.00 EUR", "1170.00 EUR"])
    }

    @Test func theOwnersValueIsKeptAndTheLetterSaysIt() {
        let typed = CardSample.golf.replacingOccurrences(of: "Per year:\n", with: "Per year: 1.100,00 €\n")
        let letter = CardSample.letter(1, 2025)
        let card = CardFiller.fill(CardSample.card(typed), with: insurance(letter), now: now)

        #expect(text(card, "insurance", "costPerYear") == "1.100,00 €")
        #expect(card.slot("insurance")?.field("costPerYear")?.origin == .owner)
        #expect(card.sources.slots["insurance"]?.letterSays["costPerYear"] == .init(value: "1164.00 EUR", letter: letter))
        #expect(text(card, "insurance", "insurer") == "Kestrel")

        let used = CardFiller.useLetterValue(card, slot: "insurance", field: "costPerYear", now: now)
        #expect(text(used, "insurance", "costPerYear") == "1164.00 EUR")
        #expect(used.slot("insurance")?.field("costPerYear")?.origin == .letter(letter))
        #expect(used.sources.slots["insurance"]?.letterSays.isEmpty == true)
        #expect(used.sources.slots["insurance"]?.history == [.init(letter: nil, fields: ["costPerYear": "1.100,00 €"])])
    }

    @Test func aValueTheOwnerChangedOnTheCardIsHis() {
        let letter = CardSample.letter(1, 2025)
        var card = CardFiller.fill(CardSample.card(), with: insurance(letter), now: now)
        let line = card.slot("insurance")!.field("costPerYear")!.line
        card.file.setValue("1100.00 EUR", atLine: line)
        #expect(card.slot("insurance")?.field("costPerYear")?.origin == .owner)

        card = CardFiller.fill(card, with: insurance(CardSample.letter(2, 2026), perYear: "1212.00 EUR"), now: now)
        #expect(text(card, "insurance", "costPerYear") == "1100.00 EUR")
        #expect(card.sources.slots["insurance"]?.letterSays["costPerYear"]?.value == "1212.00 EUR")
    }

    @Test func anotherInsurerMovesTheOldContractToHistory() {
        let harbor = CardSample.letter(1, 2024)
        let kestrel = CardSample.letter(2, 2025)
        var card = CardFiller.fill(CardSample.card(), with: insurance(harbor, "Harbor", perYear: "990.00 EUR", policy: "H-77"), now: now)
        card = CardFiller.fill(card, with: CardReading(letter: kestrel, slot: "insurance", values: ["insurer": "Kestrel", "costPerYear": "1164.00 EUR"]), now: now)

        #expect(text(card, "insurance", "insurer") == "Kestrel")
        #expect(text(card, "insurance", "costPerYear") == "1164.00 EUR")
        #expect(text(card, "insurance", "policyNumber") == nil)
        #expect(text(card, "insurance", "noticePeriod") == nil)
        #expect(card.sources.slots["insurance"]?.history == [
            .init(letter: harbor, fields: ["insurer": "Harbor", "costPerYear": "990.00 EUR", "policyNumber": "H-77", "end": "2025-12-31", "noticePeriod": "1 month"]),
        ])

        // A letter from Harbor older than the switch fills nothing.
        let olderHarbor = CardSample.letter(3, 2023)
        let after = CardFiller.fill(card, with: insurance(olderHarbor, "Harbor", perYear: "950.00 EUR", policy: "H-77"), now: now)
        #expect(text(after, "insurance", "policyNumber") == nil)
        #expect(after.sources.slots["insurance"]?.history.first?.letter == olderHarbor)
    }

    @Test func anEarlierValueComesBack() {
        let old = CardSample.letter(1, 2025)
        let new = CardSample.letter(2, 2026)
        var card = CardFiller.fill(CardSample.card(), with: insurance(old), now: now)
        card = CardFiller.fill(card, with: insurance(new, perYear: "1212.00 EUR"), now: now)
        card = CardFiller.useHistory(card, slot: "insurance", entry: 0, now: now)

        #expect(text(card, "insurance", "costPerYear") == "1164.00 EUR")
        #expect(text(card, "insurance", "end") == "2026-12-31")
        #expect(card.slot("insurance")?.field("costPerYear")?.origin == .letter(old))
        #expect(card.sources.slots["insurance"]?.history == [
            .init(letter: new, fields: ["costPerYear": "1212.00 EUR", "end": "2027-12-31"]),
        ])
    }

    @Test func lettersOnOneDayAreOrderedByWhenTheyCameIn() {
        let first = CardSample.letter(9, 2025, added: 0)
        let second = CardSample.letter(1, 2025, added: 60)
        var card = CardFiller.fill(CardSample.card(), with: insurance(second, perYear: "1212.00 EUR"), now: now)
        card = CardFiller.fill(card, with: insurance(first), now: now)

        #expect(text(card, "insurance", "costPerYear") == "1212.00 EUR")
        #expect(card.sources.slots["insurance"]?.history.map(\.letter) == [first])
    }

    @Test func aLabelTheOwnerAddedIsFilledAsText() {
        let golf = CardSample.golf + "## Parking\nSpace number:\nCall the caretaker first.\n"
        let old = CardSample.letter(1, 2025)
        let new = CardSample.letter(2, 2026)
        var card = CardFiller.fill(CardSample.card(golf), with: CardReading(letter: old, slot: "own·parking", values: ["own·spacenumber": "14"]), now: now)
        card = CardFiller.fill(card, with: CardReading(letter: new, slot: "own·parking", values: ["own·spacenumber": "15"]), now: now)

        #expect(text(card, "own·parking", "own·spacenumber") == "15")
        #expect(card.sources.slots["own·parking"]?.history == [.init(letter: old, fields: ["own·spacenumber": "14"])])
        #expect(card.file.text.hasSuffix("## Parking\nSpace number: 15\nCall the caretaker first.\n"))
    }

    @Test func aRepeatableSectionIsPickedByItsIdentity() {
        let me = CardSample.card("---\ndom-card: 5f2c9e1a7b3d4e60\ndom-kind: person\n---\n# Me\n\n## Bank account\nBank:\nIBAN:\n")
        let first = CardSample.letter(1, 2025)
        var card = CardFiller.fill(me, with: CardReading(letter: first, slot: "bank", values: ["bank": "Example Bank", "iban": "DE89 3704 0044 0532 0130 00"]), now: now)
        #expect(card.slots.map(\.id) == ["bank·de89370400440532013000"])
        #expect(card.sources.slots.keys.sorted() == ["bank·de89370400440532013000"])

        card = CardFiller.fill(card, with: CardReading(letter: CardSample.letter(2, 2025), slot: "bank", values: ["bank": "Other Bank", "iban": "DE02 1203 0000 0000 2020 51"]), now: now)
        #expect(card.slots.map(\.id) == ["bank·de89370400440532013000", "bank·de02120300000000202051"])
        #expect(card.file.sections.last?.heading == "Bank account · Other Bank")
        #expect(text(card, "bank·de02120300000000202051", "bank") == "Other Bank")
    }

    @Test func anInstanceNamedForAnotherBankIsNeverFilled() {
        let me = CardSample.card("---\ndom-card: 5f2c9e1a7b3d4e60\ndom-kind: person\n---\n# Me\n\n## Bank account · Example Bank\nBank: Example Bank\nIBAN:\n")
        let letter = CardSample.letter(1, 2025)
        var card = CardFiller.fill(me, with: CardReading(letter: letter, slot: "bank", values: ["bank": "Other Bank", "iban": "DE02 1203 0000 0000 2020 51"]), now: now)
        #expect(text(card, "bank·examplebank", "iban") == nil)
        #expect(card.file.sections.last?.heading == "Bank account · Other Bank")

        card = CardFiller.fill(card, with: CardReading(letter: CardSample.letter(2, 2025), slot: "bank", values: ["bank": "Third Bank"]), now: now)
        #expect(text(card, "bank·examplebank", "bank") == "Example Bank")
        #expect(text(card, "bank·de02120300000000202051", "bank") == "Other Bank")
    }

    @Test func aValueTheOwnerTypedComesBackAsHis() {
        let old = CardSample.letter(1, 2025)
        let new = CardSample.letter(2, 2026)
        let typed = CardSample.golf.replacingOccurrences(of: "Per year:\n", with: "Per year: 1000.00 EUR\n")
        var card = CardFiller.fill(CardSample.card(typed), with: insurance(old), now: now)
        card = CardFiller.useLetterValue(card, slot: "insurance", field: "costPerYear", now: now)
        #expect(text(card, "insurance", "costPerYear") == "1164.00 EUR")

        card = CardFiller.useHistory(card, slot: "insurance", entry: 0, now: now)
        #expect(text(card, "insurance", "costPerYear") == "1000.00 EUR")
        #expect(card.slot("insurance")?.field("costPerYear")?.origin == .owner)

        card = CardFiller.fill(card, with: insurance(new, perYear: "1212.00 EUR"), now: now)
        #expect(text(card, "insurance", "costPerYear") == "1000.00 EUR")
    }

    @Test func anEarlierValueForALabelNoLongerOnTheCardStaysInHistory() {
        let old = CardSample.letter(1, 2025)
        let new = CardSample.letter(2, 2026)
        var card = CardFiller.fill(CardSample.card(), with: insurance(old), now: now)
        card = CardFiller.fill(card, with: insurance(new, perYear: "1212.00 EUR"), now: now)
        card.sources.slots["insurance"]?.history[0].fields["own·colour"] = "red"
        card = CardFiller.useHistory(card, slot: "insurance", entry: 0, now: now)

        #expect(text(card, "insurance", "costPerYear") == "1164.00 EUR")
        #expect(card.sources.slots["insurance"]?.history.contains { $0.letter == old && $0.fields == ["own·colour": "red"] } == true)
    }

    // MARK: Which card

    @Test func anIdentityMatchNeverAsks() {
        let golf = CardSample.card()
        let letter = CardSample.letter(1, 2025)
        let spelled = CardReading(letter: letter, slot: "insurance", values: [:], identity: ["plate": "k ab-1234"])
        #expect(CardFiller.decide(pick: .new, reading: spelled, kind: .car, cards: [golf]) == .fill(golf.id))
        #expect(CardFiller.decide(pick: .none, reading: spelled, kind: .car, cards: [golf]) == .nothing)

        let unknown = CardReading(letter: letter, slot: "insurance", values: ["insurer": "Kestrel"], identity: ["makeAndModel": "BMW 320d", "plate": "B-CD 567"])
        let question = CardQuestion(kind: .car, title: "BMW 320d · B-CD 567", slot: "insurance", identity: unknown.identity, values: unknown.values)
        #expect(CardFiller.decide(pick: .new, reading: unknown, kind: .car, cards: [golf]) == .ask(question))
        var picked = question
        picked.picked = golf.id
        #expect(CardFiller.decide(pick: .card(golf.id), reading: unknown, kind: .car, cards: [golf]) == .ask(picked))

        let noIdentity = CardReading(letter: letter, slot: "insurance", values: ["insurer": "Kestrel"])
        #expect(CardFiller.decide(pick: .new, reading: noIdentity, kind: .car, cards: [golf]) == .fill(golf.id))
        #expect(CardFiller.decide(pick: .new, reading: noIdentity, kind: .car, cards: []) == .nothing)
        #expect(CardFiller.decide(pick: .card(golf.id), reading: noIdentity, kind: .car, cards: [golf]) == .fill(golf.id))
    }

    @Test func aWaitingQuestionIsAppliedOnceACardMatches() {
        let question = CardQuestion(kind: .car, title: "BMW 320d · B-CD 567", slot: "insurance", identity: ["plate": "B-CD 567"], values: [:])
        let other = CardQuestion(kind: .car, title: "BMW 320d · B CD 567", slot: "tuv", identity: ["plate": "b cd 567"], values: [:])
        #expect(question.group == other.group)
        #expect(CardFiller.card(matching: question, in: [CardSample.card()]) == nil)

        let bmw = CardSample.card(CardSample.golf.replacingOccurrences(of: "K-AB 1234", with: "B CD-567"), path: "Car/BMW.md")
        #expect(CardFiller.card(matching: question, in: [CardSample.card(), bmw])?.path == "Car/BMW.md")
    }

    @Test func aCompanyFolderMakesItsFirstCardAndNeverAsks() {
        let reading = CardReading(letter: CardSample.letter(1, 2025), slot: "insurance", values: ["insurer": "Kestrel"])
        #expect(CardFiller.decide(pick: .new, reading: reading, kind: .company, cards: [], companyTitle: "Example Ventures") == .makeFirst("Example Ventures"))
        #expect(CardFiller.decide(pick: .none, reading: reading, kind: .company, cards: [], companyTitle: "Example Ventures") == .nothing)

        let card = CardSample.card("---\ndom-card: 5f2c9e1a7b3d4e60\ndom-kind: company\n---\n# Example Ventures\n\n## Insurance\nInsurer:\n", path: "Example Ventures/Example Ventures.md")
        #expect(CardFiller.decide(pick: .new, reading: reading, kind: .company, cards: [card], companyTitle: "Example Ventures") == .fill(card.id))
        #expect(CardFiller.decide(pick: .card(card.id), reading: reading, kind: .company, cards: [card]) == .fill(card.id))
    }

    @Test func aSecondPersonAsksAndItsMeFillsMesName() {
        let anna = CardReading(letter: CardSample.letter(1, 2025), slot: "health", values: ["insurer": "Kestrel"], identity: ["name": "Anna Example"])
        #expect(CardFiller.decide(pick: .new, reading: anna, kind: .person, cards: []) == .makeFirst(CardKind.meTitle))

        let me = CardSample.card("---\ndom-card: 5f2c9e1a7b3d4e60\ndom-kind: person\n---\n# Me\n\n## Person\nName:\n\n## Health insurance\nInsurer:\n", path: "Health/Me.md")
        guard case .ask(let question) = CardFiller.decide(pick: .new, reading: anna, kind: .person, cards: [me]) else {
            Issue.record("Expected a question")
            return
        }
        #expect(question.title == "Anna Example")
        #expect(question.kind.noun == "person")

        let filled = CardFiller.fill(me, with: question.reading(for: anna.letter), now: now)
        #expect(text(filled, "person", "name") == "Anna Example")
        #expect(text(filled, "health", "insurer") == "Kestrel")
        #expect(CardFiller.decide(pick: .new, reading: anna, kind: .person, cards: [filled]) == .fill(me.id))
    }

    @Test func fiveYearsOfOneCarsInsuranceMakeOneSlot() {
        let golf = CardSample.card()
        let letters: [(year: Int, car: String, plate: String, insurer: String, perYear: String)] = [
            (2022, "VW Golf", "K-AB 1234", "Kestrel", "1010.00 EUR"),
            (2023, "Volkswagen Golf 1.5", "K AB 1234", "KESTREL Allgemeine Versicherung AG", "1050.00 EUR"),
            (2024, "Golf", "KAB1234", "Kestrel Versicherung", "1100.00 EUR"),
            (2025, "VW Golf TSI", "k-ab-1234", "Kestrel AG", "1164.00 EUR"),
            (2026, "VW GOLF", "K-AB1234", "Kestrel", "1212.00 EUR"),
        ]
        var card = golf
        for index in [2, 0, 4, 1, 3] {
            let letter = letters[index]
            let reading = CardReading(
                letter: CardSample.letter(index + 1, letter.year), slot: "insurance",
                values: ["insurer": letter.insurer, "costPerYear": letter.perYear, "covers": "liability, comprehensive"],
                identity: ["makeAndModel": letter.car, "plate": letter.plate]
            )
            #expect(CardFiller.decide(pick: .new, reading: reading, kind: .car, cards: [card]) == .fill(golf.id))
            card = CardFiller.fill(card, with: reading, now: now)
        }

        #expect(card.slots.count == 3)
        #expect(text(card, "insurance", "insurer") == "Kestrel")
        #expect(text(card, "insurance", "costPerYear") == "1212.00 EUR")
        #expect(card.sources.slots["insurance"]?.history.map(\.letter?.day.year) == [2022, 2023, 2024, 2025])
        #expect(text(card, "vehicle", "plate") == "K-AB 1234")
        #expect(card.sources.slots["vehicle"]?.letterSays["plate"] == nil)
        #expect(card.sources.slots["vehicle"]?.letterSays["makeAndModel"]?.value == "VW GOLF")
    }
}
