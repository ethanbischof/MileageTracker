import Charts
import SwiftData
import SwiftUI

struct MonthView: View {
    private let period: Period
    @Query private var waypoints: [Waypoint]

    init(month: Date) {
        period = .month(month)
        _waypoints = Query(Waypoint.during(period))
    }

    var body: some View {
        let meters = waypoints.metersByDay
        let days = meters.keys.sorted()

        List {
            Section("Summary") {
                LabeledContent {
                    Text(DayLog.distance(meters.values.reduce(0, +))).monospacedDigit()
                } label: {
                    Label("Distance", systemImage: "car.fill")
                }
                CostRow(days: Array(meters.values))
                LabeledContent {
                    Text(meters.values.count(where: { $0 > 0 }), format: .number)
                } label: {
                    Label("Days Driven", systemImage: "calendar")
                }
            }
            Section("Miles per Day") {
                Chart(days, id: \.self) { day in
                    BarMark(x: .value("Day", day, unit: .day), y: .value("Miles", DayLog.miles(meters[day]!)))
                        .foregroundStyle(.tint)
                }
                .chartXScale(domain: period.interval.start...period.interval.end)
                .frame(height: 200)
                .padding(.vertical, 8)
            }
            Section("Days") {
                ForEach(days.reversed(), id: \.self) { day in
                    DayLink(day: day, meters: meters[day]!)
                }
            }
        }
        .navigationTitle(period.title)
    }
}

/// Opens a day; the History tab provides the destination.
struct DayLink: View {
    let day: Date
    let meters: Double

    var body: some View {
        NavigationLink(value: day) {
            LabeledContent {
                Text(DayLog.distance(meters)).monospacedDigit()
            } label: {
                Text(day, format: .dateTime.weekday(.wide).month().day())
            }
        }
    }
}
