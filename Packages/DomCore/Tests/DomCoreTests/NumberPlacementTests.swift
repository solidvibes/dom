@testable import DomCore
import Foundation
import Testing

struct NumberPlacementTests {
    typealias Sample = NumberSample

    let paths = ["Car", "Car/Insurance", "Apartment", "Apartment/Energy", "Bank & Tax", "Health", "Work", "Work/Norvik GmbH", "Work/Norvik GmbH/Payroll"]

    func placement(_ topics: TopicList = .starter) -> FolderPlacement {
        FolderPlacement(folderPaths: paths, topics: topics)
    }

    func home(_ sections: [String]) -> Card {
        Sample.card(Sample.flat, .home, "Flat Lindenstraße", top: "Apartment", sections: sections)
    }

    @Test func theTableMapsSectionsToTopics() {
        for key in ["insurance", "homeContents", "extraHealth", "liability", "legal", "breakdown", "health"] {
            #expect(NumberPlacement.topic(forSection: key) == "Insurance", "\(key)")
        }
        #expect(NumberPlacement.topic(forSection: "electricity") == "Energy")
        #expect(NumberPlacement.topic(forSection: "heating") == "Energy")
        #expect(NumberPlacement.topic(forSection: "internet") == "Internet & Phone")
        #expect(NumberPlacement.topic(forSection: "phone") == "Internet & Phone")
        #expect(NumberPlacement.topic(forSection: "financing") == "Purchase & Leasing")
        #expect(NumberPlacement.topic(forSection: "broadcasting") == nil)
        #expect(NumberPlacement.topic(forSection: "workPension") == nil)
        #expect(NumberPlacement.topic(forSection: "tax") == nil)
    }

    @Test func everySectionWithANumberFieldIsInTheTableOrHasNone() {
        let none: Set = ["broadcasting", "workPension", "tax", "pension"]
        for section in CardSections.all where section.numberField != nil {
            #expect((NumberPlacement.topic(forSection: section.key) == nil) == none.contains(section.key), "\(section.key)")
        }
    }

    @Test func aFolderIsTheCardsTopFolderThenTheTopic() {
        let card = home(["homeContents", "electricity", "broadcasting"])
        #expect(NumberPlacement.folder(card: card, slot: "homeContents", placement: placement())?.path == "Apartment/Insurance")
        #expect(NumberPlacement.folder(card: card, slot: "electricity", placement: placement())?.path == "Apartment/Energy")
        #expect(NumberPlacement.folder(card: card, slot: "broadcasting", placement: placement())?.path == "Apartment")
        #expect(NumberPlacement.folder(card: card, slot: "unknown", placement: placement())?.path == "Apartment")
    }

    @Test func aTopicNotListedAndNotRemovedIsANewTopicSuggestion() {
        let card = Sample.card(Sample.golf, .car, "VW Golf", top: "Car", sections: ["financing"])
        let sorted = placement()
        let folder = NumberPlacement.folder(card: card, slot: "financing", placement: sorted)
        #expect(folder?.path == "Car/Purchase & Leasing")
        #expect(sorted.place(folder!).isNew == false, "Purchase & Leasing is listed for Car")
        let unlisted = Sample.card(Sample.flat, .home, "Flat", top: "Apartment", sections: ["financing"])
        let new = NumberPlacement.folder(card: unlisted, slot: "financing", placement: sorted)
        #expect(new?.path == "Apartment/Purchase & Leasing")
        #expect(sorted.place(new!).isNew)
    }

    @Test func aRemovedTopicFallsBackToTheBaseFolder() {
        var topics = TopicList.starter
        _ = topics.removeTopic("Insurance", from: "Apartment", at: Sample.now)
        let card = home(["homeContents", "electricity"])
        #expect(NumberPlacement.folder(card: card, slot: "homeContents", placement: placement(topics))?.path == "Apartment")
        #expect(NumberPlacement.folder(card: card, slot: "electricity", placement: placement(topics))?.path == "Apartment/Energy")
    }

    @Test func theSpellingIsAsOnDisk() {
        let disk = FolderPlacement(folderPaths: ["Apartment", "Apartment/INSURANCE"], topics: .starter)
        #expect(NumberPlacement.folder(card: home(["homeContents"]), slot: "homeContents", placement: disk)?.path == "Apartment/INSURANCE")
    }

    @Test func anEmployerCardsBaseIsItsFolderUnderWork() {
        let norvik = Sample.card(Sample.golf, .employer, "norvik gmbh", top: "Work", sections: ["job", "workPension"])
        #expect(NumberPlacement.folder(card: norvik, slot: "workPension", placement: placement())?.path == "Work/Norvik GmbH")
        let unknown = Sample.card(Sample.golf, .employer, "Kestrel AG", top: "Work", sections: ["job", "workPension"])
        #expect(NumberPlacement.folder(card: unknown, slot: "workPension", placement: placement())?.path == "Work")
    }

    @Test func labelsAreSectionThingAndCompany() {
        let golf = Sample.card(Sample.golf, .car, "VW Golf · M-AB 1234", top: "Car", sections: ["insurance"])
        #expect(NumberPlacement.labels(card: golf, slot: "insurance", company: "Kestrel", folders: paths) == ["Insurance", "VW Golf", "Kestrel"])
    }

    @Test func theMeCardHasNoThing() {
        let me = Sample.card(Sample.golf, .person, "Me", top: "Bank & Tax", sections: ["liability"])
        #expect(NumberPlacement.labels(card: me, slot: "liability", company: "Kestrel", folders: paths) == ["Personal liability insurance", "Kestrel"])
    }

    @Test func fourWordHeadingsDuplicatesAndBrokenLabelsAreHandled() {
        let me = Sample.card(Sample.golf, .person, "Me", top: "Health", sections: ["extraHealth"])
        #expect(NumberPlacement.labels(card: me, slot: "extraHealth", company: "Kestrel", folders: paths) == ["Extra or dental insurance", "Kestrel"])
        let flat = home(["homeContents"])
        #expect(NumberPlacement.labels(card: flat, slot: "homeContents", company: "flat lindenstraße", folders: paths) == ["Home contents insurance", "Flat Lindenstraße"])
        #expect(NumberPlacement.labels(card: flat, slot: "homeContents", company: "Apartment", folders: paths) == ["Home contents insurance", "Flat Lindenstraße"], "A folder's name is never a label")
        #expect(NumberPlacement.labels(card: flat, slot: "homeContents", company: nil, folders: paths).count == 2)
    }
}
