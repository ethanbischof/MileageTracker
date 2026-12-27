import Foundation
import SwiftData

/// A plain copy of one day's data, used for totals and exports.
struct DayLog: Sendable {
    struct Entry: Sendable {
        var date: Date
        var latitude: Double
        var longitude: Double
        var meters: Double
        var method: String
        /// Line to draw for this leg, as [lat, lon, lat, lon, ...].
        var path: [Double]
        /// Set only where the car stopped, or where tracking started or ended.
        var stop: Stop?
        /// The rate for this leg's trip, if it isn't the default.
        var customCents: Double?
    }

    struct Stop: Sendable {
        var arrived: Date?
        var left: Date?
        var address: String

        var times: String {
            let arrived = arrived?.formatted(date: .omitted, time: .shortened)
            let left = left?.formatted(date: .omitted, time: .shortened)
            return switch (arrived, left) {
            case let (arrived?, left?): "\(arrived) – \(left)"
            case let (arrived?, nil): "Arrived \(arrived)"
            case let (nil, left?): "Left \(left)"
            case (nil, nil): ""
            }
        }
    }

    var day: Date
    var entries: [Entry]

    var meters: Double { entries.reduce(0) { $0 + $1.meters } }
    var miles: Double { Self.miles(meters) }
    var stops: [Stop] { entries.compactMap(\.stop) }

    /// The drive from one stop to the next, or up to now.
    struct Trip: Identifiable, Sendable {
        var from: Stop?
        var to: Stop?
        var start: Date
        var legs: [Entry]

        var id: Date { legs[0].date }
        var meters: Double { legs.reduce(0) { $0 + $1.meters } }
        var customCents: Double? { legs.last?.customCents }

        var times: String {
            let start = (from?.left ?? start).formatted(date: .omitted, time: .shortened)
            guard let to else { return "Since \(start)" }
            return "\(start) – \((to.arrived ?? legs.last!.date).formatted(date: .omitted, time: .shortened))"
        }

        func contains(_ date: Date) -> Bool { legs.contains { $0.date == date } }
    }

    var trips: [Trip] {
        var trips: [Trip] = []
        var from: Stop?
        var isOpen = false
        var previous: Date?
        for entry in entries {
            if entry.method == Waypoint.Leg.start.rawValue {
                isOpen = false
            } else if isOpen {
                trips[trips.count - 1].legs.append(entry)
                trips[trips.count - 1].to = entry.stop
            } else {
                trips.append(Trip(from: from, to: entry.stop, start: previous ?? entry.date, legs: [entry]))
                isOpen = true
            }
            if entry.stop != nil {
                from = entry.stop
                isOpen = false
            }
            previous = entry.date
        }
        return trips
    }

    /// The trip that is still going on, if there is one.
    var openTrip: Trip? { trips.last.flatMap { $0.to == nil ? $0 : nil } }

    /// Text such as "12.3 mi".
    static func distance(_ meters: Double) -> String {
        miles(meters).formatted(.number.precision(.fractionLength(1))) + " mi"
    }

    static func miles(_ meters: Double) -> Double { meters / 1609.344 }

    static func format(_ date: Date, _ pattern: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }
}

extension DayLog {
    /// Takes all of a day's waypoints in order, and leaves out the trimmed ones.
    init(day: Date, waypoints: [Waypoint]) {
        let next = waypoints.dropFirst().map(Optional.some) + [nil]
        self.init(day: day, entries: zip(waypoints, next).filter { !$0.0.isTrimmed }.map { $0.entry(before: $1) })
    }
}

extension Waypoint {
    static func during(_ period: Period) -> FetchDescriptor<Waypoint> {
        let start = period.interval.start
        let end = period.interval.end
        return FetchDescriptor(predicate: #Predicate { $0.date >= start && $0.date < end },
                               sortBy: [SortDescriptor(\.date)])
    }

    func entry(before next: Waypoint?) -> DayLog.Entry {
        var stop: DayLog.Stop?
        let isEnd = endsRoute(before: next)
        if isStop(before: next) {
            stop = DayLog.Stop(
                // A drive's first stop has no arrival and its last has no departure.
                arrived: startsRoute && (departure != nil || next != nil) && !isEnd ? nil : arrival,
                left: isEnd ? nil : departure ?? next?.date,
                address: address ?? ""
            )
        }
        if isLegTrimmed {
            // The route starts here, so there is no drive to measure or draw.
            return DayLog.Entry(
                date: date, latitude: latitude, longitude: longitude, meters: 0, method: Leg.start.rawValue,
                path: [latitude, longitude, latitude, longitude], stop: stop
            )
        }
        return DayLog.Entry(
            date: date, latitude: latitude, longitude: longitude, meters: meters, method: legRaw,
            path: path.isEmpty ? [fromLatitude, fromLongitude, latitude, longitude] : path, stop: stop,
            customCents: customCents
        )
    }
}

/// These expect waypoints sorted by date. Each day stands on its own, so a stop
/// is the same whether its day or its whole month is shown.
extension [Waypoint] {
    var dayLogs: [DayLog] {
        days.map { day in
            DayLog(day: day[0].date, waypoints: day)
        }
    }

    var stops: [Waypoint] {
        days.flatMap { $0.withNext.filter { !$0.isTrimmed && $0.isStop(before: $1) }.map(\.0) }
    }

    var metersByDay: [Date: Double] {
        reduce(into: [:]) { $0[Calendar.current.startOfDay(for: $1.date), default: 0] += $1.countedMeters }
    }

    private var days: [[Waypoint]] {
        Dictionary(grouping: self) { Calendar.current.startOfDay(for: $0.date) }
            .sorted { $0.key < $1.key }.map(\.value)
    }

    private var withNext: [(Waypoint, Waypoint?)] {
        Array<(Waypoint, Waypoint?)>(zip(self, dropFirst().map(Optional.some) + [nil]))
    }
}
