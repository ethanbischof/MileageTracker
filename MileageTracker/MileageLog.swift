import Foundation

/// The day or month to show or export.
enum Period: Hashable, Sendable {
    case day(Date)
    case month(Date)

    var interval: DateInterval {
        switch self {
        case .day(let date): Calendar.current.dateInterval(of: .day, for: date)!
        case .month(let date): Calendar.current.dateInterval(of: .month, for: date)!
        }
    }

    var title: String {
        switch self {
        case .day(let date): date.formatted(date: .long, time: .omitted)
        case .month(let date): date.formatted(.dateTime.month(.wide).year())
        }
    }

    var fileName: String {
        switch self {
        case .day(let date): "Mileage " + DayLog.format(date, "yyyy-MM-dd")
        case .month(let date): "Mileage " + DayLog.format(date, "yyyy-MM")
        }
    }
}

/// A plain copy of a period's data, used for export.
struct MileageLog: Sendable {
    var period: Period
    /// The days with data, in order.
    var days: [DayLog]

    var entries: [DayLog.Entry] { days.flatMap(\.entries) }
    var miles: Double { days.reduce(0) { $0 + $1.miles } }

    var csv: String {
        var total = 0.0
        let rows = entries.map { entry in
            total += entry.meters
            return [
                DayLog.format(entry.date, "yyyy-MM-dd HH:mm:ss"),
                String(format: "%.6f", entry.latitude),
                String(format: "%.6f", entry.longitude),
                String(format: "%.2f", DayLog.miles(entry.meters)),
                String(format: "%.2f", DayLog.miles(total)),
                entry.method,
                entry.stop?.arrived.map { DayLog.format($0, "yyyy-MM-dd HH:mm:ss") } ?? "",
                entry.stop?.left.map { DayLog.format($0, "yyyy-MM-dd HH:mm:ss") } ?? "",
                entry.stop.map { "\"" + $0.address.replacingOccurrences(of: "\"", with: "\"\"") + "\"" } ?? "",
            ].joined(separator: ",")
        }
        return (["time,latitude,longitude,leg_miles,total_miles,method,arrived,left,address"] + rows)
            .joined(separator: "\r\n") + "\r\n"
    }
}
