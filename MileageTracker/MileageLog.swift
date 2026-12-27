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
    var rate = MileageRate(customCents: nil)

    var entries: [DayLog.Entry] { days.flatMap(\.entries) }
    var miles: Double { days.reduce(0) { $0 + $1.miles } }
    var cost: Double { days.reduce(0) { $0 + rate.cost(of: $1) } }

    var csv: String {
        var total = 0.0
        var totalCost = 0.0
        let rows = days.flatMap { day in
            let trips = day.trips
            return day.entries.map { entry in
                total += entry.meters
                // The cost is added where a trip ends.
                let trip = trips.first { $0.contains(entry.date) }
                if let trip, trip.legs.last?.date == entry.date { totalCost += rate.cost(of: trip) }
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
                    trip.map { String(format: "%.4f", ($0.customCents ?? rate.cents) / 100) } ?? "",
                    String(format: "%.2f", totalCost),
                ].joined(separator: ",")
            }
        }
        return (["time,latitude,longitude,leg_miles,total_miles,method,arrived,left,address,rate_per_mile,total_cost"] + rows)
            .joined(separator: "\r\n") + "\r\n"
    }
}
