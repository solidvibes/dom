import Foundation

/// The start of a letter's text, where the sender and the addressee are: where a rule's name counts before the Mac
/// reads the letter (`FirstSort`).
public enum LetterHead {
    public static let length = 1500

    public static func head(of text: String) -> String {
        String(text.prefix(length))
    }
}
