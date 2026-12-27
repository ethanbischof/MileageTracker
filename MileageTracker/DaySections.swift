import SwiftData
import SwiftUI

struct DaySections: View {
    private let day: Date
    @Query private var waypoints: [Waypoint]

    init(day: Date) {
        let start = Calendar.current.startOfDay(for: day)
        let end = Calendar.current.date(byAdding: .day, value: 1, to: start)!
        self.day = day
        _waypoints = Query(filter: #Predicate<Waypoint> { $0.date >= start && $0.date < end }, sort: \.date)
    }

    var body: some View {
        let log = waypoints.dayLogs.first ?? DayLog(day: day, entries: [])
        let pending = waypoints.count(where: { $0.leg == .pending })

        Section {
            LabeledContent {
                Text(DayLog.distance(log.meters)).monospacedDigit()
            } label: {
                Label("Distance", systemImage: "car.fill")
            }
            .findsAddresses(for: waypoints.stops)
            if let first = waypoints.first, let last = waypoints.last {
                LabeledContent {
                    Text("\(first.date, format: .dateTime.hour().minute()) – \(last.date, format: .dateTime.hour().minute())")
                } label: {
                    Label("Time", systemImage: "clock")
                }
            }
        } header: {
            Text("Summary")
        } footer: {
            if pending > 0 {
                Text("Finding road routes: \(pending) left. Distance is an estimate until then.")
            }
        }

        if !log.stops.isEmpty {
            Section("Stops") {
                ForEach(Array(log.stops.enumerated()), id: \.offset) { _, stop in
                    Label {
                        VStack(alignment: .leading) {
                            Text(stop.address.isEmpty ? "Finding Address…" : stop.address)
                            Text(stop.times).font(.subheadline).foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "mappin.and.ellipse")
                    }
                }
            }
        }
    }
}
