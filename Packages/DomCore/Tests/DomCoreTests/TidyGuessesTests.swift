@testable import DomCore
import Foundation
import Testing

struct TidyGuessesTests {
    let id = DocumentID(hex: String(repeating: "ab", count: 32))!
    let other = DocumentID(hex: String(repeating: "cd", count: 32))!

    @Test func aWrittenFileReadsBack() throws {
        let f = try DomFixture()
        var guesses = TidyGuesses()
        guesses[id] = TidyGuess(folder: "Car/Kestrel", topic: "Insurance", list: "0123456789abcdef")
        guesses[other] = TidyGuess(folder: "Car/ADAC", topic: nil, list: "0123456789abcdef")
        try guesses.write(in: f.folder)
        #expect(TidyGuesses.read(in: f.folder) == guesses)
    }

    @Test func theFileHoldsSchemaAndGuessesWithNullForNoTopic() throws {
        let f = try DomFixture()
        var guesses = TidyGuesses()
        guesses[id] = TidyGuess(folder: "Car/ADAC", topic: nil, list: "h")
        try guesses.write(in: f.folder)
        let text = try String(contentsOf: f.folder.tidyURL, encoding: .utf8)
        #expect(text.contains(#""schema" : 1"#))
        #expect(text.contains(#""topic" : null"#))
        #expect(text.contains(#""folder" : "Car\/ADAC""#) == false, "Slashes aren't escaped")
    }

    @Test func missingBrokenAndNewerFilesReadAsNoGuesses() throws {
        let f = try DomFixture()
        #expect(TidyGuesses.read(in: f.folder).isEmpty)
        try FileManager.default.createDirectory(at: f.folder.dataFolder, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: f.folder.tidyURL)
        #expect(TidyGuesses.read(in: f.folder).isEmpty)
        try Data(#"{"schema": 2, "guesses": {}}"#.utf8).write(to: f.folder.tidyURL)
        #expect(TidyGuesses.read(in: f.folder).isEmpty)
        try Data(#"{"schema": 1, "guesses": {"not-an-id": {"folder": "Car/X", "topic": null, "list": "h"}}}"#.utf8).write(to: f.folder.tidyURL)
        #expect(TidyGuesses.read(in: f.folder).isEmpty)
    }

    @Test func theListHashIgnoresOrderAndCase() {
        #expect(TidyGuesses.listHash(["Insurance", "Fines"]) == TidyGuesses.listHash(["fines", "INSURANCE"]))
        #expect(TidyGuesses.listHash(["Insurance"]) != TidyGuesses.listHash(["Insurance", "Fines"]))
    }

    @Test func ruleGuessesReadBackWithNullsAndAreLeftOutWhenNone() throws {
        let f = try DomFixture()
        var guesses = TidyGuesses()
        guesses[id] = TidyGuess(folder: "Car/ADAC", topic: nil, list: "h")
        try guesses.write(in: f.folder)
        #expect(try String(contentsOf: f.folder.tidyURL, encoding: .utf8).contains("ruleGuesses") == false)

        guesses[rule: other] = RuleGuess(folder: "Bank & Tax/Tax", rules: "r", list: "l", addressee: nil, to: nil)
        guesses[rule: id] = RuleGuess(folder: "Car/ADAC", rules: "r", list: "l", addressee: "Muster Atelier", to: "Muster Atelier/Tax")
        try guesses.write(in: f.folder)
        let text = try String(contentsOf: f.folder.tidyURL, encoding: .utf8)
        #expect(text.contains(#""addressee" : null"#))
        #expect(text.contains(#""to" : null"#))
        #expect(TidyGuesses.read(in: f.folder) == guesses)
    }
}

