import Foundation

/// `.dom/text/<id>.second.json`: the second reading of a letter, made in the same read as its saved text and only
/// read by `TextFindings`. Never given to the model.
public struct SecondReading: Codable, Equatable, Sendable {
    /// The other reading of the pages with their own text: Vision's, or the own text where it was broken.
    public var vision: String
    /// Vision's runner-up readings of the lines holding a digit, on pages without their own text.
    public var runnerUps: [String]

    public init(vision: String = "", runnerUps: [String] = []) {
        self.vision = vision
        self.runnerUps = runnerUps
    }

    enum CodingKeys: String, CodingKey {
        case vision, runnerUps
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        vision = (try? container.decodeIfPresent(String.self, forKey: .vision)) ?? ""
        runnerUps = (try? container.decodeIfPresent([String].self, forKey: .runnerUps)) ?? []
    }
}
