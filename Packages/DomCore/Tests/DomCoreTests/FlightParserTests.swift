import DomCore
import Testing

struct FlightParserTests {
    @Test func keywordWithNumberInBrackets() throws {
        let flight = try #require(FlightParser.parse(title: "Flight to New York (UA 1702)"))
        #expect(flight == Flight(route: nil, number: "UA1702", bookingCode: nil))
    }

    @Test func numberAndAirportPair() throws {
        let flight = try #require(FlightParser.parse(title: "UA1702 SFO–JFK"))
        #expect(flight.route == Flight.Route(from: "SFO", to: "JFK"))
        #expect(flight.number == "UA1702")
    }

    @Test func germanKeywordAloneGivesNothingElse() throws {
        let flight = try #require(FlightParser.parse(title: "Flug nach New York"))
        #expect(flight == Flight(route: nil, number: nil, bookingCode: nil))
    }

    @Test func pairWithAnyDash() throws {
        for title in ["SFO-JFK", "SFO > JFK", "SFO→JFK", "SFO — JFK"] {
            #expect(FlightParser.parse(title: title)?.route == Flight.Route(from: "SFO", to: "JFK"))
        }
    }

    @Test func partsComeFromLocationAndNotes() throws {
        let flight = try #require(FlightParser.parse(
            title: "Trip to New York", location: "SFO–JFK",
            notes: "Flight UA 1702\nBooking reference: ABC123\nSeat 12A"
        ))
        #expect(flight.route == Flight.Route(from: "SFO", to: "JFK"))
        #expect(flight.number == "UA1702")
        #expect(flight.bookingCode == "ABC123")
    }

    @Test func bookingCodeLabels() {
        #expect(FlightParser.parse(title: "Flight", notes: "Buchungscode: XYZ789")?.bookingCode == "XYZ789")
        #expect(FlightParser.parse(title: "Flight", notes: "PNR QWERTY")?.bookingCode == "QWERTY")
        #expect(FlightParser.parse(title: "Flight", notes: "Booking confirmation: ABC123")?.bookingCode == "ABC123")
        #expect(FlightParser.parse(title: "Flight", notes: "booking made online")?.bookingCode == nil)
    }

    @Test func notFlights() {
        for title in ["A4 2024", "Seat 12A", "Room B2 101", "Meeting LH 12", "Dentist", "Flights of stairs"] {
            #expect(FlightParser.parse(title: title) == nil, "\(title)")
        }
    }

    @Test func numberNeedsALetter() throws {
        let flight = try #require(FlightParser.parse(title: "Flight 2024 to New York"))
        #expect(flight.number == nil)
    }
}
