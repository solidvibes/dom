import Foundation

/// The small, pure maths behind the Mac's Week and Month grids.
public enum CalendarLayout {
    /// How an all-day event's bar sits in one day's cell.
    public struct BarSegment: Equatable, Sendable {
        public var continuesBefore: Bool
        public var continuesAfter: Bool
        /// The title shows on the first day and on the first day of each week row.
        public var showsTitle: Bool

        public init(continuesBefore: Bool, continuesAfter: Bool, showsTitle: Bool) {
            self.continuesBefore = continuesBefore
            self.continuesAfter = continuesAfter
            self.showsTitle = showsTitle
        }
    }

    public static func segment(of event: CalendarEvent, on day: Day, rowStart: Day, calendar: Calendar) -> BarSegment {
        let covered = UpcomingDays.coveredDays(of: event, calendar: calendar)
        let continuesBefore = day > covered.lowerBound
        return BarSegment(
            continuesBefore: continuesBefore, continuesAfter: day < covered.upperBound,
            showsTitle: !continuesBefore || day == rowStart
        )
    }

    /// Minutes since midnight on the wall clock (hour × 60 + minute), clamped to 0…1440 for `day`. By wall clock, so a day
    /// with a clock change still lines up with its hour labels.
    public static func minutes(of date: Date, on day: Day, calendar: Calendar) -> Int {
        if date <= day.start(in: calendar) { return 0 }
        if date >= day.adding(days: 1).start(in: calendar) { return 1440 }
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    /// Side-by-side lanes for blocks that overlap, in the order given. A cluster is a run of overlapping blocks; each block
    /// takes the first free lane and `count` is how many lanes its cluster needs.
    public static func lanes(_ spans: [(start: Int, end: Int)]) -> [(lane: Int, count: Int)] {
        let order = spans.indices.sorted {
            (spans[$0].start, spans[$1].end, $0) < (spans[$1].start, spans[$0].end, $1)
        }
        var result = [(lane: Int, count: Int)](repeating: (0, 1), count: spans.count)
        var cluster: [Int] = []
        var laneEnds: [Int] = []
        var clusterEnd = Int.min

        func close() {
            for index in cluster { result[index].count = laneEnds.count }
            cluster = []
            laneEnds = []
        }

        for index in order {
            let span = spans[index]
            if span.start >= clusterEnd { close() }
            let lane = laneEnds.firstIndex { $0 <= span.start } ?? laneEnds.count
            if lane == laneEnds.count { laneEnds.append(span.end) } else { laneEnds[lane] = span.end }
            result[index].lane = lane
            cluster.append(index)
            clusterEnd = cluster.count == 1 ? span.end : max(clusterEnd, span.end)
        }
        close()
        return result
    }
}
