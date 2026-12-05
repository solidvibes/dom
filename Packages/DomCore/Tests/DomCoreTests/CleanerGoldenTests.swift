import DomCore
import Foundation
import Testing

/// Made-up letters, each with the exact cleaned text expected, the values that must never survive, and what Dom knows.
struct CleanerGoldenTests {
    static let folder = Bundle.module.url(forResource: "CleanerLetters", withExtension: nil)!
    static let letters = [
        "insurance-de", "tax-office-de", "health-insurer-de", "dunning-de", "bank-de", "energy-de", "court-de", "english", "hard-cases-de",
    ]

    static func read(_ name: String) throws -> String {
        try String(contentsOf: folder.appending(path: name), encoding: .utf8)
    }

    static func cleaned(_ letter: String) throws -> (text: String, cleaned: CleanedLetter) {
        let text = try read("\(letter).txt")
        let known = try JSONDecoder().decode(KnownDetails.self, from: Data(try read("\(letter).known.json").utf8))
        return (text, LetterCleaner.clean(text, known: known))
    }

    @Test(arguments: letters) func cleansToTheExpectedText(letter: String) throws {
        #expect(try Self.cleaned(letter).cleaned.text == Self.read("\(letter).cleaned.txt"))
    }

    @Test(arguments: letters) func noSecretSurvives(letter: String) throws {
        let output = try Self.cleaned(letter).cleaned.text
        let secrets = try Self.read("\(letter).secrets").split(whereSeparator: \.isNewline).map(String.init)
        #expect(!secrets.isEmpty)
        for secret in secrets {
            #expect(!output.contains(secret), "line \(secrets.firstIndex(of: secret)! + 1) of \(letter).secrets")
        }
    }

    @Test(arguments: letters) func restoresTheLetter(letter: String) throws {
        let (text, cleaned) = try Self.cleaned(letter)
        #expect(cleaned.restore(cleaned.text) == text)
    }
}
