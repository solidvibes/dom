import Foundation

public struct Flight: Equatable, Sendable {
    public struct Route: Equatable, Sendable {
        public var from: String
        public var to: String

        public init(from: String, to: String) {
            self.from = from
            self.to = to
        }
    }

    public var route: Route?
    public var number: String?
    public var bookingCode: String?

    public init(route: Route? = nil, number: String? = nil, bookingCode: String? = nil) {
        self.route = route
        self.number = number
        self.bookingCode = bookingCode
    }
}

/// Finds a flight in an event's text. Parts that are not written there stay `nil`; nothing is guessed.
public enum FlightParser {
    // Immutable values, never reassigned.
    nonisolated(unsafe) private static let keyword = #/\b(?:flight|flug)\b/#.ignoresCase()
    nonisolated(unsafe) private static let routePair = #/\b([A-Z]{3})\s?[–—→>\-]+\s?([A-Z]{3})\b/#
    nonisolated(unsafe) private static let flightNumber = #/\b([A-Z0-9]{2}\s?\d{1,4})\b/#
    nonisolated(unsafe) private static let booking = #/(?i:booking|confirmation|reservation|pnr|buchungs\w*)(?i:\s+(?:code|reference|ref|number|no|nummer|referenz))?[\s:#.\-]*([A-Z0-9]{5,8})\b/#

    /// A flight when the text has the word "Flight" or "Flug", or an airport pair like SFO–JFK.
    public static func parse(title: String, location: String? = nil, notes: String? = nil) -> Flight? {
        let texts = [title, location, notes].compactMap { $0 }
        let hasKeyword = title.firstMatch(of: keyword) != nil
        let route = texts.lazy.compactMap { text in
            text.firstMatch(of: routePair).map { Flight.Route(from: String($0.1), to: String($0.2)) }
        }.first
        guard hasKeyword || route != nil else { return nil }
        let number = texts.lazy.compactMap { text in
            text.matches(of: flightNumber).map { String($0.1) }.first { $0.contains { $0.isLetter } }
        }.first
        let code = notes.flatMap { $0.firstMatch(of: booking).map { String($0.1) } }
        return Flight(route: route, number: number.map { $0.filter { !$0.isWhitespace } }, bookingCode: code)
    }
}
