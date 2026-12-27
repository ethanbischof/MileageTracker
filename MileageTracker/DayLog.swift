import Foundation

/// A plain copy of one day's data, used for totals and export.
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
    var fileName: String { "Mileage " + Self.format(day, "yyyy-MM-dd") }

    var stops: [Stop] { entries.compactMap(\.stop) }

    var csv: String {
        var total = 0.0
        let rows = entries.map { entry in
            total += entry.meters
            return [
                Self.format(entry.date, "yyyy-MM-dd HH:mm:ss"),
                String(format: "%.6f", entry.latitude),
                String(format: "%.6f", entry.longitude),
                String(format: "%.2f", Self.miles(entry.meters)),
                String(format: "%.2f", Self.miles(total)),
                entry.method,
                entry.stop?.arrived.map { Self.format($0, "yyyy-MM-dd HH:mm:ss") } ?? "",
                entry.stop?.left.map { Self.format($0, "yyyy-MM-dd HH:mm:ss") } ?? "",
                entry.stop.map { "\"" + $0.address.replacingOccurrences(of: "\"", with: "\"\"") + "\"" } ?? "",
            ].joined(separator: ",")
        }
        return (["time,latitude,longitude,leg_miles,total_miles,method,arrived,left,address"] + rows)
            .joined(separator: "\r\n") + "\r\n"
    }

    /// Text such as "12.3 mi".
    static func distance(_ meters: Double) -> String {
        miles(meters).formatted(.number.precision(.fractionLength(1))) + " mi"
    }

    private static func miles(_ meters: Double) -> Double { meters / 1609.344 }

    private static func format(_ date: Date, _ pattern: String) -> String {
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
            path: path.isEmpty ? [fromLatitude, fromLongitude, latitude, longitude] : path, stop: stop
        )
    }
}
