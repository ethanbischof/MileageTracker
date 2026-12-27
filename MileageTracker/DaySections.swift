import SwiftData
import SwiftUI

struct DaySections: View {
    private let day: Date
    /// The drive since the last saved fix, if it's still going on.
    private let liveMeters: Double
    private let showsMap: Bool
    @Query private var waypoints: [Waypoint]

    init(day: Date, liveMeters: Double = 0, showsMap: Bool = false) {
        let start = Calendar.current.startOfDay(for: day)
        let end = Calendar.current.date(byAdding: .day, value: 1, to: start)!
        self.day = day
        self.liveMeters = liveMeters
        self.showsMap = showsMap
        _waypoints = Query(filter: #Predicate<Waypoint> { $0.date >= start && $0.date < end }, sort: \.date)
    }

    var body: some View {
        let log = DayLog(day: day, waypoints: waypoints)
        let pending = waypoints.count(where: { $0.leg == .pending && $0.countsLeg })

        if showsMap, !log.entries.isEmpty {
            RouteMapSection(title: day.formatted(.dateTime.month().day().year()), waypoints: waypoints)
        }

        Section {
            LabeledContent {
                Text(DayLog.distance(log.meters + liveMeters)).monospacedDigit()
            } label: {
                Label("Distance", systemImage: "car.fill")
            }
            .findsAddresses(for: waypoints.stops)
            CostRow(days: [log], liveMeters: liveMeters)
            if let first = log.entries.first, let last = log.entries.last {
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

        TripsSection(log: log, waypoints: waypoints)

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

        if waypoints.count > 1 {
            TrimSection(day: day, waypoints: waypoints)
        }
    }
}
