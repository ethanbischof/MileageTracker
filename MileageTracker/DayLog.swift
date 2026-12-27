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
    }

    var day: Date
    var entries: [Entry]

    var meters: Double { entries.reduce(0) { $0 + $1.meters } }
    var miles: Double { Self.miles(meters) }
    var fileName: String { "Mileage " + Self.format(day, "yyyy-MM-dd") }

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
            ].joined(separator: ",")
        }
        return (["time,latitude,longitude,leg_miles,total_miles,method"] + rows)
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
